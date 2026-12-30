# RidePlatform REST API
Base: `http://localhost:8000/api/v1` (Android emulator: `http://10.0.2.2:8000/api/v1`). Health: GET /health at server root. API docs /docs. JSON; authenticated endpoints require Authorization: Bearer <access_token>. Errors: HTTP 400/401/403/404/409/422 with detail. Currency USD by default (configurable). All money values integer cents. IDs are UUID strings; timestamps ISO UTC. Lists returned as JSON arrays. Never store card numbers. All payment operations start simulated, not real payment processing.

## Accounts
- POST /auth/register {name,email,password,role:"rider"|"driver"|"fleet_owner",phone?} => {access_token,token_type:"bearer",user}.
- POST /auth/login {email,password} => same. POST /auth/logout. GET /me => user.
- User: {id,name,email,role,phone,approved}. Riders automatically approved; driver and fleet owner accounts await admin approval.
- PATCH /me {name?,phone?}. POST /auth/change-password {current_password,new_password}.
- Explicit local demo seed accounts only: rider@example.test, driver@example.test, admin@example.test, fleet@example.test, all password the locally configured RIDE_DEMO_PASSWORD; do **not** use demo mode in production.

## Rides
- POST /rides/estimate {pickup:{address,lat,lng},dropoff:{address,lat,lng},vehicle_type:"standard"|"xl"|"premium"} => {distance_km,duration_min,fare_cents,currency}.
- POST /rides (rider only) same JSON => ride.
- GET /rides, GET /rides/{id} => list / single, scoped to caller.
- POST /rides/{id}/accept (approved online driver), /arrive, /start, /complete (assigned driver), /cancel (rider/assigned driver or admin, optional {reason}), /rating {stars:1..5,comment?} (ride participants after completion, one each). Each returns ride except rating returns {id,ride_id,stars,comment}.
- Status graph requested -> accepted -> arrived -> in_progress -> completed; cancel permitted before completion (rider cannot cancel in_progress).
- Ride: {id,rider_id,rider_name,driver_id,driver_name,status,pickup:{address,lat,lng},dropoff:{address,lat,lng},vehicle_type,distance_km,duration_min,fare_cents,currency,created_at,updated_at,driver_location:{lat,lng}|null,cancel_reason,cancelled_by,accepted_at,started_at,completed_at}.
- GET /rides/{id}/events => status/change log. GET /rides/{id}/messages, POST /rides/{id}/messages {text}. Active ride participants only may post; history visible to authorized participants. Poll GET ride to refresh live status/location; client may poll every 3–5 seconds.
- GET /rides/{id}/receipt => completed ride receipt including fare, distance, currency, status; payment outcome separate.
- GET /driver/requests => nearby requests (online approved driver with matching vehicle type, sorted nearest). Offline -> [].
- GET /driver/profile => {id,name,email,role,phone,approved,online,location:{lat,lng}|null,vehicle:{id,make,model,plate,vehicle_type,year}|null,fleet:{id,name}|null}.
- POST /driver/availability {online} => profile. POST /driver/location {lat,lng} => profile; visible only to authorized ride participants/admin/fleet. GET /driver/earnings => {total_cents,today_cents,trip_count,currency}.

## Saved places and support
- GET /places, POST /places {label,address,lat,lng}, DELETE /places/{id}.
- GET /support, POST /support {subject,message,ride_id?,category?} => ticket; categories general, safety, payment, trip.
- POST /rides/{id}/safety {message,lat?,lng?} creates priority safety support ticket; **not an emergency-service dispatch**.
- Ticket: {id,user_id,ride_id,subject,message,category,status,response,created_at,updated_at}.

## Admin
All routes require admin role.
- GET /admin/dashboard => {rider_count,driver_count,online_drivers,active_rides,completed_rides,revenue_cents,fleet_count,vehicle_count,open_tickets}.
- GET /admin/users, GET /admin/drivers, POST /admin/drivers/{id}/approve {approved}, POST /admin/users/{id}/approve {approved}.
- GET/POST /admin/fleets {name,owner_name?,contact_email?,owner_id?,status?}; PATCH /admin/fleets/{id} same optional fields.
- GET/POST /admin/vehicles {fleet_id,make,model,year,plate,vehicle_type,capacity?,status?}; PATCH /admin/vehicles/{id} same optional fields; POST /admin/vehicles/{id}/assign {driver_id|null}.
- GET /admin/rides, GET /admin/support, PATCH /admin/support/{id} {status:"open"|"resolved",response?}.
- Fleet: {id,name,owner_name,contact_email,owner_id,status,created_at,vehicle_count,driver_count}. Fleet status active/suspended.
- Vehicle: {id,fleet_id,fleet_name,make,model,year,plate,vehicle_type,capacity,status,driver_id,driver_name}. Status active/maintenance/inactive.
- Driver: profile shape above. User arrays include approved boolean.

## Fleet owners
Approved fleet owner accesses only fleets assigned by admin. GET /fleet/fleets, GET /fleet/vehicles, GET /fleet/drivers, GET /fleet/rides, GET /fleet/dashboard (counts, gross fare, driver earnings; estimates not settled payouts). POST /fleet/vehicles (must be own fleet), PATCH /fleet/vehicles/{id} (own vehicle only), POST /fleet/vehicles/{id}/assign {driver_id|null} (own fleet driver only), POST /fleet/drivers/{driver_id}/enroll {fleet_id} (driver must consent via POST /driver/fleet-consent {fleet_id}; own fleet only).

## Payments
- POST /payments/intents {ride_id}; POST /payments/intents/{id}/capture; POST /payments/intents/{id}/refund {amount_cents?}; GET /payments/intents/{id}; GET /payments/intents/{id}/receipt; GET /payments/intents. Mutations require Idempotency-Key header. See payments.py and payment docs for details. Authorization and amounts derived server-side, local simulation only; refunds admin only. Ride complete and payment capture separate.

## Configuration
Set RIDE_DB absolute path if desired (default backend/data/ride.db); RIDE_DEMO=1 to seed local accounts. RIDE_CORS_ORIGINS controls origins, defaults localhost development only; RIDE_CURRENCY USD default. Run uvicorn main:app --host 127.0.0.1 --port 8000. Real maps/routing, identity verification, emergency response, card processing, push/SMS, production hardening, compliance and hosting require provider setup and separate verification. Fare estimate is straight-line distance with documented road-distance factor; not an actual route.


## Operator commands and extra endpoints
- GET /admin/audit => [{id,actor_id,actor_name,action,target_id,detail,created_at}].
- GET/PATCH /admin/pricing => {base_cents,per_km_cents,per_min_cents,minimum_cents,xl_multiplier,premium_multiplier,currency}; PATCH accepts only changed numeric fields, excluding currency.
- POST /admin/drivers/{driver_id}/enroll {fleet_id} requires driver consent for fleet enrollment.
- For a non-demo database, create your first administrator interactively: `.venv\Scripts\python.exe manage.py create-admin`. It securely prompts for a new password. No account is automatically elevated.
- Local SQLite backup command: `.venv\Scripts\python.exe manage.py backup --output <new-path.db>`, uses SQLite online backup and refuses existing files.
- Driver earnings and fleet financial reports are estimated allocations of completed fares, **not actual settled payouts**. Payments are explicitly a demo processor with separate receipt/status records.
- Keep demo DB and real-data DB separate; do not reuse the seeded demo database in deployment. Run backend on loopback or an approved development interface only. Require HTTPS, production identity verification and payment integration, external routing, secure secret storage, monitoring, durable database migration strategy and jurisdiction-specific transport/payments compliance before operating commercially.

### Optional authoritative road routing
Set RIDE_ROUTING_URL to an explicitly authorized OSRM-compatible provider base URL (e.g. self-hosted loopback http://127.0.0.1:5000). HTTPS required outside loopback; no automatic external defaults. Pickup/dropoff coordinates are sent to that configured service. Server uses road distance/duration for authoritative fares; on provider errors returns 503, never silently changes pricing method. If unset, fare estimate uses the documented local straight-line approximation. Estimate response includes route_source (local_estimate or road_provider); health includes routing_mode. Configure and verify an authorized provider before production. 

### Driver decline
POST /rides/{ride_id}/decline (authenticated, approved online driver with matching active vehicle; no request body) returns HTTP 200 {ride_id,declined:true,created_at}. The decline persists in SQLite per driver/per ride and repeated calls return the same result. GET /driver/requests omits that ride for this driver; other drivers still receive it. No global ride status changes and the declining driver cannot accept the same ride. Returns 401 for no authentication, 403 for wrong role/approval, 404 for unavailable ride, 409 for driver dispatch conflicts.


## Durable in-app notification inbox
Bearer authentication required; users see and mutate **only their own notifications**, regardless of role. Admin does not read another user's notification inbox.
- GET /notifications?unread_only=false&limit=100&before_id=<optional> returns `{items:[{id,type,title,message,ride_id,support_id,created_at,read_at}],unread_count,next_before_id}`. `limit` 1–200; `before_id` is a same-user cursor; unrelated or invalid IDs return 404. Sorted newest first with deterministic ID tie-breaker. `next_before_id` null on last page. `read_at` initially null; `ride_id` and `support_id` optional/null.
- GET /notifications/unread-count returns `{unread_count}` (all unread items, independent of current page).
- POST /notifications/{id}/read (no body) marks one item read and returns that notification; repeated calls preserve original `read_at`, foreign IDs return 404.
- POST /notifications/read-all (no body) returns `{updated_count,unread_count:0}` after transactionally marking currently unread records.
- Event types: ride_requested, ride_accepted, ride_arrived, ride_started, ride_completed, ride_cancelled, ride_message, support_received, support_updated, account_approval, fleet_vehicle_assignment.
- Riders get request confirmation and ride transitions; drivers receive available dispatch alerts only when eligible and online (including on later availability/location changes), assigned ride transitions, messages, and relevant account/fleet changes; fleet owners see assigned-fleet ride transitions/assignments; administrators receive pending account and support alerts, not every private ride/chat event.
- Dispatch alerts are historical notices, not live availability. A request may be accepted/declined/cancelled since delivery; refresh GET /driver/requests and validate live state before acting. A declined ride is not reoffered to that driver. Chat text, precise addresses, exact coordinates and support details are intentionally not copied into notifications. Use authorized ride/support views for details.
- Notifications are inserted within their source SQLite transaction. Dedupe by user and event key prevents duplicate dispatch/ride alerts on retries. No external push, SMS, email, device background delivery or emergency-service notification exists. Poll in-app with authenticated requests; this is a local durable inbox, not a commercial-scale event delivery system. See DEPLOYMENT.md for migration and delivery requirements.



### Mapbox server routing (opt-in public token)
Set RIDE_MAPBOX_PUBLIC_TOKEN in authorized, untracked server configuration to select Mapbox Directions v5 driving mode. Use a public token only (pk.*); server rejects secret credentials and refuses simultaneous OSRM/Mapbox configuration. No token material is included in application logs, health, error payloads, or route estimates. As with explicit OSRM configuration, selected provider receives pickup/dropoff coordinates; its validated road distance and duration are used to calculate fare server-side. Provider errors return 503 with generic text (no credential or URL leakage), not an offline fallback. Health and quote fields `routing_provider` are mapbox, osrm or none; `routing_mode`/quote route_source advertise road_provider vs local_estimate. Test suite only uses mocks; no real network/metered directions requests performed.

### Optional authoritative service zones
Set RIDE_SERVICE_ZONES_JSON to JSON or RIDE_SERVICE_ZONES_FILE to a local UTF-8 JSON file (one only). Unset defaults to `{enabled:false, areas:[]}` with existing behavior.
GET /service-zones requires auth and returns `{enabled,areas}` in this shape:
```json
{"enabled":true,"areas":[{"id":"downtown","name":"Downtown","type":"circle","center":{"latitude":32.7157,"longitude":-117.1611},"radiusMeters":5000},{"id":"airport","name":"Airport coverage","type":"polygon","vertices":[{"latitude":32.73,"longitude":-117.21},{"latitude":32.74,"longitude":-117.20},{"latitude":32.72,"longitude":-117.19}]}]}
```
When enabled the server validates both endpoints independently inside the allowed union of zones (boundaries inclusive) before any estimate or new ride/route provider call; 422 outside. Enabled empty zones deny all. Polygon coordinates are local planar geometry; antimeridian crossing unsupported. This is global pickup/drop-off policy; not per-fleet coverage or a guarantee route geometry stays within zones. Config loads at app startup; not editable by clients. No effect on already existing ride lifecycle. Client maps render/display policy but cannot override server validation.

### Active assigned vehicle details
Vehicle create/patch accepts optional nullable `color`; existing records preserve unknown/null color. Driver and admin vehicle details include color. Authorized active assigned trip response includes `vehicle:{id,make,model,year,plate,color,vehicle_type}` for pickup verification. Requested, completed and cancelled rides return `vehicle:null`. Only the current assigned vehicle is represented; historical records do not claim a now-current vehicle's properties were historically correct. Ride access remains scoped to participants/admin/authorized fleet owner. No extra owner or driver personal information is included.



## Phase 3 scoped operations staff
Distinct role identifiers: dispatcher, support_agent, financial_operator. They are not public self-registration options. Administrator creates staff explicitly and scopes functionality by role; demo users only when RIDE_DEMO=1: dispatcher@example.test, support@example.test, finance@example.test, password the locally configured RIDE_DEMO_PASSWORD (never production). Existing rider/driver/admin/fleet roles unchanged.

### Staff provisioning (admin only)
- GET /admin/staff => array of public user objects.
- POST /admin/staff {name,email,password,phone?,role:"dispatcher"|"support_agent"|"financial_operator"} => approved public user (201); password must be 14–128 characters, never returned or logged. Existing email conflicts, no promotion to admin.
- PATCH /admin/staff/{id} {name?,phone?,approved?,role?} => public user; role reassignment or deapproval revokes active sessions. Staff cannot modify their own role, or operate unrelated admin/fleet/payment workflows. Change password through own authenticated account endpoint. Audit logs record provisioning and role/approval changes.

### Dispatch (approved dispatcher or admin)
- GET /dispatch/dashboard => {requested_count,active_ride_count,online_drivers,available_drivers,driver_count}.
- GET /dispatch/queue => requested rides array. GET /dispatch/rides => accepted/arrived/in_progress ride array.
- GET /dispatch/drivers => driver profile array with available_for_dispatch:boolean, active_ride_id:string|null.
- POST /dispatch/rides/{id}/assign {driver_id} => accepted ride. Requires requested state and an eligible approved/online driver with matching active vehicle and fleet; same local dispatch radius, one active trip, and decline exclusion as driver accept, atomic update. Cannot force a driver into conflicting/ineligible work. Repeated identical already-accepted assignment is idempotent.
- POST /dispatch/rides/{id}/cancel {reason} => cancelled ride. Requires before-start state; repeated cancelled result idempotent. Source ride timeline and scoped notifications remain intact; audit records the dispatch operator. Dispatch request queue alerts are private to approved dispatcher users. Staff cannot impersonate rider or driver, advance trip on their behalf, or see private ride chat.

### Support operations (approved support_agent or admin)
- GET /support-agent/dashboard => {total_count,open_count,resolved_count,open_safety_count}.
- GET /support-agent/cases => support tickets array with user_name, note_count; open and safety matters prioritized.
- GET /support-agent/cases/{id} => support ticket plus notes:[{id,ticket_id,author_id,author_name,text,created_at}].
- PATCH /support-agent/cases/{id} {status:"open"|"resolved",response?} => updated case. Omitted response preserves previous response; an explicit null clears it. Customer-facing status/response changes notify case creator.
- POST /support-agent/cases/{id}/notes {text} => internal staff note (201). Internal notes never appear in consumer support API or notifications; audit records note ID, not note content.
- Support operator cannot access dispatch, finance, admin account/fleet operations or unrelated private user inboxes. Safety tickets remain internal and do not contact emergency responders.

### Finance (approved financial_operator or admin; read-only)
- GET /finance/reconciliation => transactionally derived simulated-payment reconciliation; see PAYMENTS.md and /payments/reconciliation administrator route. Shape {generated_at,provider_mode,settled:false,ride_count,intent_count,currencies:[{currency,completed_ride_count,completed_fare_cents,authorized_cents,captured_cents,refunded_cents,net_captured_cents,missing_capture_cents}],discrepancy_count,discrepancies:[{code,severity,ride_id,intent_id,ride_status,payment_status,fare_cents,payment_cents,currency,explanation}],truncated}.
- GET /finance/payment-ledger => array of intent summary fields id,ride_id,amount_cents,currency,status,refunded_cents,provider,created_at,updated_at (no provider credential or personal location details).
- GET /finance/payout-ledger => {generated_at,settled:false,currency,items,totals,completed_ride_count,truncated}. Each item {ride_id,driver_id,driver_name,fleet_id,fleet_name,completed_at,currency,fare_cents,driver_earnings_cents,fleet_share_cents,payment_status,captured_cents,refunded_cents,net_captured_cents,settled:false}. Totals include fare_cents,driver_earnings_cents,fleet_share_cents,captured_cents,refunded_cents,net_captured_cents for **configured currency** across completed rides; item list bounded to 1000. Gross fare allocations 80% driver/remaining fleet estimate, not net settlement. Captured/refunded amounts derive persisted test payment records. Reconciliation spans currencies separately.
- GET /finance/trips => same finance-safe ledger item list. GET /finance/dashboard => totals plus completed_ride_count, currency, unsettled:true, settled:false.
- No staff financial write, refund, payout execution, real settlement or card handling. Existing authorized demo payment/refund routes remain admin/rider scoped as documented. GET /payments/reconciliation remains admin-only; finance uses its dedicated read-only equivalent.

### Additional authenticated entity roles
Courier and merchant may register through regular public signup and await admin approval; business_manager/business_member are organization-provisioned (not public self-signup). Explicit demo seeds courier@example.test, merchant@example.test, business@example.test, employee@example.test, password the locally configured RIDE_DEMO_PASSWORD. See delivery and business module contracts for scoped endpoints. Courier is distinct from passenger ride driver to avoid dual-role work assignment.


Finance business billing distinction: completed business-ledger rides report payment_status "business_internal" and business_billed_cents separately in payout ledger items/totals. They do not count as consumer captured/refunded payment. Internal business billing is not external settlement; see dedicated business API.

Courier finance: GET /finance/delivery-ledger (approved financial_operator/admin) returns {generated_at,currency,settled:false,items:[{delivery_id,courier_id,courier_name,delivered_at,currency,fare_cents,courier_earnings_cents,platform_share_cents,payment_status:"not_processed",settled:false}],totals:{fare_cents,courier_earnings_cents,platform_share_cents},delivered_count,truncated}. Finance/dashboard includes nested deliveries summary. Completed delivery estimates are kept separate from ride ledger and actual captures; no recipient, exact location, proof or payment data is shared in finance view.

Merchant commerce finance: GET /finance/merchant-ledger (approved financial_operator/admin) returns {generated_at,currency,settled:false,items:[{order_id,store_id,store_name,delivered_at,currency,subtotal_cents,delivery_fee_cents,total_cents,payment_status:"not_processed",settled:false}],totals:{subtotal_cents,delivery_fee_cents,total_cents},delivered_count,truncated,delivery_fee_already_in_delivery_ledger:true}. Finance/dashboard adds nested merchant_orders summary. Only delivered food-order records are reported; the linked delivery fee is already present in /finance/delivery-ledger, so **do not add both delivery fee totals as separate revenue**. No actual customer charge, merchant settlement, courier payout or external delivery execution is performed.


## Phase 3 ecosystem module references
- Courier parcel delivery: [DELIVERY.md](DELIVERY.md). Persistent quote/order, eligibility, availability/location freshness, delivery state, private recipient proof, courier earnings and support issue records. Separate approved courier and passenger driver roles. Delivery fees/earnings are estimates; no live shipment or payment.
- Merchant commerce: [MERCHANT.md](MERCHANT.md). Approved merchant owns store/catalog and order queue, customers browse menu and place simulated orders, kitchen acceptance/preparation/ready atomically creates linked courier fulfillment, protected proof and cancellation. Server prices snapshots, no external food purchase or card charge.
- Business mobility: approved business_manager/business_member with active organization membership; admin provisions organization and managers, manager provisions employees only. GET /business/organization => {organization,membership,is_manager,spend}; GET /business/spend; GET /business/members (manager organization-scoped, member own); PATCH /business/members/{member_user_id} {monthly_limit_cents?,active?} manager-controlled non-manager limits/activation (active trip blocks suspension).
- POST /business/rides/estimate and /business/rides accept existing RideRequest plus member_user_id? (manager can select own org employee; members themselves only), cost_center?, purpose?. Quote reports eligibility, bookable_remaining_cents, billing_mode "internal_test_ledger"; booking atomically enforces organization and member monthly caps, one active ride, and authoritative route/fare. Booking returns {id,organization_id,ride_id,member_user_id,member_name,booked_by_user_id,fare_cents,currency,billing_status,billing_mode,cost_center,purpose,created_at,ride}. Billing status reserved while active, posted when completed, void on cancellation. GET /business/rides?limit=100&before_id=... => {items,next_before_id}; GET /business/rides/{record_id}; POST /business/rides/{record_id}/cancel {reason}; pre-start only. Ordinary driver dispatch supports the resulting ride. Organization ledger is simulated/internal and specifically excluded from consumer payment authorization/capture and missing consumer payment reconciliation.
- POST /business/members/provision {name,email,password,phone?,role:"member",monthly_limit_cents?} (manager within own organization). Admin GET/POST /business/admin/organizations {name,monthly_budget_cents}; PATCH /business/admin/organizations/{org_id} {name?,monthly_budget_cents?,active?}; POST /business/admin/organizations/{org_id}/provision {name,email,password,phone?,role:"manager"|"member",monthly_limit_cents?}; GET/POST /business/admin/organizations/{org_id}/members where POST assigns existing approved business user {user_id,role,monthly_limit_cents?}; PATCH /business/admin/organizations/{org_id}/members/{member_user_id} {monthly_limit_cents?,active?}. Password provisioning requires at least 14 characters and is not returned; no external invite or communication sent. No public business self-signup or cross-org exposure.
- No real user notification delivery, merchant/courier external transaction, food purchase, transport or invoice settlement is enabled. See DEPLOYMENT.md for production transition. Merchant/order, courier, business, driver and fleet data remain independently permission-scoped. For operations read-only commerce ledgers, delivery fees already included in courier totals must not be counted twice in merchant totals.



## Optional live-update conditional polling
GET /api/v1/sync is an additive authenticated foreground-refresh hint, not a replacement for canonical ride/delivery/food/business/detail APIs.
- Send `Authorization: Bearer ...` only in the request header. Optional `If-None-Match` header contains the opaque ETag returned by the previous successful request for the **same session/user**. Never put a Bearer/session token in a URL, query, log or client cache.
- Response 200 JSON with `ETag`, `Cache-Control: private, no-store`, `Vary: Authorization`; 304 has no body when the scoped snapshot has not changed. Every request authenticates before considering the ETag. Weak ETag syntax and a comma-separated list are accepted; ETags are per-user, opaque and per-process, not authorization credentials. Clear them on logout, login/account change, API change or reconnect; omit the header for a fresh snapshot. Server restart deliberately rotates ETags.
- Response shape:
```json
{
  "role":"rider",
  "approved":true,
  "notifications":{"unread_count":0,"latest_id":null,"latest_created_at":null,"last_read_at":null},
  "active_rides":[],
  "active_deliveries":[],
  "active_food_orders":[],
  "active_business_rides":[],
  "dispatch_queue":null,
  "operations":null,
  "truncated":{"rides":false,"deliveries":false,"food_orders":false,"business_rides":false},
  "poll_after_seconds":15
}
```
- Active ride and delivery summaries: {id,status,updated_at,location_updated_at}; food summaries {id,status,updated_at,delivery_id,delivery_status,delivery_updated_at,location_updated_at}; business summaries {record_id,ride_id,status,updated_at,location_updated_at}. Nullable fields mean absent/unavailable; exact coordinates/addresses, person/contact details, chat/support content, delivery proof and payment secrets are excluded. Delivery/courier location timestamp becomes null at freshness timeout; driver location server timestamp remains subject to documented local presence limitation.
- Authorization follows entity ownership and approved role scopes: consumer own ride/delivery/food; driver assigned ride+eligible queue revision; courier assigned delivery+eligible queue revision; merchant owned stores' active food and own sender delivery; fleet owner assigned-fleet rides; approved business manager active organization records, business member own records. Dispatcher/admin can see allowed ride-operation summaries; support only its scoped case count/latest update and note revision; finance only aggregate completed/ledger revision metadata; unapproved accounts receive only own notification summary and role approval status. No role inherits another user's notification inbox.
- Driver/courier dispatch_queue may contain {page_count,revision,truncated}; revision is opaque and computed from a **bounded candidate page** under local eligibility, availability, location and decline restrictions. It is a refresh hint, not a complete availability count. Re-query the canonical queue and atomically validate accept/assignment on the server. Admin/dispatcher operations may contain ride_queue and drivers aggregate revisions; admin/support_agent support and support_notes aggregates; admin/financial_operator finance, payments and delivered aggregates. No financial or private case content is delivered here.
- Active arrays bounded to 50 rows per scope, newest first; truncated flags indicate additional rows. A queue candidate page is bounded to 200 and no request holds a long-lived connection. Status disappearance/ETag change means refresh the relevant detail/history/notification/queue endpoints. Snapshot is **not** an ordered event log; brief intermediate transitions can be missed between polls. Durable ride timelines, delivery events and notification inbox remain authoritative. 
- Clients may use the returned poll_after_seconds (4 with active trip/order, 8 foreground dispatch/specialist roles, otherwise 15), never faster than one client loop; stop background polls when page hidden/offline, use jitter/backoff on transient failures, honor HTTP 429 Retry-After (1 second) and refresh after reconnection, avoid overlapping requests. Per-process in-memory token bucket is bounded to 2048 accounts (burst 12, refill 2 requests/second), not distributed abuse protection. CORS allows If-None-Match and exposes ETag/Retry-After only on configured origins.
- This is an optional efficient foreground polling contract, not WebSocket/SSE/background device push or emergency delivery. No external provider calls. Existing endpoints remain unchanged and clients may keep their current polling workflow.

