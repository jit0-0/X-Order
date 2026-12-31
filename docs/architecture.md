# X-Order Architecture

## Architectural principles
- Multi-tenant by design: every restaurant-owned record is scoped to a restaurant.
- Authorization is enforced in PostgreSQL RLS and trusted server-side operations.
- Money, order totals, subscription status and entitlements are authoritative on the server.
- Domain boundaries are explicit; UI components do not own business rules.
- Integrations are replaceable and webhook processing is idempotent.

## Logical components

### Customer experience
Public restaurant page, menu, item options, cart, order submission, order tracking and optional customer account.

### Restaurant workspace
Restaurant profile, menu/category/item management, tables, staff invitations, order queue, reports and subscription settings.

### Kitchen workspace
Live incoming order queue, preparation states, item-level progress and completion.

### Platform control plane
Tenant lifecycle, plan catalogue, entitlements, subscription support, billing events, audit review and operational status.

## Backend domains
- Identity and membership
- Restaurant tenancy
- Catalog and menu publishing
- Ordering and order state machine
- Kitchen operations
- Subscription and entitlement management
- Billing/payment provider adapters
- Notifications
- Audit and observability

## Data ownership
Supabase PostgreSQL is the source of truth. Supabase Auth identifies users. Restaurant membership records define tenant access. Storage policies scope media to the owning restaurant. Realtime is used only after database access is authorized.

## Subscription architecture
Plans define capabilities and numeric limits. A subscription belongs to a restaurant and has a provider-neutral status. Entitlements are derived server-side from plan plus subscription state. Payment provider events are stored with unique provider event IDs and processed idempotently. Do not treat a successful browser redirect as proof of payment.

## Existing database compatibility
The current project contains public tables named restaurants, items, orders and staff. Their schema and policies must be migrated carefully. Avoid destructive renames or column drops until compatibility and data impact are reviewed.
