-- X-Order purchasing, receiving, and recipe-based stock consumption.
create table if not exists public.order_inventory_consumptions (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  order_id uuid not null references public.orders(id) on delete cascade,
  recipe_ingredient_id uuid not null references public.recipe_ingredients(id),
  ingredient_id uuid not null references public.ingredients(id),
  quantity numeric not null check (quantity > 0),
  created_at timestamptz not null default now(),
  unique(order_id, recipe_ingredient_id)
);
alter table public.order_inventory_consumptions enable row level security;
drop policy if exists "members read order inventory consumption" on public.order_inventory_consumptions;
create policy "members read order inventory consumption"
on public.order_inventory_consumptions for select to authenticated
using (public.xorder_has_restaurant_role(restaurant_id,array['owner','manager','kitchen']));

create or replace function public.receive_purchase_order(p_purchase_order_id uuid,p_receipts jsonb)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public
as $$
declare
  po public.purchase_orders%rowtype;
  receipt jsonb;
  line public.purchase_order_lines%rowtype;
  ing public.ingredients%rowtype;
  qty numeric;
  all_received boolean;
  receipt_count integer:=0;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_receipts is null or jsonb_typeof(p_receipts)<>'array' or jsonb_array_length(p_receipts)=0 then raise exception 'Provide at least one receipt line'; end if;
  select * into po from public.purchase_orders where id=p_purchase_order_id for update;
  if not found then raise exception 'Purchase order not found'; end if;
  if not public.xorder_has_restaurant_role(po.restaurant_id,array['owner','manager']) then raise exception 'Manager permission required'; end if;
  if po.status not in ('sent','partially_received') then raise exception 'Only sent or partially received purchase orders can be received'; end if;
  for receipt in select value from jsonb_array_elements(p_receipts) loop
    if not (receipt ? 'line_id') or not (receipt ? 'quantity') then raise exception 'Each receipt needs line_id and quantity'; end if;
    qty:=(receipt->>'quantity')::numeric;
    if qty is null or qty<=0 then raise exception 'Receipt quantity must be greater than zero'; end if;
    select * into line from public.purchase_order_lines where id=(receipt->>'line_id')::uuid and purchase_order_id=po.id for update;
    if not found then raise exception 'Purchase order line not found'; end if;
    if line.quantity_received+qty>line.quantity_ordered then raise exception 'Receipt exceeds ordered quantity'; end if;
    select * into ing from public.ingredients where id=line.ingredient_id and restaurant_id=po.restaurant_id for update;
    if not found then raise exception 'Ingredient does not belong to this restaurant'; end if;
    update public.ingredients set
      stock_quantity=stock_quantity+qty,
      average_unit_cost=((stock_quantity*average_unit_cost)+(qty*line.unit_cost))/greatest(stock_quantity+qty,0.001),
      updated_at=now() where id=ing.id;
    update public.purchase_order_lines set quantity_received=quantity_received+qty where id=line.id;
    insert into public.inventory_movements(restaurant_id,ingredient_id,movement_type,quantity_delta,unit_cost,note,created_by)
      values(po.restaurant_id,ing.id,'receipt',qty,line.unit_cost,'Purchase order '||po.order_number,auth.uid());
    insert into public.audit_logs(restaurant_id,actor_id,action,resource_type,resource_id,metadata)
      values(po.restaurant_id,auth.uid(),'purchase_order.received','purchase_order',po.id::text,
        jsonb_build_object('line_id',line.id,'ingredient_id',ing.id,'quantity',qty));
    receipt_count:=receipt_count+1;
  end loop;
  select bool_and(quantity_received>=quantity_ordered) into all_received from public.purchase_order_lines where purchase_order_id=po.id;
  update public.purchase_orders set status=case when all_received then 'received' else 'partially_received' end,updated_at=now() where id=po.id;
  return jsonb_build_object('purchase_order_id',po.id,'status',case when all_received then 'received' else 'partially_received' end,'lines_received',receipt_count);
end $$;
revoke all on function public.receive_purchase_order(uuid,jsonb) from public,anon;
grant execute on function public.receive_purchase_order(uuid,jsonb) to authenticated;

create or replace function public.transition_restaurant_order(p_order_id uuid,p_new_status text)
returns void language plpgsql security definer set search_path=pg_catalog,public
as $$
declare
  order_row public.orders%rowtype;
  member_role text;
  allowed boolean:=false;
  order_line jsonb;
  recipe public.item_recipes%rowtype;
  recipe_line public.recipe_ingredients%rowtype;
  ing public.ingredients%rowtype;
  required_qty numeric;
  item_qty numeric;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_new_status not in ('accepted','rejected','preparing','ready','served','completed','cancelled') then raise exception 'Invalid target status'; end if;
  select * into order_row from public.orders where id=p_order_id for update;
  if not found then raise exception 'Order not found'; end if;
  select role into member_role from public.restaurant_memberships where restaurant_id=order_row.restaurant_id and user_id=auth.uid() and status='active';
  if not found then raise exception 'You are not an active member of this restaurant'; end if;
  if member_role in ('owner','manager') then allowed:=true;
  elsif member_role='kitchen' then allowed:=(order_row.status='accepted' and p_new_status='preparing') or (order_row.status='preparing' and p_new_status='ready');
  elsif member_role='staff' then allowed:=(order_row.status='ready' and p_new_status='served') or (order_row.status='new' and p_new_status='accepted');
  end if;
  if not allowed then raise exception 'Your role cannot perform this order transition'; end if;
  if order_row.status='accepted' and p_new_status='preparing' then
    if jsonb_typeof(order_row.lines)<>'array' then raise exception 'Order lines are invalid'; end if;
    for order_line in select value from jsonb_array_elements(order_row.lines) loop
      item_qty:=coalesce((order_line->>'q')::numeric,0);
      if item_qty<=0 then raise exception 'Order quantity is invalid'; end if;
      select * into recipe from public.item_recipes where item_id=(order_line->>'id')::uuid and restaurant_id=order_row.restaurant_id;
      if not found then continue; end if;
      for recipe_line in select * from public.recipe_ingredients where recipe_id=recipe.id loop
        required_qty:=recipe_line.quantity*item_qty/greatest(recipe.yield_quantity,0.000001);
        if exists(select 1 from public.order_inventory_consumptions where order_id=order_row.id and recipe_ingredient_id=recipe_line.id) then continue; end if;
        select * into ing from public.ingredients where id=recipe_line.ingredient_id and restaurant_id=order_row.restaurant_id for update;
        if not found then raise exception 'Recipe ingredient is missing from this restaurant'; end if;
        if ing.stock_quantity<required_qty then raise exception 'Insufficient stock for %. Required %, available %',ing.name,required_qty,ing.stock_quantity; end if;
        update public.ingredients set stock_quantity=stock_quantity-required_qty,updated_at=now() where id=ing.id;
        insert into public.inventory_movements(restaurant_id,ingredient_id,movement_type,quantity_delta,unit_cost,note,created_by)
          values(order_row.restaurant_id,ing.id,'consumption',-required_qty,ing.average_unit_cost,'Order '||left(order_row.id::text,8),auth.uid());
        insert into public.order_inventory_consumptions(restaurant_id,order_id,recipe_ingredient_id,ingredient_id,quantity)
          values(order_row.restaurant_id,order_row.id,recipe_line.id,ing.id,required_qty) on conflict(order_id,recipe_ingredient_id) do nothing;
      end loop;
    end loop;
  end if;
  update public.orders set status=p_new_status,
    accepted_at=case when p_new_status='accepted' then coalesce(accepted_at,now()) else accepted_at end,
    ready_at=case when p_new_status='ready' then coalesce(ready_at,now()) else ready_at end,
    completed_at=case when p_new_status='completed' then coalesce(completed_at,now()) else completed_at end
    where id=p_order_id;
  insert into public.order_status_events(restaurant_id,order_id,previous_status,new_status,changed_by)
    values(order_row.restaurant_id,order_row.id,order_row.status,p_new_status,auth.uid());
end $$;
revoke all on function public.transition_restaurant_order(uuid,text) from public,anon;
grant execute on function public.transition_restaurant_order(uuid,text) to authenticated;
