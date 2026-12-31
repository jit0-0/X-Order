# X-Order Supabase Auth integration — implementation stage

## Applied groundwork

- The existing X-Order tables remain in `public`.
- TavoloFlow's backend supports a configurable PostgreSQL schema using `Database__Schema`; for the connected Supabase project set it to `tavoloflow`.
- Npgsql uses the private schema first in its search path and stores EF migration history in that schema.
- `supabase/migrations/202612310002_xorder_identity_bridge.sql` creates private mappings between X-Order restaurants/users and TavoloFlow's own restaurant/user records.
- The two mapping tables have RLS enabled and no privileges for `anon` or `authenticated`. Only the trusted server role has table access.
- No passwords or Supabase secrets are stored in these mapping tables.

## Not yet enabled

The existing `/api/auth/login` still uses TavoloFlow's username/password cookie. Supabase JWT validation and the new frontend login are not active in this stage. Do not remove the old login until the replacement passes the tests below.

## Required integration

1. Validate JWT signature, issuer, audience and expiry against the project's supported Supabase signing keys.
2. Resolve `sub` to an active membership in `public.restaurant_memberships` on every authenticated request.
3. Resolve both private mapping tables to the TavoloFlow `RestaurantUser` and `Restaurant` records. Reject missing, suspended or ambiguous mappings.
4. Preserve role boundaries. X-Order roles are owner, manager, staff and kitchen; TavoloFlow currently only distinguishes OWNER and STAFF. Do not map kitchen or manager to broad STAFF permissions until controller-level policies have been reviewed and narrowed.
5. Keep platform administration separate and trusted; never accept admin roles from user-editable metadata.
6. Keep public QR guests anonymous and outside the Supabase Auth flow.
7. Add integration tests for cross-restaurant access, suspended membership, removed membership, role escalation, expired/invalid JWT and anonymous QR ordering.

## Deployment

Apply the SQL migration to the target Supabase project after backing it up. TavoloFlow's existing EF migrations still need a disposable staging run and SQL review before the application's tables are created in `tavoloflow`. The `tavoloflow` schema is not exposed to the Supabase Data API.
