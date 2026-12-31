-- Atomic purchasing workflows, idempotent receiving and recipe-linked stock deduction.
create table if not exists public.purchase_order_receipts (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  purchase_order_id uuid not null references public.purchase_orders(id) on delete cascade,
  idempotency_key text not null,
  request_payload jsonb not null,
  response_payload jsonb not null,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  constraint purchase_order_receipts_key_unique unique (restaurant_id, idempotency_key),
  constraint purchase_order_receipts_key_length check (char_length(idempotency_key) between 8 and 120)
);
alter table public.purchase_order_receipts enable row level security;
revoke all on public.purchase_order_receipts from anon, authenticated;
grant select on public.purchase_order_receipts to authenticated;
create policy "purchase receipt managers read" on public.purchase_order_receipts
for select to authenticated using (public.xorder_has_restaurant_role(restaurant_id, array['owner','manager']));

create or replace function public.create_purchase_order(p_restaurant_id uuid,p_supplier_id uuid,p_expected_at date,p_notes text,p_lines jsonb)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public as $function$
declare v_user uuid:=auth.uid(); v_role text; v_line jsonb; v_ingredient public.ingredients%rowtype;
v_po_id uuid; v_number text; v_qty numeric; v_cost numeric; v_subtotal numeric(14,2):=0; v_count integer:=0;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 select role into v_role from public.restaurant_memberships where restaurant_id=p_restaurant_id and user_id=v_user and status='active';
 if v_role not in ('owner','manager') or v_role is null then raise exception 'Manager permission required'; end if;
 if p_lines is null or jsonb_typeof(p_lines)<>'array' or jsonb_array_length(p_lines)=0 or jsonb_array_length(p_lines)>100 then raise exception 'Add between 1 and 100 purchase lines'; end if;
 if p_supplier_id is not null and not exists(select 1 from public.suppliers where id=p_supplier_id and restaurant_id=p_restaurant_id and is_active) then raise exception 'Supplier does not belong to this restaurant'; end if;
 for v_line in select value from jsonb_array_elements(p_lines) loop
  if not (v_line ? 'ingredient_id') or not (v_line ? 'quantity') or not (v_line ? 'unit_cost') then raise exception 'Each line needs ingredient_id, quantity and unit_cost'; end if;
  v_qty:=(v_line->>'quantity')::numeric; v_cost:=(v_line->>'unit_cost')::numeric;
  if v_qty<=0 or v_qty>1000000000 or v_cost<0 or v_cost>1000000000 then raise exception 'Quantity or unit cost is outside the allowed range'; end if;
  select * into v_ingredient from public.ingredients where id=(v_line->>'ingredient_id')::uuid and restaurant_id=p_restaurant_id and is_active;
  if not found then raise exception 'An ingredient is inactive or belongs to another restaurant'; end if;
  if exists(select 1 from jsonb_array_elements(p_lines) x where x->>'ingredient_id'=v_line->>'ingredient_id' group by x->>'ingredient_id' having count(*)>1) then raise exception 'Use one line per ingredient'; end if;
  v_subtotal:=v_subtotal+round(v_qty*v_cost,2); v_count:=v_count+1;
 end loop;
 v_number:='PO-'||to_char(clock_timestamp() at time zone 'UTC','YYMMDDHH24MISS')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,5));
 insert into public.purchase_orders(restaurant_id,supplier_id,order_number,status,expected_at,notes,subtotal,created_by)
 values(p_restaurant_id,p_supplier_id,v_number,'draft',p_expected_at,left(coalesce(p_notes,''),500),v_subtotal,v_user) returning id into v_po_id;
 for v_line in select value from jsonb_array_elements(p_lines) loop
  insert into public.purchase_order_lines(purchase_order_id,ingredient_id,quantity_ordered,quantity_received,unit_cost)
  values(v_po_id,(v_line->>'ingredient_id')::uuid,(v_line->>'quantity')::numeric,0,(v_line->>'unit_cost')::numeric);
 end loop;
 insert into public.audit_logs(restaurant_id,actor_id,action,resource_type,resource_id,metadata)
 values(p_restaurant_id,v_user,'purchase_order.created','purchase_order',v_po_id::text,jsonb_build_object('order_number',v_number,'line_count',v_count,'subtotal',v_subtotal));
 return jsonb_build_object('id',v_po_id,'order_number',v_number,'subtotal',v_subtotal,'status','draft');
end;$function$;

create or replace function public.mark_purchase_order_sent(p_purchase_order_id uuid)
returns void language plpgsql security definer set search_path=pg_catalog,public as $function$
declare v_po public.purchase_orders%rowtype;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 select * into v_po from public.purchase_orders where id=p_purchase_order_id for update;
 if not found then raise exception 'Purchase order not found'; end if;
 if not public.xorder_has_restaurant_role(v_po.restaurant_id,array['owner','manager']) then raise exception 'Manager permission required'; end if;
 if v_po.status<>'draft' then raise exception 'Only draft purchase orders can be sent'; end if;
 if not exists(select 1 from public.purchase_order_lines where purchase_order_id=v_po.id) then raise exception 'Purchase order has no lines'; end if;
 update public.purchase_orders set status='sent',updated_at=now() where id=v_po.id;
 insert into public.audit_logs(restaurant_id,actor_id,action,resource_type,resource_id,metadata)
 values(v_po.restaurant_id,auth.uid(),'purchase_order.sent','purchase_order',v_po.id::text,jsonb_build_object('order_number',v_po.order_number));
end;$function$;

drop function if exists public.receive_purchase_order(uuid,jsonb);
create function public.receive_purchase_order(p_purchase_order_id uuid,p_receipts jsonb,p_idempotency_key text)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public as $function$
declare v_po public.purchase_orders%rowtype; v_receipt jsonb; v_line public.purchase_order_lines%rowtype;
v_ing public.ingredients%rowtype; v_qty numeric; v_all_received boolean; v_count integer:=0;
v_existing public.purchase_order_receipts%rowtype; v_result jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_idempotency_key is null or char_length(p_idempotency_key) not between 8 and 120 then raise exception 'A valid receipt idempotency key is required'; end if;
 if p_receipts is null or jsonb_typeof(p_receipts)<>'array' or jsonb_array_length(p_receipts)=0 then raise exception 'Provide at least one receipt line'; end if;
 select * into v_po from public.purchase_orders where id=p_purchase_order_id for update;
 if not found then raise exception 'Purchase order not found'; end if;
 if not public.xorder_has_restaurant_role(v_po.restaurant_id,array['owner','manager']) then raise exception 'Manager permission required'; end if;
 perform pg_advisory_xact_lock(hashtextextended(v_po.restaurant_id::text||':'||p_idempotency_key,0));
 select * into v_existing from public.purchase_order_receipts where restaurant_id=v_po.restaurant_id and idempotency_key=p_idempotency_key;
 if found then
  if v_existing.purchase_order_id<>v_po.id or v_existing.request_payload<>p_receipts then raise exception 'Idempotency key was already used for a different receipt'; end if;
  return v_existing.response_payload;
 end if;
 if v_po.status not in ('sent','partially_received') then raise exception 'Only sent or partially received purchase orders can be received'; end if;
 for v_receipt in select value from jsonb_array_elements(p_receipts) loop
  if not (v_receipt ? 'line_id') or not (v_receipt ? 'quantity') then raise exception 'Each receipt needs line_id and quantity'; end if;
  v_qty:=(v_receipt->>'quantity')::numeric;
  if v_qty is null or v_qty<=0 or v_qty>1000000000 then raise exception 'Receipt quantity must be greater than zero'; end if;
  select * into v_line from public.purchase_order_lines where id=(v_receipt->>'line_id')::uuid and purchase_order_id=v_po.id for update;
  if not found then raise exception 'Purchase order line not found'; end if;
  if v_line.quantity_received+v_qty>v_line.quantity_ordered then raise exception 'Receipt exceeds remaining ordered quantity'; end if;
  select * into v_ing from public.ingredients where id=v_line.ingredient_id and restaurant_id=v_po.restaurant_id for update;
  if not found then raise exception 'Ingredient does not belong to this restaurant'; end if;
  update public.ingredients set stock_quantity=stock_quantity+v_qty,
   average_unit_cost=case when stock_quantity+v_qty>0 then ((stock_quantity*average_unit_cost)+(v_qty*v_line.unit_cost))/(stock_quantity+v_qty) else average_unit_cost end,
   updated_at=now() where id=v_ing.id;
  update public.purchase_order_lines set quantity_received=quantity_received+v_qty where id=v_line.id;
  insert into public.inventory_movements(restaurant_id,ingredient_id,movement_type,quantity_delta,unit_cost,note,created_by)
  values(v_po.restaurant_id,v_ing.id,'receipt',v_qty,v_line.unit_cost,'Purchase order '||v_po.order_number,auth.uid());
  insert into public.audit_logs(restaurant_id,actor_id,action,resource_type,resource_id,metadata)
  values(v_po.restaurant_id,auth.uid(),'purchase_order.received','purchase_order',v_po.id::text,jsonb_build_object('line_id',v_line.id,'ingredient_id',v_ing.id,'quantity',v_qty,'idempotency_key',p_idempotency_key));
  v_count:=v_count+1;
 end loop;
 select bool_and(quantity_received>=quantity_ordered) into v_all_received from public.purchase_order_lines where purchase_order_id=v_po.id;
 update public.purchase_orders set status=case when v_all_received then 'received' else 'partially_received' end,updated_at=now() where id=v_po.id;
 v_result:=jsonb_build_object('purchase_order_id',v_po.id,'status',case when v_all_received then 'received' else 'partially_received' end,'lines_received',v_count);
 insert into public.purchase_order_receipts(restaurant_id,purchase_order_id,idempotency_key,request_payload,response_payload,created_by)
 values(v_po.restaurant_id,v_po.id,p_idempotency_key,p_receipts,v_result,auth.uid());
 return v_result;
end;$function$;

-- Stock is deducted exactly once when accepted orders enter preparation.
-- The existing orders_status_event trigger is the sole writer of order status events.
create or replace function public.transition_restaurant_order(p_order_id uuid,p_new_status text)
returns void language plpgsql security definer set search_path=pg_catalog,public as $function$
declare v_order public.orders%rowtype; v_role text; v_allowed boolean:=false;
v_order_line jsonb; v_recipe public.item_recipes%rowtype; v_recipe_line public.recipe_ingredients%rowtype;
v_ing public.ingredients%rowtype; v_required numeric; v_item_qty numeric;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_new_status not in ('accepted','rejected','preparing','ready','served','completed','cancelled') then raise exception 'Invalid target status'; end if;
 select * into v_order from public.orders where id=p_order_id for update;
 if not found then raise exception 'Order not found'; end if;
 select role into v_role from public.restaurant_memberships where restaurant_id=v_order.restaurant_id and user_id=auth.uid() and status='active';
 if v_role is null then raise exception 'You are not an active member of this restaurant'; end if;
 if v_role in ('owner','manager') then v_allowed:=true;
 elsif v_role='kitchen' then v_allowed:=(v_order.status='accepted' and p_new_status='preparing') or (v_order.status='preparing' and p_new_status='ready');
 elsif v_role='staff' then v_allowed:=(v_order.status='ready' and p_new_status='served') or (v_order.status='new' and p_new_status='accepted'); end if;
 if not v_allowed then raise exception 'Your role cannot perform this order transition'; end if;
 if v_order.status='accepted' and p_new_status='preparing' then
  if jsonb_typeof(v_order.lines)<>'array' then raise exception 'Order lines are invalid'; end if;
  for v_order_line in select value from jsonb_array_elements(v_order.lines) loop
   v_item_qty:=coalesce((v_order_line->>'q')::numeric,0);
   if v_item_qty<=0 then raise exception 'Order quantity is invalid'; end if;
   select * into v_recipe from public.item_recipes where item_id=(v_order_line->>'id')::uuid and restaurant_id=v_order.restaurant_id;
   if not found then continue; end if;
   for v_recipe_line in select * from public.recipe_ingredients where recipe_id=v_recipe.id order by ingredient_id loop
    v_required:=v_recipe_line.quantity*v_item_qty/greatest(v_recipe.yield_quantity,0.000001);
    if exists(select 1 from public.order_inventory_consumptions where order_id=v_order.id and recipe_ingredient_id=v_recipe_line.id) then continue; end if;
    select * into v_ing from public.ingredients where id=v_recipe_line.ingredient_id and restaurant_id=v_order.restaurant_id for update;
    if not found then raise exception 'Recipe ingredient is missing from this restaurant'; end if;
    if v_ing.stock_quantity<v_required then raise exception 'Insufficient stock for %. Required %, available %',v_ing.name,v_required,v_ing.stock_quantity; end if;
    update public.ingredients set stock_quantity=stock_quantity-v_required,updated_at=now() where id=v_ing.id;
    insert into public.inventory_movements(restaurant_id,ingredient_id,movement_type,quantity_delta,unit_cost,note,created_by)
    values(v_order.restaurant_id,v_ing.id,'consumption',-v_required,v_ing.average_unit_cost,'Order '||left(v_order.id::text,8),auth.uid());
    insert into public.order_inventory_consumptions(restaurant_id,order_id,recipe_ingredient_id,ingredient_id,quantity)
    values(v_order.restaurant_id,v_order.id,v_recipe_line.id,v_ing.id,v_required) on conflict(order_id,recipe_ingredient_id) do nothing;
   end loop;
  end loop;
 end if;
 update public.orders set status=p_new_status,
  accepted_at=case when p_new_status='accepted' then coalesce(accepted_at,now()) else accepted_at end,
  ready_at=case when p_new_status='ready' then coalesce(ready_at,now()) else ready_at end,
  completed_at=case when p_new_status='completed' then coalesce(completed_at,now()) else completed_at end
 where id=p_order_id;
end;$function$;

revoke all on function public.create_purchase_order(uuid,uuid,date,text,jsonb) from public,anon;
grant execute on function public.create_purchase_order(uuid,uuid,date,text,jsonb) to authenticated;
revoke all on function public.mark_purchase_order_sent(uuid) from public,anon;
grant execute on function public.mark_purchase_order_sent(uuid) to authenticated;
revoke all on function public.receive_purchase_order(uuid,jsonb,text) from public,anon;
grant execute on function public.receive_purchase_order(uuid,jsonb,text) to authenticated;
revoke all on function public.transition_restaurant_order(uuid,text) from public,anon;
grant execute on function public.transition_restaurant_order(uuid,text) to authenticated;
