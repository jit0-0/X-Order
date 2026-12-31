# X-Order — Satisfecho POS foundation

This branch introduces an isolated upstream foundation for X-Order using
[Satisfecho POS](https://github.com/satisfecho/pos). The upstream repository
is cloned at setup time into `vendor/satisfecho-pos`; its source is not copied
into or mixed with the existing X-Order application.

## Why this foundation

The upstream project already provides a restaurant POS and QR-ordering stack:
customer QR menus, table ordering, order lifecycle, kitchen display, staff
roles, reservations, inventory, reports, and multi-tenant restaurant data.
Its documented stack is Angular, FastAPI, PostgreSQL, Redis, and Docker Compose.

## Start the upstream baseline locally

Requirements: Git, Docker Engine, and the Docker Compose plugin.

From the X-Order repository root:

```bash
bash scripts/bootstrap-satisfecho.sh
```

Then open:

- App: http://localhost:4202
- Register a local test restaurant: http://localhost:4202/register
- API docs: http://localhost:4202/api/docs
- Health: http://localhost:4202/api/health

The first user registered in a fresh local database becomes the restaurant
owner. This baseline uses its own local PostgreSQL/Redis containers. It does
not connect to the production X-Order Supabase project.

### Run the HTTP smoke checks

After the containers have started, open another terminal at the X-Order root:

```bash
bash scripts/verify-satisfecho.sh
```

You can pass a different local URL if you changed the port:

```bash
bash scripts/verify-satisfecho.sh http://localhost:4205
```

These checks verify that the app, registration page, API docs, API health, and
database health endpoints respond. They do **not** prove that authentication,
QR ordering, kitchen updates, tenant isolation, or payment workflows work.
Those still require the manual end-to-end test below.

### Manual end-to-end test checklist

Use only fictional test restaurant details and local test data.

1. Register a test restaurant and sign in as its owner.
2. Create a menu category and at least one product with a test price.
3. Create a table and open or download its QR code.
4. Open the public menu using the QR link in a private/incognito browser.
5. Add the product to the cart and submit a test order.
6. Confirm the order appears in the staff Orders view and Kitchen display.
7. Change the order status in the kitchen and confirm the customer/staff view updates.
8. Mark the test order paid using the non-live/manual test path, if available.
9. Create a second test restaurant and verify it cannot see the first restaurant's menu, tables, or orders.
10. Check the reports and confirm the test order appears once with the expected total.

Record any failed step and its exact error before changing configuration or code.
Do not connect live payment credentials or real customer data during this test.

## Stop the stack and reset local test data

To stop the stack while preserving local test data:

```bash
cd vendor/satisfecho-pos
docker compose -f docker-compose.yml -f docker-compose.dev.yml --env-file config.env down
```

To remove local test data as well (destructive to this local test database):

```bash
docker compose -f docker-compose.yml -f docker-compose.dev.yml --env-file config.env down -v
```

## Adaptation plan

1. Verify registration, tenant isolation, menu/product setup, table QR, customer
   order submission, kitchen status updates, and reporting on the unmodified
   baseline.
2. Create an X-Order brand/theme layer without removing upstream attribution.
3. Localize currency and formatting for NPR and Asia/Kathmandu.
4. Review Nepal tax/invoice requirements and configure them explicitly rather
   than assuming the upstream IVA defaults apply.
5. Add local payment providers only through their documented merchant APIs and
   test credentials; no live payment is enabled by this bootstrap.
6. Add deployment, backups, monitoring, access controls, and security tests
   before any public launch.

## Licence and attribution

Satisfecho POS is licensed under **GNU Affero General Public License v3.0
(AGPL-3.0)**. Review the upstream `LICENSE` and comply with its source
availability, notice, and attribution requirements when modifying or operating
it as a network service. This branch does not remove or replace the upstream
licence. Review legal obligations before commercial deployment.

Upstream source: https://github.com/satisfecho/pos
