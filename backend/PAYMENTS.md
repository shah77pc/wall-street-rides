# Payment accounting (local test mode)

The backend's `payments.py` is a persistent SQLite payment-intent service. It does not handle raw cards, access a payment network, charge real money, or settle payouts.

## Contract

All endpoints use the backend's `/api/v1` prefix and Bearer authentication. All mutations require a stable unique `Idempotency-Key` header, reused for the same request if it times out. Amounts use integer minor currency units.

| Method | Endpoint | Body / behavior |
|---|---|---|
| POST | /payments/intents | `{ "ride_id": "..." }`. Authorize the server's authoritative ride fare. |
| GET | /payments/intents | List rider-owned intents, or all intents for authorized admin. |
| GET | /payments/intents/{id} | Owner/admin only. |
| POST | /payments/intents/{id}/capture | No body. Allowed only after ride completion. |
| POST | /payments/intents/{id}/refund | `{"amount_cents":100}` or `{}` for remaining balance. Admin only. |
| GET | /payments/intents/{id}/receipt | Owner/admin receipt after capture; lists refunds and net simulated amount. |

Lifecycle: authorized → captured → partially_refunded → refunded. One payment intent per ride. A cancelled ride cannot be newly authorized or captured. An existing local authorization is not a charge. The authoritative fare and currency must match on capture. Idempotency is scoped by operation and authenticated actor; reusing the same key for different request data results in 409. SQLite write transactions serialize mutations; refunds cannot exceed captured amount. The test provider uses deterministic fake references, not card tokens.

## Live provider boundary

`PaymentProvider` defines authorize/capture/refund with stable keys. `DemoPaymentProvider` is the only supplied implementation. A real provider requires credential vaulting, PCI-safe provider-token collection, webhook signature validation and event reconciliation, payment cancellation/expiration, 3DS/strong-customer-authentication handling as applicable, disputes, settlements, tax/regulatory evaluation and production monitoring. Do not interpret this test ledger as settled revenue or a real payment receipt.

## Tests

From backend with dependencies installed:

```powershell
.\.venv\Scripts\python.exe -m pytest test_payments.py test_payments_http.py -q
```

The tests cover persisted accounting, authoritative ride fare, role isolation, idempotency, completion-gated capture and partial/full refunds.


## Internal financial reconciliation

Administrators may GET `/api/v1/payments/reconciliation`. The report compares one consistent DB snapshot of completed rides, authorized payments, captured intents, and individual refund entries. Amounts are grouped per currency; different currencies are never totaled together. It flags completed rides without capture, cancellation with an outstanding test authorization, inconsistent fare/currency, orphan intents, missing capture references, and refunds that disagree with intent accounting. It returns an informational exception list, not instructions to automatically charge or refund a customer. The admin UI can export summary totals or exception rows to local CSV.

`settled:false` is deliberate: these internal figures do not establish bank or merchant settlement.

## Production gateway integration checklist

The application is intentionally locked to a test provider. `payment_gateway.py` defines a `ProductionGatewayAdapter` contract for a later separately reviewed production implementation; no external gateway connection, merchant credential, or live webhook endpoint exists. The current ledger rejects non-test providers. The contracts cover opaque provider payment-method tokens, stable operation keys, authorize/capture/void/refund requests, retrieval after an uncertain response, verified incoming events and paginated settlement reports.

A future integration should:

1. Choose a provider and verify its current official API contracts, country/currency support, marketplace split/connected-account terms, driver onboarding and payout requirements. Separate sandbox and live accounts, keys, webhooks, database records and queues. Start sandbox-only; live enablement requires explicit reviewed deployment configuration and authorization.
2. Collect payment details using the provider's PCI-compliant hosted UI/native SDK; store only provider-generated opaque reference and minimal display metadata. Never store PAN, CVV, full payment data, or secrets in the app, logs, database, CSV or source. Retrieve credentials from a scoped secret manager; rotate keys and control operator privileges.
3. Persist a server-driven command/outbox record before dispatch, including requested action, current authoritative amount/currency, provider idempotency key, actor, and internal intent ID. Do not perform a network payment while holding the local SQLite write transaction. If response is uncertain, retrieve the provider operation by its key/reference; never retry using a new key for the same operation. Validate provider results against expected currency, amount and state before applying a transition.
4. For signed inbound webhooks, use the provider's documented signature verification algorithm and the exact raw body bytes before parsing. Enforce timestamp/replay controls according to the provider documentation, rotate signing secrets safely, and reject invalid signatures without mutating accounting. Acknowledge only after durably recording the verified event with provider + event ID + environment uniqueness. Handle duplicate, delayed and out-of-order events safely; use server-side provider retrieval when state is ambiguous. Do not trust event body price or status over authoritative local/provider state.
5. Reconcile captures, refunds, voided authorizations, pending authorizations, disputes, fees, settlements and actual bank credits for each provider/currency separately. Retain audit history and manual exception workflows. A provider's capture is not proof of settlement. Add reversible operational handling for cancellation/expiration, customer authentication flows, disputes/chargebacks and partial refunds. No blind auto-charge or balance correction.
6. Establish PCI DSS scope, privacy/data-retention practices, applicable strong customer authentication, marketplace/KYC/AML and tax/payout responsibilities with qualified professionals and the provider. Test authorization, negative paths, concurrent retries, webhook deduplication/redelivery, token expiry, currency boundaries, refunds and reconciliation in provider sandbox before considering live processing.

### Local signed-event exercise

`SignedSimulatorEventVerifier` in `payment_gateway.py` verifies the local simulator protocol HMAC over the exact timestamp and raw event bytes with constant-time digest comparison, a time window, accepted event types and sandbox environment. Its algorithm is an exercise local to this project, **not** the signature format of a real payment provider. `VerifiedEventJournal` persists only a verified event's metadata and body hash, deduplicates identical re-deliveries and rejects conflicting IDs; it accepts sandbox test events only and does not mutate the ledger. No network endpoint invokes the verifier. Tests do not send data to any outside service.

Run the extended suite:

```powershell
.\.venv\Scripts\python.exe -m pytest test_payments.py test_payments_http.py test_payment_gateway.py -q
```

Business accounts: organization-linked rides use a separate internal simulated billing ledger and are rejected by consumer authorization/capture. Reconciliation reports completed business billing in distinct per-currency fields; legacy consumer intents tied to a business ride are flagged for manual review. No duplicate charge is attempted.
