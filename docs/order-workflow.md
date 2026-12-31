# X-Order customer ordering and kitchen workflow

## Customer routes
- Public restaurant menu: `/menu/:restaurantSlug`
- A dine-in QR link appends `?table=<restaurant_tables.qr_token>`.
- Customers can choose dine-in, takeaway, pickup or delivery. Dine-in requires a valid active table token.

## Order creation and security
- Browser submits item UUIDs and quantities only.
- `create_public_order` validates published restaurant, order type, table token, input bounds and idempotency key.
- `orders_before_insert` re-reads current item names and prices from the database and calculates the total. Client-supplied prices are ignored.
- Anonymous clients cannot insert directly into `orders`; the narrowly scoped RPC is the public creation path.
- A random UUID tracking token is returned. `get_public_order_status` reveals only a short reference, status, total, timestamp and order type for that token.
- Public menu reads are restricted to published restaurants and active/available menu items.
- Orders, tables, categories and status events have RLS enabled.

## Kitchen workflow
Allowed status transitions:
- `new -> accepted | rejected | cancelled`
- `accepted -> preparing | cancelled`
- `preparing -> ready | cancelled`
- `ready -> served | completed`
- `served -> completed`

Invalid transitions are rejected in the database. Every transition is recorded in `order_status_events`. The kitchen dashboard subscribes to Supabase Realtime changes on `orders`.

## Sandbox verification
A transaction-scoped SQL fixture was executed and rolled back. It verified:
1. Restaurant and item fixture creation.
2. Server-side pricing (2 × NPR 150 = NPR 300 despite a client-supplied price of NPR 0.01).
3. Idempotent retry returns the same order ID.
4. Public tracking token resolves the order status.
5. Four valid status transitions create four audit events.
6. Invalid transition is rejected.
7. Null order lines are rejected.

The test transaction ended with `ROLLBACK`; no sandbox fixture data was retained.

## CI
The latest verified workflow ran:
- `pnpm typecheck`
- `pnpm lint`
- `pnpm build`

All passed. See the [GitHub Actions run](https://github.com/jit0-0/X-Order/actions/runs/52908320884).

## Remaining release checks
- Run authenticated browser tests using a dedicated staging owner, staff and kitchen account.
- Verify email delivery, session recovery and real-time updates with browser clients.
- Add automated Playwright coverage and a disposable staging environment.
- Generate downloadable QR artwork/print layouts for each table.
- Add delivery address and fulfillment rules before enabling delivery orders in production.
- Do not activate any real gateway until merchant credentials, country support, sandbox callbacks and reconciliation are verified.
