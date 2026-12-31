alter table public.restaurant_tables
 add column if not exists zone text not null default 'Main',
 add column if not exists x_position numeric not null default 10,
 add column if not exists y_position numeric not null default 10,
 add column if not exists shape text not null default 'square' check(shape in ('square','round','rectangle'));
create unique index if not exists restaurant_tables_restaurant_code_uidx on public.restaurant_tables(restaurant_id,table_code);
create index if not exists orders_restaurant_table_active_idx on public.orders(restaurant_id,table_no,status) where status in ('new','accepted','preparing','ready','served');
create or replace function public.save_restaurant_table(p_restaurant_id uuid,p_table_id uuid,p_table_code text,p_display_name text,p_capacity integer,p_zone text default 'Main',p_x numeric default 10,p_y numeric default 10,p_shape text default 'square')
returns public.restaurant_tables language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_role text; v_row public.restaurant_tables;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 select role into v_role from public.restaurant_memberships where restaurant_id=p_restaurant_id and user_id=auth.uid() and status='active';
 if v_role not in ('owner','manager') then raise exception 'Owner or manager access required'; end if;
 if length(trim(coalesce(p_table_code,''))) not between 1 and 20 or length(trim(coalesce(p_display_name,''))) not between 1 and 60 then raise exception 'Enter a valid table code and display name'; end if;
 if p_capacity not between 1 and 30 then raise exception 'Table capacity must be between 1 and 30'; end if;
 if p_x not between 0 and 100 or p_y not between 0 and 100 then raise exception 'Table position must be between 0 and 100'; end if;
 if p_shape not in ('square','round','rectangle') then raise exception 'Invalid table shape'; end if;
 if p_table_id is null then
  insert into public.restaurant_tables(restaurant_id,table_code,display_name,capacity,zone,x_position,y_position,shape) values(p_restaurant_id,upper(trim(p_table_code)),trim(p_display_name),p_capacity,left(trim(coalesce(p_zone,'Main')),40),p_x,p_y,p_shape) returning * into v_row;
 else
  update public.restaurant_tables set table_code=upper(trim(p_table_code)),display_name=trim(p_display_name),capacity=p_capacity,zone=left(trim(coalesce(p_zone,'Main')),40),x_position=p_x,y_position=p_y,shape=p_shape,updated_at=now() where id=p_table_id and restaurant_id=p_restaurant_id returning * into v_row;
  if not found then raise exception 'Table not found in this restaurant'; end if;
 end if;
 return v_row;
end $$;
create or replace function public.transfer_dine_in_order(p_order_id uuid,p_target_table_id uuid)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_order public.orders; v_target public.restaurant_tables; v_role text;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 select * into v_order from public.orders where id=p_order_id for update;
 if not found then raise exception 'Order not found'; end if;
 select role into v_role from public.restaurant_memberships where restaurant_id=v_order.restaurant_id and user_id=auth.uid() and status='active';
 if v_role not in ('owner','manager','staff') then raise exception 'Service team access required'; end if;
 if v_order.order_type<>'dine_in' or v_order.status not in ('new','accepted','preparing','ready','served') then raise exception 'Only active dine-in orders can be transferred'; end if;
 select * into v_target from public.restaurant_tables where id=p_target_table_id and restaurant_id=v_order.restaurant_id and is_active=true for update;
 if not found then raise exception 'Target table not found or inactive'; end if;
 if exists(select 1 from public.orders where restaurant_id=v_order.restaurant_id and table_no=v_target.table_code and id<>v_order.id and status in ('new','accepted','preparing','ready','served')) then raise exception 'Target table already has an active order'; end if;
 update public.orders set table_no=v_target.table_code where id=v_order.id;
 insert into public.audit_logs(restaurant_id,actor_id,action,resource_type,resource_id,metadata) values(v_order.restaurant_id,auth.uid(),'table.order_transferred','order',v_order.id::text,jsonb_build_object('from_table',v_order.table_no,'to_table',v_target.table_code));
 return jsonb_build_object('order_id',v_order.id,'from_table',v_order.table_no,'to_table',v_target.table_code);
end $$;
revoke all on function public.save_restaurant_table(uuid,uuid,text,text,integer,text,numeric,numeric,text) from public,anon;
revoke all on function public.transfer_dine_in_order(uuid,uuid) from public,anon;
grant execute on function public.save_restaurant_table(uuid,uuid,text,text,integer,text,numeric,numeric,text) to authenticated;
grant execute on function public.transfer_dine_in_order(uuid,uuid) to authenticated;