# X-Order

X-Order is an original, subscription-based restaurant operations platform designed for independent restaurants and growing restaurant groups.

## Product scope

- Customer-facing QR menu and ordering
- Dine-in, takeaway, scheduled pickup and delivery workflows
- Restaurant owner dashboard for menus, tables, staff and orders
- Kitchen display and preparation workflow
- Multi-tenant access control and auditability
- Subscription plans, entitlements and billing lifecycle
- Platform administration, support and operational monitoring

## Architecture

The initial architecture uses a TypeScript web application and Supabase (PostgreSQL, Auth, Storage, Realtime and Edge Functions). The system is designed around restaurant tenancy, server-validated order totals, explicit authorization and auditable subscription entitlements.

See:
- [SDLC and delivery gates](docs/SDLC.md)
- [Architecture](docs/architecture.md)
- [Security model](docs/security.md)
- [Product roadmap](docs/roadmap.md)
- [Restaurant platform benchmark and lessons](docs/product-benchmark.md)
- [Logical ER diagram](docs/erd.md)

## Current implementation status

Implemented on `foundation/phase-1`: restaurant onboarding and country/currency setup, menu and table management, customer QR ordering, kitchen and service workflows, team invitations and role controls, multi-country payment-provider configuration foundation, ingredient inventory, recipe costing, supplier directory, stock movement ledger, atomic purchase-order creation/sending/receiving with idempotent receipt batches, recipe-based stock consumption on kitchen start, and cashier POS. Cashier billing totals are calculated server-side; manual/split payments are recorded in an idempotent ledger. Manual cashier payment entries do not claim to verify external card or wallet payments.

The latest verified CI run passed TypeScript typecheck, lint and production build after the inventory typing fix. Database stock-ledger behavior was exercised in a rollback-only sandbox transaction. Full browser E2E, payment-provider live callbacks, offline sync, platform admin, production deployment and a complete security remediation pass are not yet complete. POS bill calculations and split-payment behavior have been exercised in a rollback-only database transaction; this is not a browser E2E test. Do not treat this branch as production-ready.

## Local development

The application workspace will be added in the implementation phase. Never commit real secrets. Use environment variables and keep privileged Supabase keys server-side only.
