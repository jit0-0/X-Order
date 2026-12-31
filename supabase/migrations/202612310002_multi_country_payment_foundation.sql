-- X-Order multi-country payments foundation.
-- Provider rows are disabled until onboarding and production approval.
alter table public.restaurants
  add column if not exists country_code text not null default 'NP',
  add column if not exists currency_code text not null default 'NPR';

alter table public.restaurants
  add constraint restaurants_country_code_chk check (country_code ~ '^[A-Z]{2}$') not valid;
alter table public.restaurants
  add constraint restaurants_currency_code_chk check (currency_code ~ '^[A-Z]{3}$') not valid;

create table if not exists public.payment_provider_catalog (
  provider_code text primary key,
  country_code text not null,
  display_name text not null,
  currency_codes text[] not null default '{}',
  payment_rails text[] not null default '{}',
  supports_refunds boolean not null default false,
  supports_recurring boolean not null default false,
  recurring_mode text not null default 'customer_approved',
  is_enabled boolean not null default false,
  availability_note text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint payment_provider_catalog_country_chk check (country_code ~ '^[A-Z]{2}$'),
  constraint payment_provider_catalog_recurring_mode_chk check (recurring_mode in ('none','customer_approved','mandate'))
);

create table if not exists public.restaurant_payment_methods (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  provider_code text not null references public.payment_provider_catalog(provider_code),
  enabled boolean not null default false,
  onboarding_status text not null default 'not_started',
  merchant_reference text,
  display_label text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (restaurant_id, provider_code),
  constraint restaurant_payment_methods_status_chk check (onboarding_status in ('not_started','pending','connected','restricted','disconnected'))
);

create table if not exists public.restaurant_billing_preferences (
  restaurant_id uuid primary key references public.restaurants(id) on delete cascade,
  preferred_provider_code text references public.payment_provider_catalog(provider_code),
  updated_at timestamptz not null default now()
);

create table if not exists public.payment_transactions (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid references public.restaurants(id) on delete set null,
  order_id uuid references public.orders(id) on delete set null,
  flow text not null,
  provider_code text not null,
  provider_transaction_id text,
  idempotency_key text not null,
  amount_minor bigint not null check (amount_minor >= 0),
  currency_code text not null check (currency_code ~ '^[A-Z]{3}$'),
  status text not null default 'created',
  verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (flow, idempotency_key),
  constraint payment_transactions_flow_chk check (flow in ('restaurant_order','xorder_subscription')),
  constraint payment_transactions_status_chk check (status in ('created','pending','succeeded','failed','cancelled','refunded','partially_refunded')),
  constraint payment_transactions_provider_chk check (provider_code ~ '^[a-z0-9_-]{2,40}$')
);

create index if not exists restaurant_payment_methods_restaurant_idx on public.restaurant_payment_methods (restaurant_id);
create index if not exists payment_transactions_restaurant_created_idx on public.payment_transactions (restaurant_id, created_at desc);
create index if not exists payment_transactions_order_idx on public.payment_transactions (order_id);

alter table public.payment_provider_catalog enable row level security;
alter table public.restaurant_payment_methods enable row level security;
alter table public.restaurant_billing_preferences enable row level security;
alter table public.payment_transactions enable row level security;

create policy "Active payment providers are readable" on public.payment_provider_catalog
for select to anon, authenticated using (is_enabled = true);

create policy "Restaurant managers can read payment methods" on public.restaurant_payment_methods
for select to authenticated using (public.xorder_has_restaurant_role(restaurant_id, array['owner','manager']));

create policy "Restaurant owners can manage payment methods" on public.restaurant_payment_methods
for all to authenticated
using (public.xorder_has_restaurant_role(restaurant_id, array['owner']))
with check (public.xorder_has_restaurant_role(restaurant_id, array['owner']) and (enabled = false or onboarding_status = 'connected'));

create policy "Restaurant owners can read billing preferences" on public.restaurant_billing_preferences
for select to authenticated using (public.xorder_has_restaurant_role(restaurant_id, array['owner']));

create policy "Restaurant owners can manage billing preferences" on public.restaurant_billing_preferences
for all to authenticated
using (public.xorder_has_restaurant_role(restaurant_id, array['owner']))
with check (
  public.xorder_has_restaurant_role(restaurant_id, array['owner'])
  and (
    preferred_provider_code is null
    or exists (
      select 1
      from public.payment_provider_catalog p
      join public.restaurant_payment_methods m
        on m.provider_code = p.provider_code and m.restaurant_id = restaurant_id
       and m.enabled = true and m.onboarding_status = 'connected'
      join public.restaurants r on r.id = restaurant_id and r.country_code = p.country_code
      where p.provider_code = preferred_provider_code and p.is_enabled = true
    )
  )
);

create policy "Restaurant managers can read payment transactions" on public.payment_transactions
for select to authenticated
using (restaurant_id is not null and public.xorder_has_restaurant_role(restaurant_id, array['owner','manager']));

revoke all on public.payment_provider_catalog from anon, authenticated;
grant select on public.payment_provider_catalog to anon, authenticated;
revoke all on public.restaurant_payment_methods from anon, authenticated;
grant select, delete on public.restaurant_payment_methods to authenticated;
grant insert (restaurant_id, provider_code, enabled, display_label) on public.restaurant_payment_methods to authenticated;
grant update (enabled, display_label, updated_at) on public.restaurant_payment_methods to authenticated;
revoke all on public.restaurant_billing_preferences from anon, authenticated;
grant select, insert, update, delete on public.restaurant_billing_preferences to authenticated;
revoke all on public.payment_transactions from anon, authenticated;
grant select on public.payment_transactions to authenticated;

insert into public.payment_provider_catalog
(provider_code,country_code,display_name,currency_codes,payment_rails,supports_refunds,supports_recurring,recurring_mode,is_enabled,availability_note)
values
('esewa','NP','eSewa',array['NPR'],array['wallet','mobile_app'],true,false,'customer_approved',false,'Requires merchant onboarding and verified integration credentials.'),
('khalti','NP','Khalti',array['NPR'],array['wallet','mobile_app'],true,false,'customer_approved',false,'Requires merchant onboarding and verified integration credentials.'),
('fonepay','NP','Fonepay',array['NPR'],array['qr','mobile_banking'],true,false,'customer_approved',false,'Requires merchant onboarding and verified integration credentials.'),
('razorpay','IN','Razorpay',array['INR'],array['upi','card','net_banking','wallet'],true,false,'customer_approved',false,'Requires eligible India-based merchant onboarding and provider approval.'),
('cashfree','IN','Cashfree Payments',array['INR'],array['upi','card','net_banking','wallet'],true,false,'customer_approved',false,'Requires eligible India-based merchant onboarding and provider approval.'),
('jazzcash','PK','JazzCash',array['PKR'],array['wallet','mobile_account'],true,false,'customer_approved',false,'Requires merchant onboarding and verified integration credentials.'),
('easypaisa','PK','Easypaisa',array['PKR'],array['wallet','mobile_account'],true,false,'customer_approved',false,'Requires merchant onboarding and verified integration credentials.')
on conflict (provider_code) do nothing;

-- Additional privilege hardening: merchant onboarding status is server-managed.
revoke all on public.restaurant_payment_methods from anon, authenticated;
grant select, delete on public.restaurant_payment_methods to authenticated;
grant insert (restaurant_id, provider_code, enabled, display_label) on public.restaurant_payment_methods to authenticated;
grant update (enabled, display_label, updated_at) on public.restaurant_payment_methods to authenticated;
