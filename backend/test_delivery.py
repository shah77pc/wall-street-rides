"""Delivery integration/privacy tests through the actual RidePlatform ASGI app."""
from __future__ import annotations
import concurrent.futures
import json
import sqlite3
import re

import pytest
from fastapi.testclient import TestClient
from main import create_app

P="/api/v1"
PASS="DemoPass123!"
QUOTE={"pickup":{"address":"Private pickup 123","lat":32.7157,"lng":-117.1611},
       "dropoff":{"address":"Private dropoff 456","lat":32.7331,"lng":-117.1447},
       "package_size":"small","weight_kg":2}
ORDER={**QUOTE,"recipient_name":"Recipient Private","recipient_phone":"+1-555-0102",
       "sender_name":"Sender Private","sender_phone":"+1-555-0101","package_note":"Fragile demo parcel",
       "contactless":False}

def login(c,email):
    r=c.post(P+"/auth/login",json={"email":email,"password":PASS})
    assert r.status_code==200,r.text
    return {"Authorization":"Bearer "+r.json()["access_token"]},r.json()["user"]

def post(c,path,h,data=None,status=200):
    r=c.post(P+path,headers=h,json=data)
    assert r.status_code==status,(path,r.status_code,r.text)
    return r.json() if r.content else None

def get(c,path,h,status=200):
    r=c.get(P+path,headers=h)
    assert r.status_code==status,(path,r.status_code,r.text)
    return r.json()

@pytest.fixture
def svc(tmp_path,monkeypatch):
    for key in ("RIDE_ROUTING_URL","RIDE_MAPBOX_PUBLIC_TOKEN","RIDE_SERVICE_ZONES_JSON","RIDE_SERVICE_ZONES_FILE"):
        monkeypatch.delenv(key,raising=False)
    app=create_app(tmp_path/"deliveries.db",demo=True)
    with TestClient(app) as c:
        yield c,app

@pytest.fixture
def users(svc):
    c,_=svc
    return {role:login(c,email) for role,email in (
        ("rider","rider@example.test"),("courier","courier@example.test"),
        ("admin","admin@example.test"),("merchant","merchant@example.test"),
        ("business","business@example.test"),("driver","driver@example.test"),
    )}

def online(c,h,mode="car"):
    p=post(c,"/courier/availability",h,{"online":True,"vehicle_mode":mode})
    assert p["online"] and p["vehicle_mode"]==mode
    post(c,"/courier/location",h,{"lat":32.716,"lng":-117.162})

def create(c,h,order=None):
    return post(c,"/deliveries",h,order or ORDER,201)

def approve_new_courier(c,admin):
    r=c.post(P+"/auth/register",json={"email":"another-courier@example.test","name":"Other Courier",
             "password":PASS,"role":"courier"})
    assert r.status_code==201,r.text
    u=r.json()["user"]
    pending={"Authorization":"Bearer "+r.json()["access_token"]}
    get(c,"/courier/profile",pending,403)
    post(c,f"/admin/users/{u['id']}/approve",admin,{"approved":True})
    return login(c,"another-courier@example.test")

def test_delivery_end_to_end_privacy_pin_earnings(svc,users):
    c,app=svc
    rider,ru=users["rider"]; courier,cu=users["courier"]; admin,_=users["admin"]
    merchant,_=users["merchant"]; driver,_=users["driver"]
    quote=post(c,"/deliveries/quote",rider,QUOTE)
    assert quote["fare_cents"]>=795 and quote["courier_earnings_cents"]<quote["fare_cents"]
    assert quote["route_source"]=="local_estimate"
    record=create(c,{**rider,"Idempotency-Key":"local-delivery-quote"},
        {**ORDER,"quote_id":quote["quote_id"]})
    id=record["id"]; code=record["proof_code"]
    assert record["status"]=="requested" and re.fullmatch(r"[0-9]{6}",code)
    assert record["fare_cents"]==quote["fare_cents"] and record["payment_status"]=="not_processed"
    replay=create(c,{**rider,"Idempotency-Key":"local-delivery-quote"},
        {**ORDER,"quote_id":quote["quote_id"]})
    assert replay["id"]==id and replay["proof_code"] is None and replay["replayed"]
    get(c,f"/deliveries/{id}",merchant,404)
    get(c,f"/deliveries/{id}",courier,404)
    assert get(c,"/courier/requests",courier)==[]
    post(c,"/courier/location",courier,{"lat":32.716,"lng":-117.162},409)
    get(c,"/courier/profile",driver,403)
    online(c,courier)
    notices=get(c,'/notifications',courier)['items']
    offers=[n for n in notices if n['type']=='delivery_offer']
    assert len(offers)==1 and 'Private' not in json.dumps(offers)
    post(c,'/courier/location',courier,{'lat':32.716,'lng':-117.162})
    assert len([n for n in get(c,'/notifications',courier)['items'] if n['type']=='delivery_offer'])==1
    offer=get(c,"/courier/requests",courier)[0]
    assert offer["id"]==id and offer["approximate_locations"]
    encoded=json.dumps(offer)
    for secret in ("Private pickup 123","Private dropoff 456","Recipient Private",
                   "+1-555-0102","Sender Private","Fragile demo parcel",code):
        # The PIN could theoretically appear as a substring of unrelated UUID; it is never a field.
        if secret!=code: assert secret not in encoded
    assert "proof_code" not in offer and offer["recipient_name"] is None
    assert offer["pickup"]["lat"]==round(QUOTE["pickup"]["lat"],2)
    accepted=post(c,f"/deliveries/{id}/accept",courier)
    assert accepted["status"]=="accepted" and accepted["courier_id"]==cu["id"]
    assert accepted["recipient_name"]=="Recipient Private" and accepted["recipient_phone"]==ORDER["recipient_phone"]
    assert accepted["pickup"]["address"]==QUOTE["pickup"]["address"] and "proof_code" not in accepted
    assert get(c,f"/deliveries/{id}/tracking",rider)["courier_location"]["lat"]==32.716
    admin_view=get(c,"/admin/deliveries",admin)[0]
    assert admin_view["recipient_name"] is None and admin_view["courier_location"] is None
    assert admin_view["approximate_locations"]
    post(c,f"/deliveries/{id}/in-transit",courier,status=409)
    post(c,"/courier/availability",courier,{"online":False},409)
    assert post(c,f"/deliveries/{id}/pickup",courier)["status"]=="picked_up"
    post(c,f"/deliveries/{id}/cancel",rider,{"reason":"After pickup"},409)
    assert post(c,f"/deliveries/{id}/start",courier)["status"]=="in_transit"
    post(c,f"/deliveries/{id}/deliver",courier,{"proof_method":"contactless"},409)
    wrong="000000" if code!="000000" else "111111"
    for _ in range(4):
        post(c,f"/deliveries/{id}/deliver",courier,{"proof_method":"pin","pin":wrong},400)
    post(c,f"/deliveries/{id}/deliver",courier,{"proof_method":"pin","pin":wrong},409)
    post(c,f"/deliveries/{id}/deliver",courier,{"proof_method":"pin","pin":code},409)
    get(c,f"/deliveries/{id}",merchant,404)
    post(c,f"/deliveries/{id}/proof-code",courier,status=403)
    code=post(c,f"/deliveries/{id}/proof-code",rider)["proof_code"]
    done=post(c,f"/deliveries/{id}/deliver",courier,{"proof_method":"pin","pin":code})
    assert done["status"]=="delivered" and done["delivery_proof"]["recipient_pin_verified"]
    assert done["recipient_name"] is None and done["sender_phone"] is None
    assert done["approximate_locations"] and done["courier_location"] is None
    assert get(c,f"/deliveries/{id}",rider)["courier_location"] is None
    assert [e["status"] for e in get(c,f"/deliveries/{id}/events",rider)]==[
        "requested","accepted","picked_up","in_transit","delivered"]
    assert get(c,"/courier/earnings",courier)["total_cents"]==record["courier_earnings_cents"]
    assert get(c,f"/deliveries/{id}/receipt",rider)["payment_status"]=="not_processed"
    assert get(c,"/admin/delivery-dashboard",admin)["status_counts"]["delivered"]==1
    with app.state.store.connect() as conn:
        stored=conn.execute("SELECT proof_hash,proof_salt,proof_attempts FROM delivery_jobs WHERE id=?",(id,)).fetchone()
        assert stored["proof_hash"] is None and stored["proof_salt"] is None and stored["proof_attempts"]==0
    off=post(c,"/courier/availability",courier,{"online":False})
    assert off["location"] is None and not off["online"]

def test_contactless_declines_modes_and_issues(svc,users):
    c,_=svc; merchant,_=users["merchant"]; rider,_=users["rider"]; courier,_=users["courier"]; admin,_=users["admin"]
    medium={**ORDER,"package_size":"medium","weight_kg":10,"contactless":True}
    job=create(c,merchant,medium); id=job["id"]
    online(c,courier,"bike")
    assert get(c,"/courier/requests",courier)==[]
    post(c,f"/deliveries/{id}/accept",courier,status=409)
    online(c,courier,"car")
    assert id in [x["id"] for x in get(c,"/courier/requests",courier)]
    post(c,f"/deliveries/{id}/decline",courier)
    assert id not in [x["id"] for x in get(c,"/courier/requests",courier)]
    post(c,f"/deliveries/{id}/accept",courier,status=409)
    cancelled=post(c,f"/deliveries/{id}/cancel",merchant,{"reason":"Cancelled before pickup"})
    assert cancelled["status"]=="cancelled"
    other=create(c,rider,{**ORDER,"contactless":True})
    id=other["id"]
    post(c,f"/deliveries/{id}/accept",courier)
    post(c,f"/deliveries/{id}/pickup",courier)
    issue=post(c,f"/deliveries/{id}/issues",courier,{"category":"recipient_unavailable","note":"Private operational note"},201)
    assert get(c,f"/deliveries/{id}/issues",rider)[0]["note"] is None
    assert get(c,"/admin/delivery-issues",admin)[0]["note"]=="Private operational note"
    r=c.patch(P+f"/admin/delivery-issues/{issue['id']}",headers=admin,json={"status":"resolved"})
    assert r.status_code==200 and r.json()["status"]=="resolved"
    post(c,f"/deliveries/{id}/in-transit",courier)
    done=post(c,f"/deliveries/{id}/complete",courier,{"proof_method":"contactless"})
    assert done["delivery_proof"]["method"]=="contactless" and not done["delivery_proof"]["recipient_pin_verified"]

def test_quote_binding_validations_and_business_sender(svc,users):
    c,app=svc; rider,_=users["rider"]; merchant,_=users["merchant"]; business,_=users["business"]; driver,_=users["driver"]
    quote=post(c,"/deliveries/quote",rider,QUOTE)
    post(c,"/deliveries",merchant,{**ORDER,"quote_id":quote["quote_id"]},404)
    post(c,"/deliveries",rider,{**ORDER,"quote_id":quote["quote_id"],"weight_kg":3},409)
    post(c,"/deliveries/quote",rider,{**QUOTE,"weight_kg":12},422)
    post(c,"/deliveries/quote",driver,QUOTE,403)
    with app.state.store.connect(write=True) as conn:
        conn.execute("UPDATE delivery_quotes SET expires_epoch=0 WHERE id=?",(quote["quote_id"],))
    post(c,"/deliveries",rider,{**ORDER,"quote_id":quote["quote_id"]},409)
    job=create(c,business)
    assert job["sender_id"]==users["business"][1]["id"]
    get(c,f"/deliveries/{job['id']}",rider,404)
    first=create(c,{**rider,"Idempotency-Key":"same-key"})
    post(c,"/deliveries",{**rider,"Idempotency-Key":"same-key"},{**ORDER,"recipient_name":"Changed"},409)
    post(c,f"/deliveries/{first['id']}/cancel",rider)

def test_accept_race_and_one_active_courier(svc,users):
    c,_=svc; rider,_=users["rider"]; courier,cu=users["courier"]; admin,_=users["admin"]
    other,ou=approve_new_courier(c,admin)
    online(c,courier);online(c,other)
    job=create(c,rider); id=job["id"]
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        outcomes=list(pool.map(lambda h:c.post(P+f"/deliveries/{id}/accept",headers=h),[courier,other]))
    assert sorted(r.status_code for r in outcomes)==[200,409]
    winner=courier if outcomes[0].status_code==200 else other
    loser=other if winner is courier else courier
    get(c,f"/deliveries/{id}",loser,404)
    second=create(c,rider); second_id=second["id"]
    assert get(c,"/courier/requests",winner)==[]
    post(c,f"/deliveries/{second_id}/accept",winner,status=409)
    assert post(c,f"/deliveries/{second_id}/accept",loser)["status"]=="accepted"

def test_authoritative_delivery_service_zones(tmp_path,monkeypatch):
    for key in ("RIDE_ROUTING_URL","RIDE_MAPBOX_PUBLIC_TOKEN","RIDE_SERVICE_ZONES_FILE"):
        monkeypatch.delenv(key,raising=False)
    policy={"enabled":True,"areas":[{"type":"circle","id":"tiny","name":"Tiny Zone",
             "center":{"latitude":32.7157,"longitude":-117.1611},"radiusMeters":400}]}
    monkeypatch.setenv("RIDE_SERVICE_ZONES_JSON",json.dumps(policy))
    app=create_app(tmp_path/"zones.db",demo=True)
    with TestClient(app) as c:
        rider,_=login(c,"rider@example.test")
        post(c,"/deliveries/quote",rider,QUOTE,422)
        post(c,"/deliveries",rider,ORDER,422)
        inside={**QUOTE,"dropoff":{"address":"In zone","lat":32.716,"lng":-117.1615}}
        assert post(c,"/deliveries/quote",rider,inside)["fare_cents"]>=795


