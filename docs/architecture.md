# X-Order Architecture

## Architectural principles
- Multi-tenant by design: every restaurant-owned record is scoped to a restaurant.
- Authorization is enforced in PostgreSQL RLS and trusted server-side operations.
- Money, order totals, subscription status and entitlements are authoritative on the server.
- Domain boundaries are explicit; UI components do not own business rules.
- Integrations are replaceable and webhook processing is idempotent.
- Country and currency are explicit domain attributes; do not infer currency from display text.

## Logical components

### Customer experience
Public restaurant page, menu, item options, cart, order submission, order tracking and optional customer account. Customer checkout displays only payment methods enabled by that restaurant and supported for its country/currency.

### Restaurant workspace
Restaurant profile, menu/category/item management, tables, staff invitations, order queue, reports, subscription settings and customer-payment method configuration.

### Kitchen workspace
Live incoming order queue, preparation states, item-level progress and completion.

### Platform control plane
Tenant lifecycle, plan catalogue, entitlements, subscription support, billing events, audit review and operational status. Platform operators manage provider availability and merchant onboarding status.

## Backend domains
- Identity and membership
- Restaurant tenancy and localization
- Catalog and menu publishing
- Ordering and order state machine
- Kitchen operations
- Subscription and entitlement management
- Restaurant customer-payment processing
- X-Order subscription billing
- Provider adapters and verified webhooks
- Notifications
- Audit and observability

## Data ownership
Supabase PostgreSQL is the source of truth. Supabase Auth identifies users. Restaurant membership records define tenant access. Storage policies scope media to the owning restaurant. Realtime is used only after database access is authorized.

## Payment separation
There are two independent flows: (1) restaurant subscription payments to X-Order, and (2) diner payments to restaurants. They have separate transaction references, provider configurations, reconciliation and reporting. Restaurant owners configure their customer-facing payment methods; subscription billing is configured separately. Provider credentials and payment verification are server-side only.

See [Multi-country payments](payment-architecture.md) for provider candidates, security controls and implementation status.

## Subscription architecture
Plans define capabilities and numeric limits. A subscription belongs to a restaurant and has a provider-neutral status. Entitlements are derived server-side from plan plus subscription state. Payment provider events are stored with unique provider event IDs and processed idempotently. Do not treat a successful browser redirect as proof of payment.

## Existing database compatibility
The current project contains public tables named restaurants, items, orders and staff. Their schema and policies must be migrated carefully. Avoid destructive renames or column drops until compatibility and data impact are reviewed.
