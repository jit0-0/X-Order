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

To stop the stack:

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
