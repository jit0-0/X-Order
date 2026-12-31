-- Remove an experimental duplicate consumer. Inventory deduction is already
-- performed atomically by transition_restaurant_order when an order enters
-- preparing; keeping a second callable path could cause confusing workflows.
drop function if exists public.consume_order_inventory(uuid);
