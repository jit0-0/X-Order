# X-Order core completion and launch readiness

## Product scope freeze

The core restaurant operating workflow is the product target for this release. Optional modules such as reservations, waitlists, loyalty, promotions, advanced analytics and AI automation are intentionally deferred.

## Core workflow covered

- Account sign-in, restaurant onboarding and role-scoped workspaces.
- Menu and availability management.
- Public QR menu and customer order submission.
- Order lifecycle across service, kitchen and pass.
- Cashier POS, bill calculation, split/partial manual payment recording.
- Restaurant floor/table setup and order transfer.
- Ingredient stock, recipes, consumption ledger, suppliers and purchase orders.
- Stocktake and reconciliation.
- Team access and restaurant settings.
- Country/currency and payment-provider configuration foundation.

## Final reliability/security fixes

- Added authenticated team SELECT access for unpublished restaurant workspaces, so owners and active team members can load their workspace before publishing its customer menu.
- Removed direct authenticated UPDATE/DELETE privileges on orders. Order state and payment changes must use the validated database workflows.
- Fixed a NULL-role authorization gap in table save, table transfer and stocktake SECURITY DEFINER functions.
- Corrected stocktake decimal validation so fractional quantities such as 9.5 kg are accepted.
- Added server-side active-table validation for dine-in POS orders.
- Removed duplicate owner-membership trigger, duplicate indexes and redundant policies.

## Verification performed

- GitHub Actions CI: `pnpm install`, `pnpm typecheck`, `pnpm lint` and `pnpm build` all passed on the core-fix commit.
- Rollback-only database E2E workflow passed: create table, create POS order, accept order, start preparation, consume recipe stock exactly once, record cash payment, verify paid balance; all test data rolled back.
- Rollback-only authorization tests passed: non-member table creation and stocktake were rejected.
- Rollback-only decimal stocktake test passed, including the fractional variance.
- POS invalid table assignment was rejected.
- Privilege check confirmed authenticated users cannot directly UPDATE or DELETE orders.
- Redundant index and duplicate-trigger checks returned clear.

## Still required before a public production launch

These are deployment and external-service tasks, not reasons to add more product modules:

1. Enable Supabase leaked-password protection in the Auth security settings.
2. Configure production Auth redirect URLs, email delivery/SMTP and sender identity; verify signup, email confirmation, password reset and invitations end-to-end.
3. Configure production hosting, environment variables and domain; ensure only the Supabase publishable key is present in the browser and no service-role secret is shipped.
4. Connect and test at least one real payment gateway per launch country, or explicitly launch with manual cash/card/bank payment recording only. Provider selection in the current UI is not proof of a live gateway integration.
5. Run browser-based acceptance tests with real test accounts and a staging restaurant on the deployed environment.
6. Verify backups/restore and operational monitoring before accepting real customer orders.

## Explicit limitations

- No live gateway charge/refund integration is claimed by the current manual payment workflow.
- Browser E2E tests on a deployed staging environment have not been run here.
- Receipt printer integration and offline-first POS sync are not included in this core release.
- Supabase security findings for public QR-order and tracking RPCs are intentional public entry points; they require continued abuse/rate-limit monitoring. The remaining authenticated SECURITY DEFINER warnings should be reviewed against their function-level authorization checks.
- The project is not described as production-ready until the launch checklist above is completed.
