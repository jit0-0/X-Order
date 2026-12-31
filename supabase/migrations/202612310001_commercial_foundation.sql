-- X-Order commercial foundation: additive tenant, subscription and audit structures.
-- Existing restaurant/order/menu tables are preserved; no rows are deleted.

create table if not exists public.restaurant_memberships (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner','manager','staff','kitchen')),
  status text not null default 'active' check (status in ('invited','active','suspended')),
  invited_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (restaurant_id, user_id)
);

create index if not exists restaurant_memberships_user_idx
  on public.restaurant_memberships(user_id, status);
create index if not exists restaurant_memberships_restaurant_idx
  on public.restaurant_memberships(restaurant_id, status);

insert into public.restaurant_memberships (restaurant_id, user_id, role, status)
select r.id, r.owner_id, 'owner', 'active'
from public.restaurants r
where r.owner_id is not null
on conflict (restaurant_id, user_id) do nothing;

create or replace function public.xorder_has_restaurant_role(
  p_restaurant_id uuid,
  p_roles text[] default null
) returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select exists (
    select 1
    from public.restaurant_memberships m
    where m.restaurant_id = p_restaurant_id
      and m.user_id = (select auth.uid())
      and m.status = 'active'
      and (p_roles is null or m.role = any(p_roles))
  );
$$;

revoke all on function public.xorder_has_restaurant_role(uuid, text[]) from public, anon;
grant execute on function public.xorder_has_restaurant_role(uuid, text[]) to authenticated;

create table if not exists public.subscription_plans (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[a-z0-9_]{2,40}$'),
  name text not null,
  description text not null default '',
  currency text not null default 'NPR' check (currency ~ '^[A-Z]{3}$'),
  monthly_price_minor bigint check (monthly_price_minor is null or monthly_price_minor >= 0),
  yearly_price_minor bigint check (yearly_price_minor is null or yearly_price_minor >= 0),
  entitlements jsonb not null default '{}'::jsonb check (jsonb_typeof(entitlements) = 'object'),
  is_public boolean not null default true,
  is_active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

insert into public.subscription_plans
  (code, name, description, entitlements, sort_order)
values
  ('starter', 'Starter', 'Essential digital menu and ordering', '{"branches":1,"staff":3,"menu_items":100,"analytics":"basic","qr_ordering":true}'::jsonb, 1),
  ('professional', 'Professional', 'Advanced restaurant and kitchen operations', '{"branches":3,"staff":15,"menu_items":500,"analytics":"advanced","qr_ordering":true,"kitchen_display":true,"staff_roles":true}'::jsonb, 2),
  ('business', 'Business', 'Multi-branch operations and advanced controls', '{"branches":20,"staff":100,"menu_items":5000,"analytics":"advanced","qr_ordering":true,"kitchen_display":true,"staff_roles":true,"multi_branch":true,"integrations":true}'::jsonb, 3)
on conflict (code) do nothing;

create table if not exists public.restaurant_subscriptions (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  plan_id uuid not null references public.subscription_plans(id) on delete restrict,
  status text not null default 'trialing'
    check (status in ('trialing','active','past_due','canceled','expired','incomplete')),
  billing_interval text not null default 'month' check (billing_interval in ('month','year')),
  provider text not null default 'manual',
  provider_customer_id text,
  provider_subscription_id text,
  current_period_start timestamptz,
  current_period_end timestamptz,
  trial_ends_at timestamptz,
  cancel_at_period_end boolean not null default false,
  canceled_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists restaurant_subscriptions_provider_idx
  on public.restaurant_subscriptions(provider, provider_subscription_id)
  where provider_subscription_id is not null;
create index if not exists restaurant_subscriptions_restaurant_idx
  on public.restaurant_subscriptions(restaurant_id, created_at desc);

create table if not exists public.billing_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null,
  provider_event_id text not null,
  restaurant_id uuid references public.restaurants(id) on delete set null,
  event_type text not null,
  payload jsonb not null default '{}'::jsonb,
  processing_status text not null default 'received'
    check (processing_status in ('received','processed','failed','ignored')),
  processed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (provider, provider_event_id)
);

create table if not exists public.order_status_events (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  previous_status text,
  new_status text not null,
  changed_by uuid references auth.users(id) on delete set null,
  note text not null default '',
  created_at timestamptz not null default now()
);
create index if not exists order_status_events_order_idx
  on public.order_status_events(order_id, created_at);

create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid references public.restaurants(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  action text not null,
  resource_type text not null,
  resource_id text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists audit_logs_restaurant_created_idx
  on public.audit_logs(restaurant_id, created_at desc);

alter table public.restaurants
  add column if not exists description text not null default '',
  add column if not exists logo_url text,
  add column if not exists is_published boolean not null default false,
  add column if not exists timezone text not null default 'Asia/Kathmandu',
  add column if not exists updated_at timestamptz not null default now();

alter table public.items
  add column if not exists sort_order integer not null default 0,
  add column if not exists is_featured boolean not null default false,
  add column if not exists prep_time_minutes integer check (prep_time_minutes is null or prep_time_minutes between 0 and 240),
  add column if not exists updated_at timestamptz not null default now();

alter table public.orders
  add column if not exists order_type text not null default 'dine_in'
    check (order_type in ('dine_in','takeaway','pickup','delivery')),
  add column if not exists customer_name text not null default '',
  add column if not exists customer_phone text not null default '',
  add column if not exists source text not null default 'qr'
    check (source in ('qr','staff','online','admin')),
  add column if not exists idempotency_key text,
  add column if not exists accepted_at timestamptz,
  add column if not exists ready_at timestamptz,
  add column if not exists completed_at timestamptz;

create unique index if not exists orders_restaurant_idempotency_idx
  on public.orders(restaurant_id, idempotency_key)
  where idempotency_key is not null;

alter table public.restaurant_memberships enable row level security;
alter table public.subscription_plans enable row level security;
alter table public.restaurant_subscriptions enable row level security;
alter table public.billing_events enable row level security;
alter table public.order_status_events enable row level security;
alter table public.audit_logs enable row level security;

drop policy if exists "xorder memberships read" on public.restaurant_memberships;
create policy "xorder memberships read" on public.restaurant_memberships
for select to authenticated
using (user_id = (select auth.uid()) or public.xorder_has_restaurant_role(restaurant_id, array['owner']));

drop policy if exists "xorder plans public read" on public.subscription_plans;
create policy "xorder plans public read" on public.subscription_plans
for select to anon, authenticated
using (is_public = true and is_active = true);

drop policy if exists "xorder subscriptions owner read" on public.restaurant_subscriptions;
create policy "xorder subscriptions owner read" on public.restaurant_subscriptions
for select to authenticated
using (public.xorder_has_restaurant_role(restaurant_id, array['owner']));

drop policy if exists "xorder billing owner read" on public.billing_events;
create policy "xorder billing owner read" on public.billing_events
for select to authenticated
using (restaurant_id is not null and public.xorder_has_restaurant_role(restaurant_id, array['owner']));

drop policy if exists "xorder order events team read" on public.order_status_events;
create policy "xorder order events team read" on public.order_status_events
for select to authenticated
using (public.xorder_has_restaurant_role(restaurant_id, array['owner','manager','staff','kitchen']));

drop policy if exists "xorder audit owner read" on public.audit_logs;
create policy "xorder audit owner read" on public.audit_logs
for select to authenticated
using (restaurant_id is not null and public.xorder_has_restaurant_role(restaurant_id, array['owner']));

revoke all on public.billing_events from anon, authenticated;
grant select on public.billing_events to authenticated;
revoke insert, update, delete on public.restaurant_subscriptions from anon, authenticated;
grant select on public.restaurant_subscriptions to authenticated;
revoke insert, update, delete on public.subscription_plans from anon, authenticated;
grant select on public.subscription_plans to anon, authenticated;
revoke insert, update, delete on public.audit_logs from anon, authenticated;
grant select on public.audit_logs to authenticated;
revoke insert, update, delete on public.order_status_events from anon, authenticated;
grant select on public.order_status_events to authenticated;

comment on table public.restaurant_memberships is 'X-Order tenant membership and restaurant-scoped roles.';
comment on table public.subscription_plans is 'Public subscription catalogue; prices remain unset until commercially approved.';
comment on table public.restaurant_subscriptions is 'Server-managed subscription lifecycle and provider references.';
comment on table public.billing_events is 'Verified provider webhook events; service-side processing only.';
comment on table public.audit_logs is 'Restaurant-scoped audit trail; writes are server-side only.';
