-- Physical stocktake snapshots and atomic inventory reconciliation.
create table if not exists public.stocktake_sessions (
 id uuid primary key default gen_random_uuid(),
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 status text not null default 'completed' check(status in ('completed')),
 note text not null default '',
 counted_by uuid references auth.users(id),
 completed_at timestamptz not null default now(),
 created_at timestamptz not null default now()
);
create table if not exists public.stocktake_lines (
 id uuid primary key default gen_random_uuid(),
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 session_id uuid not null references public.stocktake_sessions(id) on delete cascade,
 ingredient_id uuid not null references public.ingredients(id),
 system_quantity numeric not null,
 counted_quantity numeric not null check(counted_quantity>=0),
 variance numeric not null,
 created_at timestamptz not null default now(),
 unique(session_id,ingredient_id)
);
create index if not exists stocktake_sessions_restaurant_completed_idx on public.stocktake_sessions(restaurant_id,completed_at desc);
create index if not exists stocktake_lines_session_idx on public.stocktake_lines(session_id);
alter table public.stocktake_sessions enable row level security;
alter table public.stocktake_lines enable row level security;
drop policy if exists stocktake_sessions_team_read on public.stocktake_sessions;
create policy stocktake_sessions_team_read on public.stocktake_sessions for select to authenticated using(public.xorder_has_restaurant_role(restaurant_id,array['owner','manager','staff','kitchen']));
drop policy if exists stocktake_lines_team_read on public.stocktake_lines;
create policy stocktake_lines_team_read on public.stocktake_lines for select to authenticated using(public.xorder_has_restaurant_role(restaurant_id,array['owner','manager','staff','kitchen']));
create or replace function public.complete_stocktake(p_restaurant_id uuid,p_counts jsonb,p_note text default '')
returns jsonb language plpgsql security definer set search_path=pg_catalog,public
as $$
declare v_user uuid:=auth.uid(); v_role text; v_session uuid; v_row record; v_count numeric; v_system numeric; v_variance numeric; v_counted int:=0;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 select role into v_role from public.restaurant_memberships where restaurant_id=p_restaurant_id and user_id=v_user and status='active';
 if v_role not in ('owner','manager') then raise exception 'Owner or manager access required'; end if;
 if p_counts is null or jsonb_typeof(p_counts)<>'array' or jsonb_array_length(p_counts)=0 then raise exception 'Enter at least one stock count'; end if;
 if exists(select 1 from jsonb_array_elements(p_counts) x where coalesce(x->>'ingredient_id','')='' or coalesce(x->>'counted_quantity','') !~ '^([0-9]+)(\\.[0-9]+)?$') then raise exception 'Every count must have a valid non-negative quantity'; end if;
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
   select p_restaurant_id,v_row.ingredient_id,'adjustment',v_variance,average_unit_cost,v_session::text,case when coalesce(p_note,'')='' then 'Stocktake adjustment' else 'Stocktake: '||left(p_note,200) end,v_user from public.ingredients where id=v_row.ingredient_id;
  end if;
  v_counted:=v_counted+1;
 end loop;
 insert into public.audit_logs(restaurant_id,actor_id,action,resource_type,resource_id,metadata) values(p_restaurant_id,v_user,'inventory.stocktake_completed','stocktake',v_session::text,jsonb_build_object('lines_counted',v_counted,'note',left(coalesce(p_note,''),500)));
 return jsonb_build_object('session_id',v_session,'lines_counted',v_counted);
end $$;
revoke all on function public.complete_stocktake(uuid,jsonb,text) from public,anon;
grant execute on function public.complete_stocktake(uuid,jsonb,text) to authenticated;
