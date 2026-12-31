-- X-Order core security and workflow completion fixes.
-- Keep this migration aligned with the already-applied live database migration.

drop policy if exists restaurants_team_read on public.restaurants;
create policy restaurants_team_read on public.restaurants
for select to authenticated
using (public.xorder_has_restaurant_role(id, array['owner','manager','staff','kitchen']));

drop policy if exists orders_team_update on public.orders;
drop policy if exists orders_delete on public.orders;
revoke update, delete on public.orders from anon, authenticated;

drop trigger if exists xorder_restaurant_owner_membership on public.restaurants;

drop index if exists public.restaurant_tables_restaurant_code_uidx;
drop index if exists public.order_inventory_consumptions_order_recipe_ingredient_uidx;
drop policy if exists restaurant_tables_owner_manage on public.restaurant_tables;
drop policy if exists restaurant_tables_owner_read on public.restaurant_tables;
drop policy if exists items_team_update on public.items;

create or replace function public.save_restaurant_table(
 p_restaurant_id uuid,p_table_id uuid,p_table_code text,p_display_name text,p_capacity integer,
 p_zone text default 'Main',p_x numeric default 10,p_y numeric default 10,p_shape text default 'square'
) returns public.restaurant_tables
language plpgsql security definer set search_path=pg_catalog,public
as $$
declare v_role text; v_row public.restaurant_tables;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 select role into v_role from public.restaurant_memberships where restaurant_id=p_restaurant_id and user_id=auth.uid() and status='active';
 if coalesce(v_role,'') not in ('owner','manager') then raise exception 'Owner or manager access required'; end if;
 if length(trim(coalesce(p_table_code,''))) not between 1 and 20 or length(trim(coalesce(p_display_name,''))) not between 1 and 60 then raise exception 'Enter a valid table code and display name'; end if;
 if p_capacity not between 1 and 30 then raise exception 'Table capacity must be between 1 and 30'; end if;
 if p_x not between 0 and 100 or p_y not between 0 and 100 then raise exception 'Table position must be between 0 and 100'; end if;
 if p_shape not in ('square','round','rectangle') then raise exception 'Invalid table shape'; end if;
 if p_table_id is null then
  insert into public.restaurant_tables(restaurant_id,table_code,display_name,capacity,zone,x_position,y_position,shape)
  values(p_restaurant_id,upper(trim(p_table_code)),trim(p_display_name),p_capacity,left(trim(coalesce(p_zone,'Main')),40),p_x,p_y,p_shape) returning * into v_row;
 else
  update public.restaurant_tables set table_code=upper(trim(p_table_code)),display_name=trim(p_display_name),capacity=p_capacity,
   zone=left(trim(coalesce(p_zone,'Main')),40),x_position=p_x,y_position=p_y,shape=p_shape,updated_at=now()
   where id=p_table_id and restaurant_id=p_restaurant_id returning * into v_row;
  if not found then raise exception 'Table not found in this restaurant'; end if;
 end if;
 return v_row;
end $$;

create or replace function public.transfer_dine_in_order(p_order_id uuid,p_target_table_id uuid)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public
as $$
declare v_order public.orders; v_target public.restaurant_tables; v_role text;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 select * into v_order from public.orders where id=p_order_id for update;
 if not found then raise exception 'Order not found'; end if;
 select role into v_role from public.restaurant_memberships where restaurant_id=v_order.restaurant_id and user_id=auth.uid() and status='active';
 if coalesce(v_role,'') not in ('owner','manager','staff') then raise exception 'Service team access required'; end if;
 if v_order.order_type<>'dine_in' or v_order.status not in ('new','accepted','preparing','ready','served') then raise exception 'Only active dine-in orders can be transferred'; end if;
 select * into v_target from public.restaurant_tables where id=p_target_table_id and restaurant_id=v_order.restaurant_id and is_active=true for update;
 if not found then raise exception 'Target table not found or inactive'; end if;
 if exists(select 1 from public.orders where restaurant_id=v_order.restaurant_id and table_no=v_target.table_code and id<>v_order.id and status in ('new','accepted','preparing','ready','served')) then raise exception 'Target table already has an active order'; end if;
 update public.orders set table_no=v_target.table_code where id=v_order.id;
 insert into public.audit_logs(restaurant_id,actor_id,action,resource_type,resource_id,metadata)
 values(v_order.restaurant_id,auth.uid(),'table.order_transferred','order',v_order.id::text,jsonb_build_object('from_table',v_order.table_no,'to_table',v_target.table_code));
 return jsonb_build_object('order_id',v_order.id,'from_table',v_order.table_no,'to_table',v_target.table_code);
end $$;

create or replace function public.complete_stocktake(p_restaurant_id uuid,p_counts jsonb,p_note text default '')
returns jsonb language plpgsql security definer set search_path=pg_catalog,public
as $$
declare v_user uuid:=auth.uid(); v_role text; v_session uuid; v_row record; v_count numeric; v_system numeric; v_variance numeric; v_counted int:=0;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 select role into v_role from public.restaurant_memberships where restaurant_id=p_restaurant_id and user_id=v_user and status='active';
 if coalesce(v_role,'') not in ('owner','manager') then raise exception 'Owner or manager access required'; end if;
 if p_counts is null or jsonb_typeof(p_counts)<>'array' or jsonb_array_length(p_counts)=0 then raise exception 'Enter at least one stock count'; end if;
 if exists(select 1 from jsonb_array_elements(p_counts) x where coalesce(x->>'ingredient_id','')='' or coalesce(x->>'counted_quantity','') !~ '^[0-9]+([.][0-9]+)?$') then raise exception 'Every count must have a valid non-negative quantity'; end if;
 if (select count(*) from jsonb_array_elements(p_counts))<>(select count(distinct x->>'ingredient_id') from jsonb_array_elements(p_counts) x) then raise exception 'Duplicate ingredient in stock count'; end if;
 insert into public.stocktake_sessions(restaurant_id,note,counted_by) values(p_restaurant_id,left(coalesce(p_note,''),500),v_user) returning id into v_session;
 for v_row in select (x->>'ingredient_id')::uuid ingredient_id,(x->>'counted_quantity')::numeric counted_quantity from jsonb_array_elements(p_counts) x order by (x->>'ingredient_id') loop
  select stock_quantity into v_system from public.ingredients where id=v_row.ingredient_id and restaurant_id=p_restaurant_id and is_active=true for update;
  if not found then raise exception 'Ingredient not found or inactive in this restaurant'; end if;
  v_count:=v_row.counted_quantity; v_variance:=v_count-v_system;
  insert into public.stocktake_lines(restaurant_id,session_id,ingredient_id,system_quantity,counted_quantity,variance) values(p_restaurant_id,v_session,v_row.ingredient_id,v_system,v_count,v_variance);
  if v_variance<>0 then
   update public.ingredients set stock_quantity=v_count,updated_at=now() where id=v_row.ingredient_id;
   insert into public.inventory_movements(restaurant_id,ingredient_id,movement_type,quantity_delta,unit_cost,reference,note,created_by)
   select p_restaurant_id,v_row.ingredient_id,'adjustment',v_variance,average_unit_cost,v_session::text,
    case when coalesce(p_note,'')='' then 'Stocktake adjustment' else 'Stocktake: '||left(p_note,200) end,v_user
   from public.ingredients where id=v_row.ingredient_id;
  end if;
  v_counted:=v_counted+1;
 end loop;
 insert into public.audit_logs(restaurant_id,actor_id,action,resource_type,resource_id,metadata)
 values(p_restaurant_id,v_user,'inventory.stocktake_completed','stocktake',v_session::text,jsonb_build_object('lines_counted',v_counted,'note',left(coalesce(p_note,''),500)));
 return jsonb_build_object('session_id',v_session,'lines_counted',v_counted);
end $$;

create or replace function public.create_pos_order(
 p_restaurant_id uuid,p_lines jsonb,p_order_type text default 'dine_in',p_table_no text default '',
 p_customer_name text default '',p_customer_phone text default '',p_note text default '',p_discount_amount numeric default 0
) returns jsonb language plpgsql security definer set search_path=pg_catalog,public
as $$
declare
 v_user uuid:=auth.uid(); v_role text; v_settings public.restaurant_pos_settings%rowtype;
 v_line jsonb; v_item public.items%rowtype; v_qty integer; v_subtotal numeric(12,2):=0;
 v_discount numeric(12,2); v_tax numeric(12,2); v_service numeric(12,2); v_total numeric(12,2);
 v_snapshot jsonb:='[]'::jsonb; v_order_id uuid; v_bill text;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if p_order_type not in ('dine_in','takeaway','pickup','delivery') then raise exception 'Invalid order type'; end if;
 if p_lines is null or jsonb_typeof(p_lines)<>'array' or jsonb_array_length(p_lines)=0 then raise exception 'Add at least one menu item'; end if;
 select role into v_role from public.restaurant_memberships where restaurant_id=p_restaurant_id and user_id=v_user and status='active';
 if not found or coalesce(v_role,'') not in ('owner','manager','staff') then raise exception 'Cashier access required'; end if;
 if p_order_type='dine_in' and not exists(select 1 from public.restaurant_tables where restaurant_id=p_restaurant_id and table_code=upper(trim(coalesce(p_table_no,''))) and is_active=true) then raise exception 'Select an active table for dine-in orders'; end if;
 select * into v_settings from public.restaurant_pos_settings where restaurant_id=p_restaurant_id;
 v_discount:=coalesce(p_discount_amount,0);
 for v_line in select value from jsonb_array_elements(p_lines) loop
  v_qty:=(v_line->>'quantity')::integer;
  if v_qty<1 or v_qty>99 then raise exception 'Quantity must be between 1 and 99'; end if;
  select * into v_item from public.items where id=(v_line->>'item_id')::uuid and restaurant_id=p_restaurant_id and is_active=true and available=true for share;
  if not found then raise exception 'A selected menu item is unavailable'; end if;
  v_subtotal:=v_subtotal+(v_item.price*v_qty);
  v_snapshot:=v_snapshot||jsonb_build_array(jsonb_build_object('id',v_item.id,'name',v_item.name,'price',v_item.price,'q',v_qty,'quantity',v_qty,'category',v_item.category));
 end loop;
 if v_discount<0 or v_discount>v_subtotal then raise exception 'Discount must be between zero and subtotal'; end if;
 v_tax:=round(((v_subtotal-v_discount)*coalesce(v_settings.tax_rate,0)/100),2);
 v_service:=round(((v_subtotal-v_discount)*coalesce(v_settings.service_charge_rate,0)/100),2);
 v_total:=round(v_subtotal-v_discount+v_tax+v_service,2);
 v_bill:='XO-'||to_char(clock_timestamp() at time zone 'UTC','YYMMDDHH24MISS')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,5));
 insert into public.orders(restaurant_id,table_no,note,lines,total,status,payment,pay_method,order_type,customer_name,customer_phone,source,subtotal,discount_amount,tax_amount,service_charge_amount,payment_status,amount_paid,bill_number)
 values(p_restaurant_id,case when p_order_type='dine_in' then upper(trim(p_table_no)) else '' end,coalesce(p_note,''),v_snapshot,v_total,'new','unpaid','',p_order_type,coalesce(p_customer_name,''),coalesce(p_customer_phone,''),'staff',v_subtotal,v_discount,v_tax,v_service,'unpaid',0,v_bill)
 returning id into v_order_id;
 return jsonb_build_object('order_id',v_order_id,'bill_number',v_bill,'subtotal',v_subtotal,'discount',v_discount,'tax',v_tax,'service_charge',v_service,'total',v_total,'currency_code',(select currency_code from public.restaurants where id=p_restaurant_id));
end $$;

revoke all on function public.save_restaurant_table(uuid,uuid,text,text,integer,text,numeric,numeric,text) from public,anon;
revoke all on function public.transfer_dine_in_order(uuid,uuid) from public,anon;
revoke all on function public.complete_stocktake(uuid,jsonb,text) from public,anon;
revoke all on function public.create_pos_order(uuid,jsonb,text,text,text,text,text,numeric) from public,anon;
grant execute on function public.save_restaurant_table(uuid,uuid,text,text,integer,text,numeric,numeric,text) to authenticated;
grant execute on function public.transfer_dine_in_order(uuid,uuid) to authenticated;
grant execute on function public.complete_stocktake(uuid,jsonb,text) to authenticated;
grant execute on function public.create_pos_order(uuid,jsonb,text,text,text,text,text,numeric) to authenticated;
