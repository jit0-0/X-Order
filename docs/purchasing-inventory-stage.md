# Purchasing and inventory automation stage

## Existing database workflow verified

The live Supabase project already includes the purchasing schema and manager-only RPC workflow:

- `create_purchase_order`: validates the restaurant role, supplier tenancy, ingredient tenancy, positive quantities and costs; creates a draft PO and line snapshots.
- `mark_purchase_order_sent`: locks the PO and permits only draft-to-sent.
- `receive_purchase_order`: locks the PO and its lines, checks tenant ownership and remaining quantities, updates stock and weighted average cost, writes inventory ledger and audit rows, and stores an idempotent receipt response.
- `transition_restaurant_order`: performs recipe-based ingredient consumption in the same transaction as the accepted-to-preparing transition; insufficient stock rejects the transition, and the order/recipe-ingredient unique constraint prevents duplicate deductions.
- All exposed inventory/purchasing tables have RLS enabled. The RPCs use explicit authenticated membership/role checks and a fixed search_path.

## Sandbox verification

A rollback-only database test was run using the active owner membership. It created a temporary supplier, ingredient and PO; sent the PO; received a partial quantity; replayed the same receipt idempotency key; and attempted an over-receipt. The test transaction was rolled back and the temporary ingredient was confirmed absent afterwards.

Expected behavior verified by the test assertions:
- Partial receipt updates inventory and PO line received quantity.
- Replaying the same idempotency key returns the saved response without adding stock again.
- A receipt exceeding the remaining ordered quantity is rejected without changing stock.

## Important remaining work

This stage is **not fully complete as a user-facing workflow** until the Purchasing screen is connected to these RPCs and exercised in a browser. The existing Inventory screen has supplier and stock-ledger capabilities, but a full PO editor, send action, partial-receive form and receipt history still need UI wiring. Browser E2E, recipe-consumption scenario tests with real order fixtures, and the wider security remediation pass also remain open.

## Security notes

The new duplicate `consume_order_inventory` RPC was removed. Recipe consumption remains in the existing order transition transaction to avoid a second public API path. Supabase security advisor still reports existing SECURITY DEFINER function exposure warnings on other project RPCs and leaked-password protection disabled; these are not silently marked resolved by this stage.
