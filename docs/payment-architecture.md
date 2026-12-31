# X-Order Multi-Country Payments

## Product rule
X-Order supports two distinct payment flows:
1. Restaurant subscription billing: a restaurant pays X-Order for its SaaS plan.
2. Restaurant customer checkout: a diner pays the restaurant for an order.

They must remain separate in UI, transaction records, provider credentials, reconciliation and reporting.

## Country-aware configuration
Each restaurant has a country code and ISO 4217 currency code. Provider availability is determined by country, currency, merchant eligibility, provider approval and enabled platform configuration. Restaurant owners can enable or disable only providers available to their country and approved merchant account.

Initial provider catalogue entries are candidates only:
- Nepal (NP/NPR): eSewa, Khalti, Fonepay
- India (IN/INR): Razorpay, Cashfree
- Pakistan (PK/PKR): JazzCash, Easypaisa

All candidates are seeded disabled. No provider is live until X-Order completes merchant onboarding, validates current API documentation, stores credentials securely, passes sandbox tests and approves production enablement. Additional countries are added through catalogue/configuration rather than country-specific application branches.

## Provider adapter contract
Each adapter should implement:
- createCheckout
- verifyPayment (server-to-server)
- verifyWebhookSignature
- normalizeProviderEvent
- requestRefund (when supported)
- getCapabilities

The application must not trust browser redirects, client-submitted paid flags, or unverified webhook payloads. Amount, currency, restaurant, order/subscription reference and provider transaction ID must be matched server-side before marking a transaction successful.

## Security and reliability
- Provider secrets live only in server-side secret storage (never browser bundles or database-readable client tables).
- Webhooks are signature-verified, replay-resistant and idempotent.
- Persist provider event IDs uniquely and record processing outcomes.
- Use idempotency keys for checkout creation and transaction writes.
- Never store card PAN, CVV or wallet passwords.
- Apply least-privilege RLS; provider credentials and webhook processing remain server-only.
- Reconcile provider settlement reports and internal transactions.
- Refunds and disputes must be auditable.
- A restaurant owner can configure their own customer-payment methods; this does not change the provider used for their X-Order subscription.

## Recurring subscriptions
Recurring billing capability is provider-specific. Until a provider has an approved mandate/recurring product and the integration is verified, renewal is customer-approved (invoice/payment link) rather than silently auto-debited. UI must accurately disclose the renewal behavior.

## Current implementation status
The database foundation includes a country/currency on restaurants, a disabled provider catalogue, restaurant payment-method settings, subscription billing preference storage, and provider-neutral payment transactions. This is schema groundwork only. No payment gateway is connected, no credentials are configured, no checkout endpoint or webhook is deployed, and no live payment has been tested.
