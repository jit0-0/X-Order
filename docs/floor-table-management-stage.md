# Restaurant floor and table management stage

## Implemented

- Extended `restaurant_tables` with service zone, normalized 0–100 floor coordinates and table shape.
- Added unique table codes per restaurant and an active-order lookup index.
- Added owner/manager-only `save_restaurant_table` RPC for atomic table creation and editing with capacity, position and shape validation.
- Added staff/manager/owner `transfer_dine_in_order` RPC. It locks the order and target table, validates restaurant membership and active dine-in status, prevents transfer to a table with another active order, and writes an audit event.
- Added `FloorManagement.tsx`: zone filters, floor canvas, table status from active orders, table editor, active dine-in order list and table-transfer workflow.
- Mounted the feature in the dashboard for owner and manager roles.
- Added realtime refresh listeners for table and order changes.

## Database sandbox test

Rollback-only transaction verified:
- Create a round table in a zone with capacity and floor coordinates.
- Update its name, capacity, zone and shape.
- Reject a table capacity outside the allowed range.
- Roll back all test data.

The SQL sandbox test passed. Browser E2E and the actual live order-transfer scenario have not yet been run.

## Scope not yet included

This stage does not yet include drag-and-drop table placement, reservations, waitlists, guest seating, table merge/split, or floor-service analytics. These are subsequent development items. The current floor canvas uses editable numeric positions and reflects active orders as occupied.

## CI correction

The first CI run found a TypeScript literal-inference issue in the table editor's shape field. The form state was explicitly typed to the full table-shape union and the code was updated. A fresh CI run is still required to confirm the corrected commit.
