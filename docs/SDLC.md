# X-Order Software Development Life Cycle

## 1. Product discovery and requirements

### Business objective
Provide restaurants with a reliable digital ordering and operations system that can be sold as a recurring subscription.

### Personas
- Customer: discovers a restaurant menu, places an order and follows its status.
- Restaurant owner: configures a restaurant, menu, tables, team and subscription.
- Staff: receives and updates orders within assigned permissions.
- Kitchen operator: manages preparation queues and item readiness.
- Platform operator: manages tenants, plans, billing support and platform health.

### Functional requirements
1. A customer can browse a published restaurant menu without accessing private restaurant data.
2. A customer can create an order with validated item identifiers and quantities.
3. The server calculates prices and totals from current database records; client totals are never trusted.
4. Restaurant users can manage only restaurants for which they have explicit membership and permission.
5. Orders follow a defined state machine and every state change is attributable.
6. Restaurant owners can view subscription status, plan limits and billing history.
7. Subscription entitlements are enforced server-side, not only hidden in the UI.
8. Platform administrators have separately controlled, audited privileges.
9. Core screens support mobile, tablet and desktop layouts.
10. Failures are recoverable and users receive actionable messages without sensitive internals.

### Non-functional requirements
- Tenant isolation by default.
- Least-privilege access and RLS on exposed tables.
- Idempotent payment/webhook processing.
- Reliable order creation under concurrent requests.
- Accessibility and responsive UX.
- Observable errors, audit events and operational health.
- Database migrations are versioned, reviewed and repeatable.
- Backups and recovery procedures documented before commercial launch.

## 2. Analysis and design
Maintain architecture decisions, data dictionary, role-permission matrix, order state diagram, subscription lifecycle and API contracts in docs. Changes that affect tenant boundaries, money or order state require design review.

## 3. Implementation
Use small feature branches and focused commits. Validate input at trust boundaries. Keep secrets out of the browser and repository. Prefer additive database migrations and backward-compatible changes.

## 4. Verification
A feature is not complete until it has:
- Unit tests for business rules.
- Integration tests for database/API behavior.
- RLS tests for owner, staff, unrelated tenant and anonymous access.
- End-to-end tests for the user workflow.
- Accessibility and responsive checks for UI changes.
- Negative tests for invalid transitions, forged totals and duplicate requests.

## 5. Release
Use separate development, staging and production projects. Apply migrations to staging first, run the full test suite and security advisors, then require an explicit release approval for production. Keep rollback or forward-fix instructions for each release.

## 6. Operations and maintenance
Monitor API errors, order processing, payment webhooks, subscription status, database performance and failed jobs. Maintain incident response, backup restore drills, dependency updates and a documented support process.

## Definition of done
No feature is marked complete merely because a screen exists. Database constraints, authorization, server-side logic, failure handling, tests, documentation and deployment configuration must all be present and verified.
