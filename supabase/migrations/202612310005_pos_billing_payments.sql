-- Cashier POS, bill snapshots, tax settings, and split/manual payment ledger.
create table if not exists public.restaurant_pos_settings (
  restaurant_id uuid primary key references public.restaurants(id) on delete cascade,
  tax_rate numeric(6,3) not null default 0 check (tax_rate between 0 and 100),
  service_charge_rate numeric(6,3) not null default 0 check (service_charge_rate between 0 and 100),
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);
alter table public.restaurant_pos_settings enable row level security;
drop policy if exists "POS settings team read" on public.restaurant_pos_settings;
create policy "POS settings team read" on public.restaurant_pos_settings for select to authenticated
using (public.xorder_has_restaurant_role(restaurant_id,array['owner','manager','staff']));
drop policy if exists "POS settings managers insert" on public.restaurant_pos_settings;
create policy "POS settings managers insert" on public.restaurant_pos_settings for insert to authenticated
with check (public.xorder_has_restaurant_role(restaurant_id,array['owner','manager']));
drop policy if exists "POS settings managers update" on public.restaurant_pos_settings;
create policy "POS settings managers update" on public.restaurant_pos_settings for update to authenticated
using (public.xorder_has_restaurant_role(restaurant_id,array['owner','manager']))
with check (public.xorder_has_restaurant_role(restaurant_id,array['owner','manager']));

alter table public.orders add column if not exists subtotal numeric(12,2) not null default 0 check (subtotal>=0);
alter table public.orders add column if not exists discount_amount numeric(12,2) not null default 0 check (discount_amount>=0);
alter table public.orders add column if not exists tax_amount numeric(12,2) not null default 0 check (tax_amount>=0);
alter table public.orders add column if not exists service_charge_amount numeric(12,2) not null default 0 check (service_charge_amount>=0);
alter table public.orders add column if not exists payment_status text not null default 'unpaid' check (payment_status in ('unpaid','partial','paid','refunded'));
alter table public.orders add column if not exists amount_paid numeric(12,2) not null default 0 check (amount_paid>=0);
alter table public.orders add column if not exists bill_number text;
create unique index if not exists orders_restaurant_bill_number_uq on public.orders(restaurant_id,bill_number) where bill_number is not null;

create table if not exists public.order_payments (
 id uuid primary key default gen_random_uuid(),
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 order_id uuid not null references public.orders(id) on delete cascade,
 method text not null check (method in ('cash','card','bank_transfer','wallet_manual','other')),
 amount numeric(12,2) not null check (amount>0),
 reference text,
 idempotency_key text not null,
 recorded_by uuid not null references auth.users(id),
 created_at timestamptz not null default now(),
 unique(restaurant_id,idempotency_key)
);
create index if not exists order_payments_order_created_idx on public.order_payments(order_id,created_at);
alter table public.order_payments enable row level security;
drop policy if exists "Order payment team read" on public.order_payments;
create policy "Order payment team read" on public.order_payments for select to authenticated
using (public.xorder_has_restaurant_role(restaurant_id,array['owner','manager','staff']));

create or replace function public.orders_before_insert()
returns trigger language plpgsql security definer set search_path=pg_catalog,public
as $$
declare line jsonb; item_row record; qty integer; computed_total numeric:=0;
 normalized_lines jsonb:='[]'::jsonb; recent_count integer; staff_pos boolean:=false;
begin
 if not exists(select 1 from public.restaurants r where r.id=new.restaurant_id and r.is_published=true) then
   if not (auth.uid() is not null and exists(select 1 from public.restaurant_memberships m where m.restaurant_id=new.restaurant_id and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','manager','staff'))) then
     raise exception 'Restaurant is not accepting public orders';
   end if;
 end if;
 staff_pos:=new.source='staff' and auth.uid() is not null and exists(select 1 from public.restaurant_memberships m where m.restaurant_id=new.restaurant_id and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','manager','staff'));
 new.status:='new';new.payment:='unpaid';new.pay_method:='';new.paid_at:=null;
 new.table_no:=left(coalesce(new.table_no,''),32);new.note:=left(coalesce(new.note,''),300);
 new.customer_name:=left(btrim(coalesce(new.customer_name,'')),80);new.customer_phone:=left(btrim(coalesce(new.customer_phone,'')),32);
 if new.lines is null or jsonb_typeof(new.lines)<>'array' or jsonb_array_length(new.lines) not between 1 and 30 then raise exception 'Invalid order lines';end if;
 if not staff_pos then
   select count(*) into recent_count from public.orders o where o.restaurant_id=new.restaurant_id and o.table_no=new.table_no and o.created_at>now()-interval '1 minute';
   if recent_count>=8 then raise exception 'Too many orders, please wait a moment';end if;
 end if;
 for line in select value from jsonb_array_elements(new.lines) loop
   qty:=coalesce((line->>'q')::integer,0);
   if qty<1 or qty>20 then raise exception 'Invalid item quantity';end if;
   select i.id,i.name,i.price into item_row from public.items i where i.id=(line->>'id')::uuid and i.restaurant_id=new.restaurant_id and i.available=true and i.is_active=true and coalesce(i.is_archived,false)=false;
   if not found then raise exception 'An item is no longer available';end if;
   computed_total:=computed_total+item_row.price*qty;
   normalized_lines:=normalized_lines||jsonb_build_array(jsonb_build_object('id',item_row.id,'n',item_row.name,'p',item_row.price,'q',qty));
 end loop;
 new.lines:=normalized_lines;
 if staff_pos then
   if round(coalesce(new.subtotal,0),2)<>round(computed_total,2) then raise exception 'POS subtotal does not match current menu prices';end if;
   if new.discount_amount<0 or new.discount_amount>computed_total then raise exception 'Invalid POS discount';end if;
   if round(new.total,2)<>round(computed_total-new.discount_amount+new.tax_amount+new.service_charge_amount,2) then raise exception 'POS total does not match its bill components';end if;
 else
   new.subtotal:=computed_total;new.discount_amount:=0;new.tax_amount:=0;new.service_charge_amount:=0;new.total:=computed_total;
   new.payment_status:='unpaid';new.amount_paid:=0;
 end if;
 if new.public_order_token is null then new.public_order_token:=gen_random_uuid();end if;
 return new;
end $$;

create or replace function public.create_pos_order(
 p_restaurant_id uuid,p_lines jsonb,p_order_type text default 'dine_in',
 p_table_no text default '',p_customer_name text default '',p_customer_phone text default '',
 p_note text default '',p_discount_amount numeric default 0
) returns jsonb language plpgsql security definer set search_path=pg_catalog,public
as $$
declare v_user uuid:=auth.uid(); v_role text; v_settings public.restaurant_pos_settings%rowtype;
 v_line jsonb; v_item public.items%rowtype; v_qty integer; v_subtotal numeric(12,2):=0;
 v_discount numeric(12,2); v_tax numeric(12,2); v_service numeric(12,2); v_total numeric(12,2);
 v_snapshot jsonb:='[]'::jsonb; v_order_id uuid; v_bill text;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if p_order_type not in ('dine_in','takeaway','pickup','delivery') then raise exception 'Invalid order type'; end if;
 if p_lines is null or jsonb_typeof(p_lines)<>'array' or jsonb_array_length(p_lines)=0 or jsonb_array_length(p_lines)>30 then raise exception 'Add between 1 and 30 menu items'; end if;
 select role into v_role from public.restaurant_memberships where restaurant_id=p_restaurant_id and user_id=v_user and status='active';
 if not found or v_role not in ('owner','manager','staff') then raise exception 'Cashier access required'; end if;
 select * into v_settings from public.restaurant_pos_settings where restaurant_id=p_restaurant_id;
 v_discount:=coalesce(p_discount_amount,0);
 for v_line in select value from jsonb_array_elements(p_lines) loop
   v_qty:=(v_line->>'quantity')::integer;
   if v_qty<1 or v_qty>20 then raise exception 'Quantity must be between 1 and 20'; end if;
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
 values(p_restaurant_id,coalesce(p_table_no,''),coalesce(p_note,''),v_snapshot,v_total,'new','unpaid','',p_order_type,coalesce(p_customer_name,''),coalesce(p_customer_phone,''),'staff',v_subtotal,v_discount,v_tax,v_service,'unpaid',0,v_bill)
 returning id into v_order_id;
 return jsonb_build_object('order_id',v_order_id,'bill_number',v_bill,'subtotal',v_subtotal,'discount',v_discount,'tax',v_tax,'service_charge',v_service,'total',v_total,'currency_code',(select currency_code from public.restaurants where id=p_restaurant_id));
end $$;
revoke all on function public.create_pos_order(uuid,jsonb,text,text,text,text,text,numeric) from public,anon;
grant execute on function public.create_pos_order(uuid,jsonb,text,text,text,text,text,numeric) to authenticated;

create or replace function public.record_order_payment(
 p_order_id uuid,p_method text,p_amount numeric,p_idempotency_key text,p_reference text default null
) returns jsonb language plpgsql security definer set search_path=pg_catalog,public
as $$
declare v_user uuid:=auth.uid(); v_order public.orders%rowtype; v_role text;
 v_existing public.order_payments%rowtype; v_paid numeric(12,2); v_status text; v_methods integer; v_payment_id uuid;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if p_method not in ('cash','card','bank_transfer','wallet_manual','other') then raise exception 'Unsupported manual payment method'; end if;
 if p_amount is null or p_amount<=0 then raise exception 'Payment amount must be positive'; end if;
 if p_idempotency_key is null or length(p_idempotency_key)<8 or length(p_idempotency_key)>120 then raise exception 'A valid idempotency key is required'; end if;
 select * into v_order from public.orders where id=p_order_id for update;
 if not found then raise exception 'Order not found'; end if;
 select role into v_role from public.restaurant_memberships where restaurant_id=v_order.restaurant_id and user_id=v_user and status='active';
 if not found or v_role not in ('owner','manager','staff') then raise exception 'Cashier access required'; end if;
 select * into v_existing from public.order_payments where restaurant_id=v_order.restaurant_id and idempotency_key=p_idempotency_key;
 if found then
   if v_existing.order_id<>p_order_id or v_existing.amount<>p_amount or v_existing.method<>p_method then raise exception 'Idempotency key was already used for a different payment'; end if;
   return jsonb_build_object('payment_id',v_existing.id,'duplicate',true,'payment_status',v_order.payment_status,'amount_paid',v_order.amount_paid,'balance_due',greatest(v_order.total-v_order.amount_paid,0));
 end if;
 if v_order.status in ('cancelled','rejected') then raise exception 'Cannot pay a cancelled or rejected order'; end if;
 if v_order.payment_status='refunded' then raise exception 'Cannot add payment to a refunded order'; end if;
 if round(v_order.amount_paid+p_amount,2)>v_order.total then raise exception 'Payment exceeds the outstanding balance'; end if;
 insert into public.order_payments(restaurant_id,order_id,method,amount,reference,idempotency_key,recorded_by)
 values(v_order.restaurant_id,p_order_id,p_method,p_amount,nullif(trim(p_reference),''),p_idempotency_key,v_user)
 returning id into v_payment_id;
 select round(coalesce(sum(amount),0),2),count(distinct method) into v_paid,v_methods from public.order_payments where order_id=p_order_id;
 v_status:=case when v_paid>=v_order.total then 'paid' when v_paid>0 then 'partial' else 'unpaid' end;
 update public.orders set amount_paid=v_paid,payment_status=v_status,payment=case when v_status='paid' then 'paid' else 'unpaid' end,
 pay_method=case when v_status='paid' and v_methods>1 then 'split' when v_status='paid' then p_method else 'partial' end,
 paid_at=case when v_status='paid' then coalesce(paid_at,now()) else null end where id=p_order_id;
 insert into public.audit_logs(restaurant_id,actor_id,action,resource_type,resource_id,metadata)
 values(v_order.restaurant_id,v_user,'order.payment_recorded','order',p_order_id::text,jsonb_build_object('payment_id',v_payment_id,'method',p_method,'amount',p_amount,'payment_status',v_status));
 return jsonb_build_object('payment_id',v_payment_id,'duplicate',false,'payment_status',v_status,'amount_paid',v_paid,'balance_due',greatest(v_order.total-v_paid,0));
end $$;
revoke all on function public.record_order_payment(uuid,text,numeric,text,text) from public,anon;
grant execute on function public.record_order_payment(uuid,text,numeric,text,text) to authenticated;
