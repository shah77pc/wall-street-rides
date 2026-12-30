# Courier delivery API (local)

Base: /api/v1. Bearer authentication. Approved **courier** accounts have separate
availability/location from ride drivers; courier signup is pending admin
approval. Approved rider, merchant, business_manager and business_member
accounts may create sender deliveries. The local demo courier account is
courier@example.test / the locally configured RIDE_DEMO_PASSWORD (demo only). No real delivery, payment,
cash handling, payout, SMS, emergency service or proof media is provided.

## Sender

POST /deliveries/quote
```json
{"pickup":{"address":"Pickup","lat":32.7157,"lng":-117.1611},
 "dropoff":{"address":"Drop-off","lat":32.7331,"lng":-117.1447},
 "package_size":"small","weight_kg":2}
```

Quote returns quote_id, expires_at (UTC, 10-minute window), distance_km,
duration_min, fare_cents, courier_earnings_cents, currency, route_source.
Server checks both endpoints against configured service zones, caps route
distance at 150 km, and computes fare; optional authorized configured routing
provider is used only if configured. No payment is authorized or charged.

POST /deliveries with the above fields plus recipient_name (required),
recipient_phone?, sender_name?, sender_phone?, package_note?, contactless
(default false), quote_id?. A quote is sender-bound, exact-request-bound,
expiring and one-use. Optional Idempotency-Key header prevents duplicate
booking and rejects different data using the same key. Initial response 201
contains a one-time proof_code (six digits) for the sender to share personally
with the recipient. The server stores salted hash only, never PIN plaintext.
Replays/history do not return a PIN. POST /deliveries/{id}/proof-code rotates
the PIN for the sender while open.

GET /deliveries lists scoped sender/courier/admin history with bounded
limit/offset. GET /deliveries/{id}, /tracking and /events are participant-scoped;
unrelated callers receive 404. Active sender and assigned courier can view
precise addresses, opted-in contact details and only the current online
courier location. Before assignment and in completed courier history there
are only approximate locations and no personal recipient/sender contact.
Admin operations list uses coarse locations and no recipient contact.

POST /deliveries/{id}/cancel {reason?} is allowed for sender, assigned courier,
or admin only while requested or accepted (before parcel is picked up). After
pickup, reporting an issue is the safe path; the server does not pretend to
return the package. GET /deliveries/{id}/receipt is available on delivery and
explicitly identifies payment_status: not_processed.

## Courier

GET /courier/profile returns id/name/email/role/approved, online, vehicle_mode
(bike/car/van, default car), location and active_delivery_id.
POST /courier/availability {online,vehicle_mode?}. A courier must finish or
cancel their active job before going offline/changing modes. Going offline
clears the current location. POST /courier/location {lat,lng} only while online.
Only the latest opted-in location is stored; stale fixes (over five minutes)
are not used for dispatch/tracking.

GET /courier/requests returns nearby (within 50 km), capacity-compatible
requested jobs ordered by approximate pickup distance, without exact address,
recipient/sender PII or proof code. The assigned courier gets exact info only
after successful accept. Size/weight: small <=5 kg (bike/car/van), medium
<=20 kg (car/van), large <=50 kg (van). A courier can decline an offer without
cancelling the sender's job.

POST /deliveries/{id}/accept, /decline, /pickup, /in-transit (alias /start),
/deliver (alias /complete). State:
requested -> accepted -> picked_up -> in_transit -> delivered (or cancelled
before pickup). Accept is atomic; two couriers cannot win the same job and
one courier cannot hold multiple active jobs. Pickup and transit actions have
no body. Deliver requires:
```json
{"proof_method":"pin","pin":"123456"}
```
or {"proof_method":"contactless"} only when sender enabled contactless delivery.
Five failed PIN attempts are persisted and lock PIN verification until sender
rotates it. Completion stores timestamp/method/verified metadata; it clears
PIN hash and salt and never accepts photos, signatures or sensitive proof files.
GET /courier/earnings returns total_cents, today_cents, delivery_count,
currency, payout_status:not_processed.

POST /deliveries/{id}/issues {category,note?} with category:
recipient_unavailable, package_damaged, address_problem, safety, other.
Participants can view /issues; reporter and operations admin see notes,
other participant sees category/status only. No emergency dispatch implied.
Admin list GET /admin/deliveries, /admin/delivery-dashboard,
 /admin/delivery-issues; PATCH /admin/delivery-issues/{issue_id} {status:open|resolved}.
Operations resolution changes issue status, not physical parcel ownership.

All test accounts/locations are synthetic only. No financial settlement occurs.
See test_delivery.py for actual end-to-end isolated SQLite API tests.

