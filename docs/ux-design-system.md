# X-Order UI/UX design system

## Design intent

X-Order is an operations product used in a time-constrained environment. The interface should make the next correct action obvious, keep money and order states unambiguous, and remain usable on a phone, tablet, kitchen display and desktop.

The design is original. Reference products are used to study interaction patterns, not to reuse their brand assets, copy, or layouts.

## Reference benchmarks

- Restaurant operations dashboards: Reztro and Delivo, for breadth of workflows and dashboard density.
- Restaurant order management: ServeMe, for order-first navigation and task-oriented cards.
- Venu, for reducing cognitive load and surfacing actionable information.

Links:
- https://themeforest.net/item/reztro-restaurant-dashboard-figma-template/56895816
- https://themeforest.net/item/delivo-food-delivery-dashboard-figma-template/62207306
- https://www.dotera.co/case-studies/serveme-restaurant-dashboard-ui
- https://jet.studio/case-studies/venu

## Tokens

| Token | Value | Use |
|---|---|---|
| Pine | #173E32 | Primary navigation, primary action |
| Lime | #D5F06A | Highlight and selected emphasis |
| Warm paper | #F4F6F3 | App canvas |
| Ink | #17251F | Main text |
| Surface | #FFFFFF | Cards and forms |
| Muted | #64736A | Secondary text |
| Danger | #B42318 | Destructive / failed state |
| Warning | #9A6700 | Pending / attention state |
| Success | #237A4B | Verified / complete state |

Typography: Inter/Geist family; tabular numerals for money, counts and elapsed time. Use sentence case and concise labels.

Spacing: 4px base, 8px rhythm. Desktop content grid: 12 columns. Use consistent 16/24px card padding, restrained shadows and 12–20px corner radii. Maintain a clear heading scale and avoid overly dense cards.

## Product surfaces

1. Marketing and onboarding: explain the product, country availability, plan limits and setup requirements.
2. Owner dashboard: sales summary, open orders, prep-time alerts, top items and branch comparison.
3. Order management: new, accepted, preparing, ready, completed and cancelled states; elapsed time; table/pickup context; notes and modifiers.
4. Menu builder: categories, items, variants/modifiers, price, availability, image crop and publish preview.
5. QR customer experience: restaurant identity, menu browsing, item details, cart, order type, checkout and order tracking.
6. Kitchen display: high-contrast queue, large type, timers, order notes and clear state transitions.
7. Payment settings: country-specific provider catalogue, merchant onboarding, test/live mode separation and webhook health.
8. Subscription billing: plan comparison, entitlements, invoices, renewal state and customer-approved payment flow where required.
9. Staff and access: least-privilege roles, branch assignment and invitation state.
10. Platform admin: tenant health, support, plan configuration, provider status, audit events and operational alerts.

## Interaction rules

- Every screen has one clear primary action.
- Do not use color alone to communicate order or payment state; pair color with text and iconography.
- Never show illustrative or seeded metrics as live business data. Use explicit demo labels.
- Every async action has loading, success and recoverable error feedback.
- Forms preserve entered values on recoverable errors and validate close to the field.
- Destructive actions require confirmation and explain their impact.
- Payment and order state are server-authoritative; browser redirects are not proof of payment.
- Do not let a merchant activate a provider until onboarding is verified by trusted server-side logic.
- Respect reduced-motion settings; keep transitions subtle and purposeful.
- Mobile order cards must support one-handed operation and avoid horizontal scrolling.

## Accessibility and measurable UX targets

These are acceptance targets to test, not claims that the current UI already passes:
- WCAG 2.2 AA contrast and keyboard accessibility.
- 44×44 CSS px minimum touch targets where practical.
- Visible focus indicator for all interactive controls.
- 100% of important states conveyed by text, not color alone.
- Core order actions reachable within two interactions from the order queue.
- At 360px viewport width, no horizontal page overflow on core screens.
- Form errors announced to assistive technology and associated with inputs.
- Automated accessibility checks plus manual keyboard and screen-reader review.

## Usability validation plan

Run moderated task tests with restaurant owners, front-of-house staff and kitchen staff. Measure:
- Task completion rate and time for accepting, updating and completing an order.
- Error rate for item price, modifier and availability changes.
- Time to identify overdue orders and failed/pending payments.
- Navigation success without coaching.
- SUS (System Usability Scale) score after realistic workflows.
- Mobile tap accuracy and horizontal overflow.

Do not claim an interface is mathematically optimal. Use these measurable tests, iterate on observed failures, and document sample size, task scripts and results.

## Release checklist

- [ ] Design tokens and reusable components are applied consistently.
- [ ] Owner, staff, kitchen, customer and platform-admin flows are implemented.
- [ ] All screens have loading, empty, error and success states.
- [ ] Demo data is clearly labelled and never mistaken for production data.
- [ ] Keyboard, screen-reader, contrast and reduced-motion checks pass.
- [ ] 360px, tablet and desktop responsive checks pass.
- [ ] Usability tasks are tested and results recorded.
- [ ] UI actions are connected to authorized backend operations, not local-only mock state.
