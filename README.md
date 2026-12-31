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

## Development status

**Foundation / requirements and architecture phase.** Existing Supabase tables are legacy assets and will be evolved through reviewed, additive migrations. No production-readiness claim is made until automated tests, security checks and end-to-end workflows pass.

## Local development

The application workspace will be added in the implementation phase. Never commit real secrets. Use environment variables and keep privileged Supabase keys server-side only.
