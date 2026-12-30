"""Phase 3 role separation, live local staff operations, and migration tests."""
from __future__ import annotations
import sqlite3
from fastapi.testclient import TestClient
from main import create_app
from storage import uid,now,hash_password,token_digest
from test_core import P,REQUEST,PASS,login,post,get,reg

def test_staff_provisioning_and_scope(tmp_path):
    app=create_app(tmp_path/"staff.db",demo=True)
    with TestClient(app) as c:
        admin,_=login(c,"admin@example.test"); rider,_=login(c,"rider@example.test")
        dispatcher,_=login(c,"dispatcher@example.test"); support,_=login(c,"support@example.test"); finance,_=login(c,"finance@example.test")
        assert len(get(c,"/admin/staff",admin))==3
        for h in (dispatcher,support,finance,rider):
            assert c.get(P+"/admin/staff",headers=h).status_code==403
            assert c.get(P+"/admin/users",headers=h).status_code==403
        assert c.get(P+"/dispatch/dashboard",headers=dispatcher).status_code==200
        assert c.get(P+"/support-agent/cases",headers=support).status_code==200
        assert c.get(P+"/finance/dashboard",headers=finance).status_code==200
        for h in (support,finance,rider): assert c.get(P+"/dispatch/queue",headers=h).status_code==403
        for h in (dispatcher,finance,rider): assert c.get(P+"/support-agent/cases",headers=h).status_code==403
        for h in (dispatcher,support,rider): assert c.get(P+"/finance/reconciliation",headers=h).status_code==403
        assert c.get(P+"/payments/reconciliation",headers=finance).status_code==403
        # Staff have no access to consumer/admin privileges.
        for role in ("dispatcher","support_agent","financial_operator","business_manager","business_member"):
            assert c.post(P+"/auth/register",json={"name":role,"email":role+"@example.test","password":PASS,"role":role}).status_code==422
        payload={"name":"Provisioned Dispatcher","email":"operator-new@example.test","role":"dispatcher","password":"LongerStaffPass123!"}
        new=post(c,"/admin/staff",admin,payload,201)
        assert new["role"]=="dispatcher" and new["approved"]
        assert "password_hash" not in new
        assert c.post(P+"/admin/staff",headers=admin,json=payload).status_code==409
        staff,_=login(c,payload["email"],payload["password"])
        assert c.get(P+"/dispatch/dashboard",headers=staff).status_code==200
        changed=c.patch(P+f"/admin/staff/{new['id']}",headers=admin,json={"role":"support_agent"})
        assert changed.status_code==200 and changed.json()["role"]=="support_agent"
        assert c.get(P+"/me",headers=staff).status_code==401
        staff,_=login(c,payload["email"],payload["password"])
        assert c.get(P+"/dispatch/dashboard",headers=staff).status_code==403
        assert c.get(P+"/support-agent/cases",headers=staff).status_code==200
        revoked=c.patch(P+f"/admin/staff/{new['id']}",headers=admin,json={"approved":False})
        assert revoked.status_code==200 and not revoked.json()["approved"]
        assert c.get(P+"/me",headers=staff).status_code==401
        staff,_=login(c,payload["email"],payload["password"])
        assert c.get(P+"/support-agent/cases",headers=staff).status_code==403
        assert c.patch(P+f"/admin/staff/{new['id']}",headers=admin,json={"role":"admin"}).status_code==422
        # Courier/merchant are separate approved capability roles; no rider/driver-only role escalation.
        courier,cu=login(c,"courier@example.test"); merchant,mu=login(c,"merchant@example.test")
        assert cu["role"]=="courier" and mu["role"]=="merchant"
        assert c.get(P+"/driver/profile",headers=courier).status_code==403
        assert c.post(P+"/rides",headers=merchant,json=REQUEST).status_code==403

def test_dispatch_support_and_finance_workflows(tmp_path):
    app=create_app(tmp_path/"operations.db",demo=True)
    with TestClient(app) as c:
        rider,ru=login(c,"rider@example.test"); driver,du=login(c,"driver@example.test")
        dispatcher,op=login(c,"dispatcher@example.test"); support,su=login(c,"support@example.test")
        finance,fu=login(c,"finance@example.test"); admin,_=login(c,"admin@example.test")
        ride=post(c,"/rides",rider,REQUEST,201); rid=ride["id"]
        assert get(c,"/dispatch/queue",dispatcher)[0]["id"]==rid
        assert get(c,"/dispatch/dashboard",dispatcher)["requested_count"]==1
        assert "ride_requested" in {n["type"] for n in get(c,"/notifications",dispatcher)["items"]}
        assert c.post(P+f"/dispatch/rides/{rid}/assign",headers=dispatcher,json={"driver_id":du["id"]}).status_code==409
        post(c,"/driver/availability",driver,{"online":True})
        assert get(c,"/dispatch/drivers",dispatcher)[0]["available_for_dispatch"]
        assert c.post(P+f"/dispatch/rides/{rid}/assign",headers=support,json={"driver_id":du["id"]}).status_code==403
        assigned=post(c,f"/dispatch/rides/{rid}/assign",dispatcher,{"driver_id":du["id"]})
        assert assigned["status"]=="accepted" and assigned["driver_id"]==du["id"]
        assert get(c,f"/rides/{rid}",rider)["vehicle"]["plate"]=="DEMO001"
        assert not get(c,"/dispatch/queue",dispatcher)
        assert get(c,"/dispatch/rides",dispatcher)[0]["id"]==rid
        assert get(c,"/dispatch/drivers",dispatcher)[0]["active_ride_id"]==rid
        assert get(c,f"/rides/{rid}/events",rider)[-1]["actor_id"]==op["id"]
        # Support cases contain private content only for support/admin role.
        ticket=post(c,"/support",rider,{"subject":"Trip issue","message":"Private case content","ride_id":rid,"category":"trip"},201)
        tid=ticket["id"]
        assert get(c,"/support-agent/dashboard",support)["open_count"]==1
        assert get(c,"/support-agent/cases",support)[0]["id"]==tid
        assert "support_received" in {n["type"] for n in get(c,"/notifications",support)["items"]}
        note=post(c,f"/support-agent/cases/{tid}/notes",support,{"text":"Internal confidential note"},201)
        assert note["author_id"]==su["id"]
        assert get(c,f"/support-agent/cases/{tid}",support)["notes"][0]["id"]==note["id"]
        assert get(c,f"/support-agent/cases/{tid}",admin)["note_count"]==1
        assert c.get(P+f"/support-agent/cases/{tid}",headers=rider).status_code==403
        assert "Internal confidential note" not in str(get(c,"/support",rider))
        changed=c.patch(P+f"/support-agent/cases/{tid}",headers=support,json={"status":"resolved","response":"Customer-facing response"})
        assert changed.status_code==200 and changed.json()["status"]=="resolved"
        assert get(c,"/support",rider)[0]["response"]=="Customer-facing response"
        post(c,f"/rides/{rid}/arrive",driver)
        post(c,f"/rides/{rid}/start",driver)
        assert c.post(P+f"/dispatch/rides/{rid}/cancel",headers=dispatcher,json={"reason":"inside ride"}).status_code==409
        done=post(c,f"/rides/{rid}/complete",driver)
        ledger=get(c,"/finance/payout-ledger",finance)
        assert ledger["settled"] is False and ledger["items"][0]["fare_cents"]==done["fare_cents"]
        assert ledger["items"][0]["payment_status"]=="not_created"
        assert ledger["items"][0]["driver_earnings_cents"]+ledger["items"][0]["fleet_share_cents"]==done["fare_cents"]
        intent_resp=c.post(P+"/payments/intents",headers={**rider,"Idempotency-Key":"staff-test-create"},json={"ride_id":rid})
        assert intent_resp.status_code==201,intent_resp.text
        intent=intent_resp.json()
        paid=c.post(P+f"/payments/intents/{intent['id']}/capture",headers={**rider,"Idempotency-Key":"staff-test-capture"})
        assert paid.status_code==200,paid.text
        assert get(c,"/finance/payment-ledger",finance)[0]["status"]=="captured"
        ledger=get(c,"/finance/payout-ledger",finance)
        assert ledger["totals"]["captured_cents"]==done["fare_cents"]
        assert ledger["items"][0]["settled"] is False
        assert get(c,"/finance/reconciliation",finance)["settled"] is False
        assert get(c,"/finance/dashboard",finance)["completed_ride_count"]==1
        assert c.post(P+f"/payments/intents/{intent['id']}/refund",headers={**finance,"Idempotency-Key":"staff-test-refund"},json={}).status_code==403
        # Manual dispatch cancel on a before-start ride preserves history.
        rid2=post(c,"/rides",rider,REQUEST,201)["id"]
        assert post(c,f"/dispatch/rides/{rid2}/cancel",dispatcher,{"reason":"Operator cancelled before start"})["status"]=="cancelled"

def test_real_role_migration_preserves_existing_users_sessions_and_fleet(tmp_path):
    db=tmp_path/"old.db"
    uid0=uid();token="x"*40
    with sqlite3.connect(db) as conn:
        conn.execute("""CREATE TABLE users(
          id TEXT PRIMARY KEY,name TEXT NOT NULL,email TEXT NOT NULL COLLATE NOCASE UNIQUE,phone TEXT,
          role TEXT NOT NULL CHECK(role IN ('rider','driver','admin','fleet_owner')),
          password_hash TEXT NOT NULL,approved INTEGER NOT NULL DEFAULT 0 CHECK(approved IN (0,1)),created_at TEXT NOT NULL
        )""")
        conn.execute("""CREATE TABLE sessions(token_hash TEXT PRIMARY KEY,user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,expires_at INTEGER NOT NULL,created_at TEXT NOT NULL)""")
        conn.execute("INSERT INTO users VALUES(?,?,?,?,?,?,?,?)",(uid0,"Existing Admin","existing@sample.test",None,"admin",hash_password(PASS),1,now()))
        conn.execute("INSERT INTO sessions VALUES(?,?,?,?)",(token_digest(token),uid0,9999999999,now()))
    app=create_app(db,demo=False)
    with TestClient(app) as c:
        headers={"Authorization":"Bearer "+token}
        assert get(c,"/me",headers)["id"]==uid0
        assert get(c,"/admin/staff",headers)==[]
        created=post(c,"/admin/staff",headers,{"name":"New Dispatcher","email":"new@sample.test","password":"StrongStaffPass123!","role":"dispatcher"},201)
        assert created["role"]=="dispatcher"
        assert c.post(P+"/auth/login",json={"email":"dispatcher@example.test","password":PASS}).status_code==401
    with app.state.store.connect() as conn:
        assert conn.execute("PRAGMA foreign_key_check").fetchall()==[]
        assert conn.execute("SELECT COUNT(*) FROM users").fetchone()[0]==2
        assert conn.execute("SELECT user_id FROM sessions WHERE token_hash=?",(token_digest(token),)).fetchone()[0]==uid0



def test_finance_distinguishes_internal_business_trip_from_consumer_capture(tmp_path):
    app=create_app(tmp_path/"business-finance.db",demo=True)
    with TestClient(app) as c:
        employee,_=login(c,"employee@example.test"); driver,_=login(c,"driver@example.test"); finance,_=login(c,"finance@example.test")
        assert c.post(P+"/rides",headers=employee,json=REQUEST).status_code==403
        booked=post(c,"/business/rides",employee,{**REQUEST,"cost_center":"TEST","purpose":"Internal transport"},201)
        rid=booked["ride_id"]
        post(c,"/driver/availability",driver,{"online":True})
        post(c,f"/rides/{rid}/accept",driver)
        post(c,f"/rides/{rid}/arrive",driver)
        post(c,f"/rides/{rid}/start",driver)
        done=post(c,f"/rides/{rid}/complete",driver)
        ledger=get(c,"/finance/payout-ledger",finance)
        item=ledger["items"][0]
        assert item["ride_id"]==rid and item["payment_status"]=="business_internal"
        assert item["business_billed_cents"]==done["fare_cents"]
        assert item["captured_cents"]==item["net_captured_cents"]==0
        assert ledger["totals"]["business_billed_cents"]==done["fare_cents"]
        rejected=c.post(P+"/payments/intents",headers={**employee,"Idempotency-Key":"business-no-consumer-capture"},json={"ride_id":rid})
        assert rejected.status_code==403,rejected.text
        admin,_=login(c,"admin@example.test")
        rejected_admin=c.post(P+"/payments/intents",headers={**admin,"Idempotency-Key":"business-admin-no-consumer-capture"},json={"ride_id":rid})
        assert rejected_admin.status_code==409,rejected_admin.text
        reconciliation=get(c,"/finance/reconciliation",finance)
        currency=[x for x in reconciliation["currencies"] if x["currency"]==done["currency"]][0]
        assert currency["business_billed_cents"]==done["fare_cents"] and currency["business_billed_count"]==1
        assert currency["missing_capture_cents"]==0

def test_role_upgrade_preserves_existing_dependent_rows(tmp_path):
    from storage import SCHEMA
    db=tmp_path/"prior-platform.db"
    old="('rider','driver','admin','fleet_owner')"
    new="('rider','driver','admin','fleet_owner','dispatcher','support_agent','financial_operator','courier','merchant','business_manager','business_member')"
    assert new in SCHEMA
    rider,driver,owner,fleet,vehicle,ride,ticket,notification=(uid() for _ in range(8))
    password=hash_password(PASS);ts=now()
    with sqlite3.connect(db) as conn:
        conn.execute("PRAGMA foreign_keys=ON")
        conn.executescript(SCHEMA.replace(new,old))
        for id,name,email,role in ((rider,"Existing Rider","prior-rider@sample.test","rider"),(driver,"Existing Driver","prior-driver@sample.test","driver"),(owner,"Existing Owner","prior-owner@sample.test","fleet_owner")):
            conn.execute("INSERT INTO users(id,name,email,role,password_hash,approved,created_at) VALUES(?,?,?,?,?,1,?)",(id,name,email,role,password,ts))
        conn.execute("INSERT INTO fleets(id,name,owner_id,created_at) VALUES(?,?,?,?)",(fleet,"Existing Fleet",owner,ts))
        conn.execute("INSERT INTO drivers(user_id,fleet_id) VALUES(?,?)",(driver,fleet))
        conn.execute("INSERT INTO vehicles(id,fleet_id,make,model,year,plate,vehicle_type,capacity,driver_id,created_at) VALUES(?,?,?,?,?,?,?,?,?,?)",(vehicle,fleet,"Toyota","Prius",2023,"OLD1","standard",4,driver,ts))
        conn.execute("""INSERT INTO rides(id,rider_id,driver_id,fleet_id,vehicle_id,status,pickup_address,pickup_lat,pickup_lng,dropoff_address,dropoff_lat,dropoff_lng,vehicle_type,distance_km,duration_min,fare_cents,currency,created_at,updated_at)
            VALUES(?,?,?,?,?,'accepted',?,?,?,?,?,?,?,?,?,?,?,?,?)""",(ride,rider,driver,fleet,vehicle,"Pickup",32.7,-117.1,"Dropoff",32.72,-117.1,"standard",2.5,8,900,"USD",ts,ts))
        conn.execute("INSERT INTO ride_events VALUES(?,?,?,?,?)",(uid(),ride,driver,"accepted",ts))
        conn.execute("INSERT INTO support VALUES(?,?,?,?,?,?,?,?,?,?)",(ticket,rider,ride,"Issue","Message","trip","open",None,ts,ts))
        conn.execute("INSERT INTO notifications VALUES(?,?,?,?,?,?,?,?,?,?)",(notification,rider,"ride_accepted","Ride accepted","Accepted",ride,ticket,ts,None,"prior-event"))
    app=create_app(db,demo=False)
    with TestClient(app) as c:
        h,_=login(c,"prior-rider@sample.test")
        assert get(c,f"/rides/{ride}",h)["vehicle"]["plate"]=="OLD1"
        assert get(c,"/support",h)[0]["id"]==ticket
        assert get(c,"/notifications",h)["items"][0]["id"]==notification
    with app.state.store.connect() as conn:
        assert conn.execute("PRAGMA foreign_key_check").fetchall()==[]
        assert conn.execute("SELECT COUNT(*) FROM users").fetchone()[0]==3





def test_delivery_finance_separate_ledger_and_active_suspension_guard(tmp_path):
    from test_delivery import ORDER
    app=create_app(tmp_path/"delivery-finance.db",demo=True)
    with TestClient(app) as c:
        rider,ru=login(c,"rider@example.test"); courier,cu=login(c,"courier@example.test")
        admin,_=login(c,"admin@example.test"); finance,_=login(c,"finance@example.test")
        order=post(c,"/deliveries",rider,{**ORDER,"contactless":True},201)
        id=order["id"]
        assert c.post(P+f"/admin/users/{ru['id']}/approve",headers=admin,json={"approved":False}).status_code==409
        post(c,"/courier/availability",courier,{"online":True,"vehicle_mode":"car"})
        post(c,"/courier/location",courier,{"lat":32.716,"lng":-117.162})
        post(c,f"/deliveries/{id}/accept",courier)
        assert c.post(P+f"/admin/users/{cu['id']}/approve",headers=admin,json={"approved":False}).status_code==409
        post(c,f"/deliveries/{id}/pickup",courier)
        post(c,f"/deliveries/{id}/in-transit",courier)
        delivered=post(c,f"/deliveries/{id}/complete",courier,{"proof_method":"contactless"})
        assert c.get(P+"/finance/delivery-ledger",headers=rider).status_code==403
        ledger=get(c,"/finance/delivery-ledger",finance)
        assert ledger["delivered_count"]==1 and ledger["settled"] is False
        item=ledger["items"][0]
        assert item["delivery_id"]==id and item["payment_status"]=="not_processed"
        assert item["fare_cents"]==delivered["fare_cents"]
        assert item["courier_earnings_cents"]+item["platform_share_cents"]==item["fare_cents"]
        assert "Private pickup 123" not in str(ledger)
        assert get(c,"/finance/dashboard",finance)["deliveries"]["delivered_count"]==1
        assert get(c,"/finance/payout-ledger",finance)["completed_ride_count"]==0
        disabled=post(c,f"/admin/users/{cu['id']}/approve",admin,{"approved":False})
        assert disabled["approved"] is False
        assert c.get(P+"/me",headers=courier).status_code==401



def test_merchant_finance_ledger_exposes_overlap_without_private_order_details(tmp_path):
    app=create_app(tmp_path/"merchant-finance.db",demo=True)
    with TestClient(app) as c:
        rider,ru=login(c,"rider@example.test"); courier,cu=login(c,"courier@example.test")
        merchant,mu=login(c,"merchant@example.test"); admin,_=login(c,"admin@example.test"); finance,_=login(c,"finance@example.test")
        store=get(c,"/commerce/stores",rider)[0]
        item=get(c,f"/commerce/stores/{store['id']}/menu",rider)[0]
        payload={"store_id":store["id"],"items":[{"item_id":item["id"],"quantity":1}],
                 "dropoff":{"address":"Private Delivery Address","lat":32.7341,"lng":-117.1447},
                 "recipient_name":"Private Recipient","recipient_phone":"+15550100","contactless":True}
        order=post(c,"/food/orders",rider,payload,201);oid=order["id"]
        assert c.post(P+f"/admin/users/{mu['id']}/approve",headers=admin,json={"approved":False}).status_code==409
        assert c.post(P+f"/admin/users/{ru['id']}/approve",headers=admin,json={"approved":False}).status_code==409
        post(c,f"/merchant/orders/{oid}/accept",merchant)
        post(c,f"/merchant/orders/{oid}/prepare",merchant)
        ready=post(c,f"/merchant/orders/{oid}/ready",merchant)
        delivery_id=ready["delivery_id"]
        post(c,"/courier/availability",courier,{"online":True,"vehicle_mode":"car"})
        post(c,"/courier/location",courier,{"lat":32.716,"lng":-117.162})
        post(c,f"/deliveries/{delivery_id}/accept",courier)
        post(c,f"/deliveries/{delivery_id}/pickup",courier)
        post(c,f"/deliveries/{delivery_id}/in-transit",courier)
        post(c,f"/deliveries/{delivery_id}/complete",courier,{"proof_method":"contactless"})
        assert c.get(P+"/finance/merchant-ledger",headers=merchant).status_code==403
        ledger=get(c,"/finance/merchant-ledger",finance)
        assert ledger["delivered_count"]==1 and ledger["delivery_fee_already_in_delivery_ledger"] and not ledger["settled"]
        row=ledger["items"][0]
        assert row["order_id"]==oid and row["total_cents"]==row["subtotal_cents"]+row["delivery_fee_cents"]
        assert "Private Delivery Address" not in str(ledger) and "Private Recipient" not in str(ledger)
        delivery=get(c,"/finance/delivery-ledger",finance)
        assert delivery["items"][0]["delivery_id"]==delivery_id
        assert delivery["totals"]["fare_cents"]==row["delivery_fee_cents"]
        assert get(c,"/finance/dashboard",finance)["merchant_orders"]["delivered_count"]==1

