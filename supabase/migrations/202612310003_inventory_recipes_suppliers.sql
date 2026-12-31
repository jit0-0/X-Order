-- Inventory, recipe costing, supplier and purchase-order foundation.
create table if not exists public.ingredients (
 id uuid primary key default gen_random_uuid(),
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 name text not null check (length(btrim(name)) between 1 and 120),
 sku text,
 unit text not null check (unit in ('g','kg','ml','l','piece','pack')),
 stock_quantity numeric(14,3) not null default 0 check (stock_quantity >= 0),
 reorder_level numeric(14,3) not null default 0 check (reorder_level >= 0),
 average_unit_cost numeric(14,4) not null default 0 check (average_unit_cost >= 0),
 is_active boolean not null default true,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(restaurant_id,name),
 unique(restaurant_id,sku)
);
create table if not exists public.item_recipes (
 id uuid primary key default gen_random_uuid(),
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 item_id uuid not null references public.items(id) on delete cascade,
 yield_quantity numeric(12,3) not null default 1 check(yield_quantity>0),
 instructions text not null default '',
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(restaurant_id,item_id)
);
create table if not exists public.recipe_ingredients (
 id uuid primary key default gen_random_uuid(),
 recipe_id uuid not null references public.item_recipes(id) on delete cascade,
 ingredient_id uuid not null references public.ingredients(id) on delete restrict,
 quantity numeric(14,3) not null check(quantity>0),
 created_at timestamptz not null default now(),
 unique(recipe_id,ingredient_id)
);
create table if not exists public.inventory_movements (
 id uuid primary key default gen_random_uuid(),
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 ingredient_id uuid not null references public.ingredients(id) on delete restrict,
 movement_type text not null check(movement_type in ('receipt','waste','consumption','adjustment','return')),
 quantity_delta numeric(14,3) not null check(quantity_delta<>0),
 unit_cost numeric(14,4) not null default 0 check(unit_cost>=0),
 reference text,
 note text not null default '',
 created_by uuid references auth.users(id) on delete set null,
 created_at timestamptz not null default now()
);
create table if not exists public.suppliers (
 id uuid primary key default gen_random_uuid(),
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 name text not null check(length(btrim(name)) between 1 and 160),
 contact_name text not null default '',
 phone text not null default '',
 email text not null default '',
 address text not null default '',
 notes text not null default '',
 is_active boolean not null default true,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists public.purchase_orders (
 id uuid primary key default gen_random_uuid(),
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 supplier_id uuid references public.suppliers(id) on delete set null,
 order_number text not null,
 status text not null default 'draft' check(status in ('draft','sent','partially_received','received','cancelled')),
 expected_at date,
 notes text not null default '',
 subtotal numeric(14,2) not null default 0 check(subtotal>=0),
 created_by uuid references auth.users(id) on delete set null,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(restaurant_id,order_number)
);
create table if not exists public.purchase_order_lines (
 id uuid primary key default gen_random_uuid(),
 purchase_order_id uuid not null references public.purchase_orders(id) on delete cascade,
 ingredient_id uuid not null references public.ingredients(id) on delete restrict,
 quantity_ordered numeric(14,3) not null check(quantity_ordered>0),
 quantity_received numeric(14,3) not null default 0 check(quantity_received>=0 and quantity_received<=quantity_ordered),
 unit_cost numeric(14,4) not null default 0 check(unit_cost>=0),
 created_at timestamptz not null default now(),
 unique(purchase_order_id,ingredient_id)
);
create index if not exists ingredients_restaurant_active_idx on public.ingredients(restaurant_id,is_active);
create index if not exists inventory_movements_restaurant_created_idx on public.inventory_movements(restaurant_id,created_at desc);
create index if not exists item_recipes_restaurant_idx on public.item_recipes(restaurant_id,item_id);
create index if not exists purchase_orders_restaurant_created_idx on public.purchase_orders(restaurant_id,created_at desc);
alter table public.ingredients enable row level security;
alter table public.item_recipes enable row level security;
alter table public.recipe_ingredients enable row level security;
alter table public.inventory_movements enable row level security;
alter table public.suppliers enable row level security;
alter table public.purchase_orders enable row level security;
alter table public.purchase_order_lines enable row level security;
create policy "ingredients team read" on public.ingredients for select to authenticated using(public.xorder_has_restaurant_role(restaurant_id,array['owner','manager','kitchen']));
create policy "ingredients managers write" on public.ingredients for all to authenticated using(public.xorder_has_restaurant_role(restaurant_id,array['owner','manager'])) with check(public.xorder_has_restaurant_role(restaurant_id,array['owner','manager']));
create policy "recipes team read" on public.item_recipes for select to authenticated using(public.xorder_has_restaurant_role(restaurant_id,array['owner','manager','kitchen']));
create policy "recipes managers write" on public.item_recipes for all to authenticated using(public.xorder_has_restaurant_role(restaurant_id,array['owner','manager'])) with check(public.xorder_has_restaurant_role(restaurant_id,array['owner','manager']));
create policy "recipe ingredients team read" on public.recipe_ingredients for select to authenticated using(exists(select 1 from public.item_recipes r where r.id=recipe_id and public.xorder_has_restaurant_role(r.restaurant_id,array['owner','manager','kitchen'])));
create policy "recipe ingredients managers write" on public.recipe_ingredients for all to authenticated using(exists(select 1 from public.item_recipes r where r.id=recipe_id and public.xorder_has_restaurant_role(r.restaurant_id,array['owner','manager']))) with check(exists(select 1 from public.item_recipes r where r.id=recipe_id and public.xorder_has_restaurant_role(r.restaurant_id,array['owner','manager'])));
create policy "inventory movement team read" on public.inventory_movements for select to authenticated using(public.xorder_has_restaurant_role(restaurant_id,array['owner','manager','kitchen']));
create policy "suppliers managers access" on public.suppliers for all to authenticated using(public.xorder_has_restaurant_role(restaurant_id,array['owner','manager'])) with check(public.xorder_has_restaurant_role(restaurant_id,array['owner','manager']));
create policy "purchase orders managers access" on public.purchase_orders for all to authenticated using(public.xorder_has_restaurant_role(restaurant_id,array['owner','manager'])) with check(public.xorder_has_restaurant_role(restaurant_id,array['owner','manager']));
create policy "purchase lines managers access" on public.purchase_order_lines for all to authenticated using(exists(select 1 from public.purchase_orders p where p.id=purchase_order_id and public.xorder_has_restaurant_role(p.restaurant_id,array['owner','manager']))) with check(exists(select 1 from public.purchase_orders p where p.id=purchase_order_id and public.xorder_has_restaurant_role(p.restaurant_id,array['owner','manager'])));
create or replace function public.record_inventory_movement(p_ingredient_id uuid,p_movement_type text,p_quantity numeric,p_unit_cost numeric default 0,p_note text default '')
returns uuid language plpgsql security definer set search_path=pg_catalog,public as $$
declare ing public.ingredients%rowtype; delta numeric; movement_id uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_quantity is null or p_quantity<=0 then raise exception 'Quantity must be greater than zero'; end if;
 if p_unit_cost is null or p_unit_cost<0 then raise exception 'Unit cost cannot be negative'; end if;
 if p_movement_type not in ('receipt','waste','consumption','adjustment','return') then raise exception 'Invalid movement type'; end if;
 select * into ing from public.ingredients where id=p_ingredient_id for update;
 if not found then raise exception 'Ingredient not found'; end if;
 if not public.xorder_has_restaurant_role(ing.restaurant_id,array['owner','manager']) then raise exception 'Manager permission required'; end if;
 delta:=case when p_movement_type in ('receipt','return','adjustment') then p_quantity else -p_quantity end;
 if ing.stock_quantity+delta<0 then raise exception 'Insufficient stock'; end if;
 update public.ingredients set stock_quantity=stock_quantity+delta,
  average_unit_cost=case when p_movement_type='receipt' then ((stock_quantity*average_unit_cost)+(p_quantity*p_unit_cost))/greatest(stock_quantity+p_quantity,0.001) else average_unit_cost end,
  updated_at=now() where id=ing.id;
 insert into public.inventory_movements(restaurant_id,ingredient_id,movement_type,quantity_delta,unit_cost,note,created_by)
 values(ing.restaurant_id,ing.id,p_movement_type,delta,p_unit_cost,coalesce(p_note,''),auth.uid()) returning id into movement_id;
 insert into public.audit_logs(restaurant_id,actor_id,action,resource_type,resource_id,metadata)
 values(ing.restaurant_id,auth.uid(),'inventory.'||p_movement_type,'ingredient',ing.id::text,jsonb_build_object('quantity_delta',delta,'unit_cost',p_unit_cost));
 return movement_id;
end $$;
revoke all on function public.record_inventory_movement(uuid,text,numeric,numeric,text) from public,anon;
grant execute on function public.record_inventory_movement(uuid,text,numeric,numeric,text) to authenticated;
