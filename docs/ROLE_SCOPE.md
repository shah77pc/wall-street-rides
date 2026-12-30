# Local platform role scope and launch matrix

This is a local engineering implementation with synthetic/test accounts. It is not a public commercial deployment. The demo uses a single loopback API; production users, funds and passenger operations remain outside the verified local test scope.

| App / role | Local URL | Main workflow |
|---|---|---|
| Rider/customer | http://127.0.0.1:8101/ | Account, ride estimate/request/status, test payments/receipt, messages, support, notifications; customer/business and delivery workflows as implemented in this release |
| Driver | http://127.0.0.1:8102/ | Approved driver/vehicle, online consent, simulated or authorized location, dispatch, decline/accept/arrival/start/complete, earnings estimate, support, notifications |
| Administrator | http://127.0.0.1:8103/ | Network operations, accounts/approval, fleets/vehicles, trip oversight, payment/test reconciliation, pricing, support/audit, staff provisioning |
| Fleet owner | http://127.0.0.1:8104/ | Independent role-locked vehicle/fleet/assignment, trip and indicative finance/reporting workspace |
| Financial operator | http://127.0.0.1:8105/ | Independent role-locked payment/trip ledgers, reconciliation/payout estimates; no unrestricted admin CRUD or real payout authority |
| Dispatcher/support operator | http://127.0.0.1:8106/ | Dedicated staff console: scoped dispatch and support permissions, queue/roster, confirmed assignment and pre-trip cancellation, case triage and messages/status |
| Courier | http://127.0.0.1:8107/ | Dedicated delivery worker flow with scoped offers, consent/location, pickup/drop-off and sender-provided proof workflow as supported by the backend |
| Business manager/member | Rider app (8101), 8108 reserved if a separate app is added | Scoped organization and employee/member accounts, monthly allowance caps/reservations, test-ledger booking and reporting |
| Merchant | http://127.0.0.1:8109/ | Role-locked merchant customer-order workspace; approved identity and own order scope, not unrestricted platform administration |

## Local release commands

Core:

```powershell
.\scripts\start-platform.ps1 -Demo
```

Expanded release (requires all eight separate compiled portal bundles; business is part of rider):

```powershell
.\scripts\start-platform.ps1 -Demo -Expanded
```

`-Build` rebuilds selected Flutter apps before launch. A deliberate `-Provider mapbox -Build` for non-demo operation enables the public-token provider configuration; no private token is needed or accepted. Do not activate permanent geocoding without reviewing the provider's storage rules and possible billing. Demo remains offline. `./scripts/stop-platform.ps1` gracefully stops the single local instance.

## Demo identities

All are fictional local test accounts seeded only in explicit demo mode, password `the locally configured RIDE_DEMO_PASSWORD`:

- rider@example.test, driver@example.test, admin@example.test, fleet@example.test
- dispatcher@example.test, support@example.test, finance@example.test
- courier@example.test, merchant@example.test
- business@example.test, employee@example.test

Do not reuse any of these identities or passwords for non-demo operation.

## Explicit production launch requirements

The user must select and approve owned domains/hosting accounts, a real production environment and cost budget; actual payment merchant account and approved tokenized processor, payout/fraud/chargeback integration; mapping provider usage/budget and storage terms; authorized identity/KYC, operator/vehicle licensing and insurance, accessibility and local regulatory compliance; transport/delivery contracts and support/emergency operations; verified native app builds, signing keys, release distribution and provider production credentials.

Locally verified or simulated trip, delivery, notification, settlement or finance records do not establish real network capacity, actual money transfer, completed legal/KYC or public deployment. See production deployment material (not part of this offline source preview), production deployment material (not part of this offline source preview) and individual app/backend documents for current scope, restrictions and test evidence.

