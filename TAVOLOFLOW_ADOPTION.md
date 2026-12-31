# X-Order adoption: TavoloFlow

X-Order adopts the upstream TavoloFlow application as its QR-ordering and restaurant-operations foundation. This is an upstream codebase, not a UI recreation.

## Pinned source

- Upstream: https://github.com/lorenzoyang/TavoloFlow
- Pinned upstream commit: `a7884fbd18198e994b1c6889424bc134371c7324`
- Local path: `vendor/TavoloFlow`
- Licence: GNU Affero General Public License v3.0 (AGPL-3.0)

The upstream is kept as a Git submodule so its authorship, history, and licence remain visible. Do not remove its licence or notices. If X-Order distributes or operates a modified network version, review and comply with AGPL-3.0 source-availability and interface-notice requirements. X-Order must retain a distinct product name and must not imply that it is the original TavoloFlow product.

## Included product capabilities

The pinned upstream source includes:
- Guest QR menu, table visit joining, repeat ordering, order status.
- Restaurant floor/table management and printable QR table codes.
- Menu categories, dishes, options, photos, availability and allergen data.
- Staff and owner workspaces, kitchen queue, pass, bills and history.
- Online pickup/delivery ordering, scheduling, coupons and delivery fees.
- Platform administration, restaurant activation and subscription/payment records.
- PWA support for staff and platform screens.

See the upstream `README.md` and `docs/reference/` for the exact product contracts and known exclusions. It does not claim to be a fiscal cash-register replacement.

## Supabase / X-Order integration decisions

The uploaded upstream source currently uses:
- ASP.NET Core / .NET 10 API and Entity Framework Core migrations.
- PostgreSQL 18 as its relational database.
- Custom username/password authentication with separate store, guest and platform cookie identities.
- Its `supabase.sql` only changes Nepal currency/time-zone defaults and enables RLS on existing `public` tables. It does **not** create the full app schema and does **not** configure Supabase Auth.

The existing X-Order Supabase project already contains a separate `public` schema with restaurant, menu, order, inventory and billing tables. Do not overwrite, rename, drop, or repurpose those existing tables.

Target integration:
1. Keep the TavoloFlow application and its business workflows as the product foundation.
2. Use the existing X-Order Supabase project for managed PostgreSQL and Supabase Auth.
3. Put the adopted application's relational tables in a separate non-exposed schema (planned: `tavoloflow`) so its table names cannot collide with X-Order's existing `public` tables.
4. Replace store/platform username-password login with Supabase Auth identities and validate Supabase access tokens in the .NET API. Keep QR guests anonymous and preserve the app's guest visit/join-code flow.
5. Store restaurant membership and role mappings in the adopted app's schema; derive tenant and role from trusted server-side records, never from editable user metadata or request bodies.
6. Keep all database credentials and Supabase secret/service-role keys server-side. Browser code receives only the Supabase URL and publishable key.
7. Apply Nepal defaults: `NPR`, `Asia/Kathmandu`, and country `NP`. Do not assume tax rates or legal invoice compliance; configure those only after review.

## Safety and deployment notes

- The uploaded archive contained a local `.env` file. It is intentionally not added as a tracked file. Never commit `.env`, database passwords, tunnel tokens, Stripe secrets, VAPID private keys, or Supabase secret keys.
- The source's free deployment guide uses a self-hosted API/database connection and a Cloudflare tunnel. A local laptop is suitable for development only; it is not a reliable public production host.
- The upstream guide notes that Supabase Free can pause after inactivity and does not provide automatic backups. Plan backups and restore tests before real restaurant use.
- Do not connect live Stripe, eSewa, Khalti, or real customer data during development.

## Clone

Clone X-Order with its upstream source:

```bash
git clone --recurse-submodules -b adopt/tavoloflow https://github.com/jit0-0/X-Order.git
cd X-Order
git submodule status
```

If X-Order was already cloned without submodules:

```bash
git submodule update --init --recursive
```

## Verification status

This commit pins the upstream source; it does not claim that the submodule has been built, that Supabase Auth has been integrated, or that end-to-end QR ordering has passed. Those are separate implementation and test stages.
