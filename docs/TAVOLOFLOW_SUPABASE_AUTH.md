# TavoloFlow + X-Order Supabase Auth integration

Status: approved design; implementation not yet applied.

## Decision

Use the existing X-Order Supabase Auth project (tqktgxrtankmdgxyktid) as the identity provider for TavoloFlow owners, staff, and platform administrators. Keep TavoloFlow's QR guest visit/join-code flow anonymous and unchanged.

Do not create a second Auth system, copy passwords, or run TavoloFlow's supplied supabase.sql unchanged.

## Existing X-Order database facts

The existing public schema already contains the X-Order tenant and membership model:
- public.restaurants includes owner_id (FK to auth.users), name, slug, currency_code, timezone, country_code, and publication state.
- public.restaurant_memberships includes restaurant_id, user_id (FK to auth.users), role, status, invited_by, and email.
- public.restaurant_staff_invites supports restaurant-scoped invitations.
- public.audit_logs records actors and restaurant-scoped actions.

The project also has existing RLS-enabled public tables. Preserve them. Do not drop, rename, truncate, or repurpose them.

## Schema isolation

TavoloFlow's EF Core tables must live in a separate, non-Data-API-exposed PostgreSQL schema named tavoloflow. Configure the TavoloFlow database connection with Search Path=tavoloflow (or an explicit EF default schema) and ensure its migration history table is also isolated. Create the schema before running EF migrations.

Do not expose tavoloflow through PostgREST. The .NET API is the only application-facing access path. Do not grant anon or authenticated direct table access. Keep the database credential server-side.

The upstream supabase.sql is unsafe to run unchanged against this project: it alters public.restaurants and enables RLS across every table in public. X-Order already has its own public.restaurants with a different shape. Replace that script with an X-Order-specific migration after backend integration is complete.

## Identity and authorization

### Owners and staff

1. The browser signs in with Supabase Auth email/password using the publishable key.
2. The browser sends the Supabase access token as Authorization: Bearer <JWT> to the TavoloFlow API.
3. The .NET API validates signature, issuer, audience, and expiry using the project's JWKS endpoint (or securely calls Auth's user endpoint if the project still uses legacy HS256 signing).
4. The API obtains the immutable user ID from the verified sub claim.
5. The API resolves active restaurant membership from the database on each request. Role and tenant access are never accepted from user-editable user_metadata or a client-supplied restaurant ID.
6. Map the active X-Order membership to the TavoloFlow restaurant record. Store an explicit cross-system restaurant mapping; do not assume IDs or slugs match.
7. Disabled/revoked memberships must deny access immediately, even if the JWT has not expired.

Use X-Order's existing public.restaurant_memberships as the authoritative membership/role source where possible. If TavoloFlow requires a finer-grained operational role, define an explicit, server-controlled mapping and document it; never silently elevate a role.

### Platform administrators

Use Supabase Auth identities too. Platform-admin privileges must come from a server-controlled platform-admin table or trusted app_metadata maintained only by a trusted server. Prefer a database lookup for immediate revocation. Never trust user_metadata for authorization.

### QR guests

Do not force diners to create Supabase accounts. Preserve TavoloFlow's QR join-code / dining-session guest flow, including its own rate limits and session protections. Guest routes remain explicitly anonymous; store and platform routes remain authenticated.

## Nepal defaults

- Currency: NPR
- Time zone: Asia/Kathmandu
- Country: NP

Do not invent a tax rate or claim fiscal/POS compliance. Restaurant tax settings must remain configurable and disabled/zero until an operator sets the correct values.

## Frontend changes required

- Replace TavoloFlow username/password login form with email/password Supabase Auth sign-in.
- Keep access and refresh token lifecycle in the Supabase client; never store credentials or service secrets in localStorage manually.
- Attach the current access token to API requests.
- On sign-out, sign out from Supabase and clear application state.
- Change account/profile endpoints to return the server-resolved membership and role, not client-provided claims.
- Remove old username/password login and password-change endpoints only after all consumers and tests have migrated.

## Backend changes required

- Add JWT bearer authentication configured for the Supabase issuer and signing keys.
- Validate JWT signature, issuer, audience, expiry, and signing algorithm. Do not accept unsigned tokens or arbitrary issuers.
- Resolve sub to active X-Order membership and then to the mapped TavoloFlow tenant.
- Add explicit authorization policies for owner, staff, kitchen, and platform-admin operations.
- Retain CSRF protections appropriate to the chosen bearer-token transport; review cookie-specific CSRF code rather than blindly removing it.
- Keep all privileged Auth Admin API calls on the backend. Never put the Supabase secret/service-role key in frontend variables.
- Use database transactions and tenant-scoped predicates for writes. Do not rely only on hidden UI controls.

## Safe rollout and verification

1. Build and test the modified TavoloFlow source against a local disposable PostgreSQL database first.
2. Test JWT validation with valid, expired, wrong-issuer, wrong-audience, and invalid-signature tokens.
3. Test restaurant A cannot read or mutate restaurant B data, including by changing route IDs.
4. Test disabled memberships and removed platform-admin access are denied.
5. Test anonymous QR join, ordering, order status, and guest session expiry still work.
6. Test staff login, owner login, kitchen workflow, bill close, logout, and refresh.
7. Only then apply additive migrations to Supabase. Back up first.
8. Keep the existing public schema and all 31 existing tables intact.

## License

TavoloFlow is AGPL-3.0. Keep its license and notices, identify X-Order modifications, and comply with source-availability obligations when offering the modified network service.

## Role mapping constraint discovered during review

X-Order's current membership roles are owner, manager, staff, and kitchen; statuses include invited, active, and suspended. TavoloFlow currently defines only Owner and Staff. Do not map manager or kitchen to a broad Staff role without changing the backend authorization model.

Before implementation, extend TavoloFlow's server-side role model and policies so:
- owner receives owner-only administration permissions;
- manager receives only explicitly approved management permissions, never implicit platform or owner powers;
- staff receives normal service permissions;
- kitchen receives kitchen queue and order-progress permissions only.

Every controller/action must be reviewed against these policies. Membership status must be active at request time. The X-Order membership role and status are authoritative; a client-provided role is ignored.
