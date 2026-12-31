# X-Order Security Baseline

## Trust boundaries
Treat browsers, customer-submitted order payloads, webhook payloads and user-editable profile metadata as untrusted. Never authorize using user-editable Auth metadata.

## Tenant authorization
- Every tenant-owned table must have RLS enabled.
- Every authenticated policy must include a tenant membership or ownership predicate.
- UPDATE policies require both USING and WITH CHECK.
- Public customer reads must be limited to explicitly published menu data.
- Public order creation must validate restaurant availability, item ownership, quantities, price and rate limits in trusted database/server logic.
- Staff roles must be explicit and least-privileged.

## Secrets
Never expose service-role or secret API keys to browser code. Store payment secrets and webhook signing secrets in server-side secret storage. Commit only example environment variable names.

## Functions
Prefer SECURITY INVOKER. For unavoidable SECURITY DEFINER functions, set a fixed search_path, restrict EXECUTE grants, validate caller identity and document the reason. Do not expose privileged maintenance functions as public RPC endpoints.

## Payments and subscriptions
Verify webhook signatures. Persist provider event IDs with a uniqueness constraint. Process retries idempotently. Never store raw card data. Subscription access must be derived from verified server-side billing state.

## Existing audit findings
The initial Supabase audit reported publicly callable SECURITY DEFINER functions (including trigger functions), disabled leaked-password protection, RLS policy performance warnings and a mutable search_path on jwt_email. These findings require function-by-function review before changing grants or function security because some functions may be used by triggers or policies.

## Release checklist
- RLS tests for anonymous, owner, staff and cross-tenant access.
- No service-role key in client bundles.
- Webhook signature and replay tests.
- Rate limits and input bounds.
- Dependency and secret scanning.
- Database backup and restore verification.
- Supabase security/performance advisor review.
