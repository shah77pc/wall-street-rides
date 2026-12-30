# Local food/merchant commerce API

This module provides persistent catalog and food-order workflows linked to the
actual local courier delivery domain in DELIVERY.md. No real food purchase,
delivery, payment, settlement, merchant contact, or notification provider is used.
All prices are integer cents and payment/payout status is not_processed. Courier
handoff is local-only; configured authorized routing may be used, but tests unset
provider configuration and never call it.

Base /api/v1 + authenticated bearer token. Demo only merchant@example.test /
the locally configured RIDE_DEMO_PASSWORD is approved merchant. Demo mode seeds a synthetic Market Kitchen
and three items without modifying existing stores; normal mode does not seed.

## Merchant store & catalog

Approved merchant owns only its own stores:
- GET /merchant/stores; POST /merchant/stores
  {name,description?,pickup:{address,lat,lng},contact_phone?,open:true}.
- PATCH /merchant/stores/{store_id} changes the provided fields, including active
  and open. Pickup location is a merchant-provided business address; contact
  phone is private to merchant and active assigned courier.
- GET /merchant/stores/{store_id}/items; POST same
  {name,description?,category:"General",price_cents,weight_kg:0.5,available:true}.
- PATCH /merchant/stores/{store_id}/items/{item_id} updates only supplied fields.
  Use available:false instead of deleting historical catalog data.

Merchant order list GET /merchant/orders; GET /merchant/orders/{id}.
POST /merchant/orders/{id}/accept, /prepare, /ready advances placed ->
accepted -> preparing -> ready. The ready transaction creates exactly one
linked requested delivery job in the courier queue, with the consumer as sender,
the merchant pickup location as parcel origin and the recipient handoff PIN hash
transferred from the original order. Repeating ready cannot duplicate the job.
Merchant never receives the PIN or private consumer destination/contact.

POST /merchant/orders/{id}/cancel {reason?} cancels before courier pickup and
atomically cancels linked delivery if still requested/accepted. After physical
pickup, the delivery issue workflow must be used. GET /merchant/earnings shows
delivered order count and gross product subtotal, not settled payout; the courier
fee is separate and already reflected in delivery records.

## Consumer storefront/order

Approved rider, business_manager or business_member:
- GET /commerce/stores (active/open stores of approved merchants; no merchant
  contact phone or account ID).
- GET /commerce/stores/{store_id}/menu returns available menu item records.
- POST /food/orders/quote:
```json
{"store_id":"store UUID","items":[{"item_id":"item UUID","quantity":2}],
 "dropoff":{"address":"Customer provided dropoff","lat":32.7331,"lng":-117.1447}}
```
Returns item snapshots, subtotal_cents, delivery_fee_cents, total_cents,
currency, distance_km, duration_min and route_source. Server validates item
availability, sizes/weight, service coverage and route distance.
- POST /food/orders same fields plus recipient_name, recipient_phone?,
  contactless:false, expected_total_cents? (supply the displayed quote total;
  stale price rejected with 409 and re-quote required). Optional Idempotency-Key
  header prevents duplicate orders; changed details for same key rejected.
  Server calculates prices from store; never accepts client unit price.
  Order snapshots preserve item price, quantity and totals after menu updates.
- Initial 201 returns proof_code, six-digit handoff PIN. Store salt/hash only,
  transfer it atomically into linked delivery. Replays/history do not reveal PIN.
  POST /food/orders/{order_id}/proof-code rotates the PIN for buyer only, before
  or during an open linked delivery.
- GET /food/orders, /food/orders/{id}, /food/orders/{id}/events; POST
  /food/orders/{id}/cancel {reason?}. Buyer history and delivery details scoped
  to individual account; business purchase authorization/budget/organization
  reporting may need separate enterprise workflow. Merchant does not receive
  private drop-off/recipient/contact before or after ready.

Order has merchant workflow status (placed, accepted, preparing, ready, cancelled)
and fulfillment_status derived from actual linked delivery status when ready:
ready, courier_assigned, picked_up, in_transit, delivered, delivery_cancelled.
delivery_id enables consumers to use /deliveries/{id} and /tracking. Courier
accepts the ready job, picks up parcel, transitions in transit and completes by
recipient PIN or contactless (only if buyer opted in). This is a shared actual
transactional delivery lifecycle, not a separate mock status.

Admins: GET /admin/merchant-stores, /admin/food-orders, /admin/commerce-dashboard.
Admin order view omits exact recipient/contact and drop-off, while operational
metrics remain visible. All price and payout figures are local estimates and
not processed financial transactions.

Verification: test_merchant.py exercises actual FastAPI+SQLite APIs including
menu management, price snapshots, customer/merchant account isolation, order
creation, one linked courier dispatch, actual PIN delivery, cancellation,
and earnings. Provider calls disabled in tests.

