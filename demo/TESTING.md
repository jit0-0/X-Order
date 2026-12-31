# X-Order Free Owner Demo

This folder contains a browser-only demonstration of the X-Order restaurant owner workflow.

## Open the demo

After the GitHub Pages deployment workflow succeeds, open:

https://jit0-0.github.io/X-Order/

Demo sign-in:
- Email: owner@demo.xorder.app
- Password: demo12345

## Try the main workflow

1. Sign in as the restaurant owner.
2. Open **Menu** and add or edit an item.
3. Open **QR Ordering** and place a customer order.
4. Return to **Orders** or **Kitchen** and move the order through its demo statuses.
5. Open **Cashier** and record a simulated cash payment.
6. Refresh the page to confirm that the demo order and menu state remain in this browser.

## Important limitations

- This is a free, static browser demo. It does not create a real account or authenticate with Supabase.
- Demo data is stored in the current browser's local storage. It does not sync between devices or browsers.
- QR ordering is simulated in the demo; it does not create a live public QR code or a database order.
- Cashier payments are simulated. No money is collected and no payment provider is contacted.
- Do not enter real customer, staff, or payment information.

The production React application and Supabase backend are separate from this demonstration. Connecting them safely requires an isolated test database and real end-to-end tests.
