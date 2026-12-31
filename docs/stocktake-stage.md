# Stocktake and reconciliation stage

## Delivered

- Added `stocktake_sessions` and `stocktake_lines` with tenant-scoped RLS read access.
- Added `complete_stocktake(restaurant_id, counts, note)`, a single atomic SECURITY DEFINER workflow.
- The RPC requires an active owner or manager membership, validates non-negative counts and duplicate ingredient IDs, locks each active ingredient row, snapshots the system quantity, updates stock to the physical count, writes signed adjustment ledger entries for variances, and creates an audit event.
- Added a responsive Stocktake screen with ingredient search, physical-count entry, live variance preview, completion action and recent stocktake history.
- Connected the screen to the restaurant dashboard for owner/manager roles.

## Sandbox test

A rollback-only transaction created a temporary ingredient with system stock 12 kg, counted 9 kg, and asserted the reconciled stock became 9 kg with a -3 kg adjustment ledger entry. It also asserted negative physical counts are rejected. The transaction was rolled back.

This validates the database function and ledger behavior; it is not a browser E2E test.

## Remaining release gates

- GitHub Actions CI for this commit was triggered and must finish successfully.
- Browser E2E for owner/manager access, count submission, history rendering and unauthorized access remains required.
- Security advisor warnings elsewhere in the project remain open.
