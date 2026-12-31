# X-Order logical ERD

This is the logical target model. Solid relations represent tables already present in the current database; dotted relations or entities marked **planned** represent the intended production expansion.

```mermaid
erDiagram
  AUTH_USERS ||--o{ RESTAURANT_MEMBERSHIPS : joins
  RESTAURANTS ||--o{ RESTAURANT_MEMBERSHIPS : has
  RESTAURANTS ||--o{ ITEMS : offers
  RESTAURANTS ||--o{ ORDERS : receives
  RESTAURANTS ||--o{ RESTAURANT_PAYMENT_METHODS : configures
  RESTAURANTS ||--o| RESTAURANT_BILLING_PREFERENCES : selects
  RESTAURANTS ||--o{ RESTAURANT_SUBSCRIPTIONS : subscribes
  RESTAURANTS ||--o{ PAYMENT_TRANSACTIONS : records
  RESTAURANTS ||--o| RESTAURANT_POS_SETTINGS : configures
  RESTAURANTS ||--o{ ORDER_PAYMENTS : receives
  RESTAURANTS ||--o{ AUDIT_LOGS : audits
  RESTAURANTS ||--o{ BILLING_EVENTS : receives
  RESTAURANTS ||--o{ ORDER_STATUS_EVENTS : tracks
  ORDERS ||--o{ ORDER_STATUS_EVENTS : changes
  ORDERS ||--o{ PAYMENT_TRANSACTIONS : paid_by
  ORDERS ||--o{ ORDER_PAYMENTS : settled_by
  SUBSCRIPTION_PLANS ||--o{ RESTAURANT_SUBSCRIPTIONS : prices
  PAYMENT_PROVIDER_CATALOG ||--o{ RESTAURANT_PAYMENT_METHODS : available_as
  PAYMENT_PROVIDER_CATALOG ||--o{ RESTAURANT_BILLING_PREFERENCES : preferred_by
  PAYMENT_PROVIDER_CATALOG ||--o{ PAYMENT_TRANSACTIONS : processes
  RESTAURANTS ||--o{ INGREDIENTS : stocks
  RESTAURANTS ||--o{ SUPPLIERS : sources
  RESTAURANTS ||--o{ PURCHASE_ORDERS : creates
  ITEMS ||--o| ITEM_RECIPES : prepared_by
  ITEM_RECIPES ||--o{ RECIPE_INGREDIENTS : contains
  INGREDIENTS ||--o{ RECIPE_INGREDIENTS : used_in
  INGREDIENTS ||--o{ INVENTORY_MOVEMENTS : ledger
  SUPPLIERS ||--o{ PURCHASE_ORDERS : supplies
  PURCHASE_ORDERS ||--o{ PURCHASE_ORDER_LINES : contains
  PURCHASE_ORDERS ||--o{ PURCHASE_ORDER_RECEIPTS : receives
  INGREDIENTS ||--o{ PURCHASE_ORDER_LINES : ordered
  ORDERS ||--o{ ORDER_INVENTORY_CONSUMPTIONS : consumes
  INGREDIENTS ||--o{ ORDER_INVENTORY_CONSUMPTIONS : deducted
  RECIPE_INGREDIENTS ||--o{ ORDER_INVENTORY_CONSUMPTIONS : snapshots

  AUTH_USERS {
    uuid id PK
  }
  RESTAURANTS {
    uuid id PK
    uuid owner_id FK
    text name
    text slug UK
    text country_code
    text currency_code
    boolean is_published
  }
  RESTAURANT_MEMBERSHIPS {
    uuid id PK
    uuid restaurant_id FK
    uuid user_id FK
    text role
    text status
  }
  ITEMS {
    uuid id PK
    uuid restaurant_id FK
    text name
    numeric price
    boolean available
  }
  ORDERS {
    uuid id PK
    uuid restaurant_id FK
    text table_no
    jsonb lines
    numeric total
    text status
    text payment
    text pay_method
  }
  RESTAURANT_POS_SETTINGS {\n    uuid restaurant_id PK,FK\n    numeric tax_rate\n    numeric service_charge_rate\n  }\n  ORDER_PAYMENTS {\n    uuid id PK\n    uuid restaurant_id FK\n    uuid order_id FK\n    text method\n    numeric amount\n    text idempotency_key UK\n    uuid recorded_by FK\n  }\n  ORDER_STATUS_EVENTS {
    uuid id PK
    uuid order_id FK
    uuid restaurant_id FK
    text new_status
    uuid changed_by FK
  }
  SUBSCRIPTION_PLANS {
    uuid id PK
    text code UK
    text currency
    bigint monthly_price_minor
    bigint yearly_price_minor
    jsonb entitlements
  }
  RESTAURANT_SUBSCRIPTIONS {
    uuid id PK
    uuid restaurant_id FK
    uuid plan_id FK
    text status
    text provider
    timestamptz current_period_end
  }
  PAYMENT_PROVIDER_CATALOG {
    text provider_code PK
    text country_code
    text display_name
    text_array currency_codes
    boolean is_enabled
  }
  RESTAURANT_PAYMENT_METHODS {
    uuid id PK
    uuid restaurant_id FK
    text provider_code FK
    boolean enabled
    text onboarding_status
  }
  RESTAURANT_BILLING_PREFERENCES {
    uuid restaurant_id PK,FK
    text preferred_provider_code FK
  }
  PAYMENT_TRANSACTIONS {
    uuid id PK
    uuid restaurant_id FK
    uuid order_id FK
    text flow
    text provider_code
    bigint amount_minor
    text currency_code
    text status
    text idempotency_key UK
  }
  BILLING_EVENTS {
    uuid id PK
    text provider
    text provider_event_id UK
    uuid restaurant_id FK
    text processing_status
  }
  INGREDIENTS {
    uuid id PK
    uuid restaurant_id FK
    text name
    text unit
    numeric stock_quantity
    numeric reorder_level
    numeric average_unit_cost
  }
  ITEM_RECIPES {
    uuid id PK
    uuid restaurant_id FK
    uuid item_id FK
    numeric yield_quantity
  }
  RECIPE_INGREDIENTS {
    uuid id PK
    uuid recipe_id FK
    uuid ingredient_id FK
    numeric quantity
  }
  INVENTORY_MOVEMENTS {
    uuid id PK
    uuid restaurant_id FK
    uuid ingredient_id FK
    text movement_type
    numeric quantity_delta
    numeric unit_cost
    uuid created_by FK
  }
  SUPPLIERS {
    uuid id PK
    uuid restaurant_id FK
    text name
    text phone
    text email
  }
  PURCHASE_ORDERS {
    uuid id PK
    uuid restaurant_id FK
    uuid supplier_id FK
    text order_number
    text status
    numeric subtotal
  }
  PURCHASE_ORDER_LINES {
    uuid id PK
    uuid purchase_order_id FK
    uuid ingredient_id FK
    numeric quantity_ordered
    numeric quantity_received
    numeric unit_cost
  }
  PURCHASE_ORDER_RECEIPTS {\n    uuid id PK\n    uuid restaurant_id FK\n    uuid purchase_order_id FK\n    text idempotency_key UK\n    jsonb request_payload\n    jsonb response_payload\n  }\n  ORDER_INVENTORY_CONSUMPTIONS {
    uuid id PK
    uuid restaurant_id FK
    uuid order_id FK
    uuid recipe_ingredient_id FK
    uuid ingredient_id FK
    numeric quantity
  }
  AUDIT_LOGS {
    uuid id PK
    uuid restaurant_id FK
    uuid actor_id FK
    text action
    text resource_type
  }
```

## Core design rules

- A user can belong to many restaurants through memberships; each membership has one role.
- Every restaurant-owned resource carries a restaurant identifier and is tenant-scoped by RLS.
- Menu items belong to one restaurant; orders belong to one restaurant and contain order-line snapshots. Recipes connect menu items to measured ingredients.
- Restaurant customer payments and X-Order subscription payments are separate flows, even though both use the provider-neutral transaction ledger. Cashier POS manual payment entries are held in `order_payments`; gateway transactions remain in `payment_transactions`.
- A provider is globally catalogued by country and currency, then enabled for a restaurant only after merchant onboarding.
- Provider credentials are held in server-side secrets, not in these client-readable tables.
- Purchase-order creation, sending and receiving use manager-checked database RPCs. Receipt batches are idempotent per restaurant and update ingredient stock, weighted average cost, inventory movements and audit logs in one transaction.
- Recipe consumption is triggered when an order moves from accepted to preparing; stock is locked and validated before deduction, and a unique order/recipe-ingredient constraint prevents repeat deductions. A shortage aborts the whole status transition.
- Subscription plan prices are country/currency-specific in the intended design; the current seed schema has one currency per plan and needs a pricing table for true multi-country price books.
- Cashier POS totals are calculated server-side from current menu prices and restaurant tax/service rates. Split payments are stored as separate idempotent `order_payments` entries; gateway confirmation is not simulated by manual cashier entries.\n- Future normalized entities should include menu_categories, order_items, item_modifier_groups, item_modifiers, restaurant_branches, dining_tables, staff invitations, invoices, refunds, provider_accounts, webhook deliveries, customer profiles and delivery addresses. The current `orders.lines` JSONB structure is retained for compatibility until a versioned migration moves order lines into a relational table.

## Current-state caveat

The diagram includes the current public tables and their logical references. Supabase Auth's `auth.users` is external to the public schema. Some foreign-key relationships shown conceptually (such as membership user IDs to auth users) may be enforced by application/RLS rather than declared as public-schema foreign keys. Confirm constraints from the live database before treating this as a physical DDL diagram.
