# X-Order Delivery Roadmap

## Phase 0 — Discovery and baseline
- [x] Confirm GitHub repository and Supabase project access.
- [x] Inspect current public table definitions and RLS policies.
- [x] Identify current security advisor findings.
- [ ] Document all existing triggers, grants and storage policies.
- [ ] Establish development/staging/production environment strategy.

## Phase 1 — Foundation
- [x] Establish product scope and SDLC gates.
- [x] Document architecture and security baseline.
- [ ] Add application workspace, linting, formatting and type checking.
- [ ] Add CI checks and contribution workflow.
- [ ] Add migration and test conventions.

## Phase 2 — Identity and tenancy
- [ ] Owner onboarding and restaurant creation.
- [ ] Membership and role model.
- [ ] Tenant-isolation RLS policies and negative tests.
- [ ] Staff invitation and membership lifecycle.

## Phase 3 — Menu and customer ordering
- [ ] Categories, items, modifiers and media.
- [ ] Published menu and QR/table support.
- [ ] Server-validated order creation and idempotency.
- [ ] Customer order status experience.

## Phase 4 — Restaurant and kitchen operations
- [ ] Owner dashboard and order management.
- [ ] Kitchen display and controlled state transitions.
- [ ] Tables, takeaway, pickup scheduling and delivery configuration.
- [ ] Reports and audit history.

## Phase 5 — Commercial subscriptions
- [ ] Plan catalogue and entitlements.
- [ ] Trial, active, past-due, cancelled and expired lifecycle.
- [ ] Billing provider integration appropriate to target markets.
- [ ] Verified webhooks, invoices and billing history.
- [ ] Enforce plan limits server-side.

## Phase 6 — Platform operations
- [ ] Platform admin with separately audited access.
- [ ] Support tools, tenant status and operational dashboards.
- [ ] Notifications and integrations.

## Phase 7 — Release readiness
- [ ] Automated unit, integration, RLS and end-to-end tests.
- [ ] Load and concurrency tests.
- [ ] Accessibility and responsive review.
- [ ] Backup restore and incident drills.
- [ ] Staging acceptance and production release approval.

A checkbox is completed only after implementation and evidence-based verification.
