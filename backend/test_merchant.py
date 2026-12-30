"""Merchant account isolation, server pricing and actual courier handoff tests."""
from __future__ import annotations
import json
import pytest
from fastapi.testclient import TestClient
from main import create_app

P="/api/v1"; PASS="DemoPass123!"
PICKUP={"address":"Demo cafe private dispatch door","lat":32.7157,"lng":-117.1611}
DROP={"address":"Private customer apartment","lat":32.7331,"lng":-117.1447}

def login(c,email):
    r=c.post(P+"/auth/login",json={"email":email,"password":PASS})
    assert r.status_code==200,r.text
    return {"Authorization":"Bearer "+r.json()["access_token"]},r.json()["user"]

def post(c,path,h,data=None,status=200):
    r=c.post(P+path,json=data,headers=h)
    assert r.status_code==status,(path,r.status_code,r.text)
    return r.json()

def get(c,path,h,status=200):
    r=c.get(P+path,headers=h)
    assert r.status_code==status,(path,r.status_code,r.text)
    return r.json()

def patch(c,path,h,data,status=200):
    r=c.patch(P+path,json=data,headers=h)
    assert r.status_code==status,(path,r.status_code,r.text)
    return r.json()

@pytest.fixture
def svc(tmp_path,monkeypatch):
    for key in ("RIDE_ROUTING_URL","RIDE_MAPBOX_PUBLIC_TOKEN","RIDE_SERVICE_ZONES_JSON","RIDE_SERVICE_ZONES_FILE"):
        monkeypatch.delenv(key,raising=False)
    app=create_app(tmp_path/"commerce.db",demo=True)
    with TestClient(app) as c:
        u={role:login(c,email) for role,email in (("merchant","merchant@example.test"),
            ("rider","rider@example.test"),("courier","courier@example.test"),("admin","admin@example.test"),
            ("business","business@example.test"))}
        yield c,app,u

def catalog(c,h,name="Local Demo Cafe"):
    shop=post(c,"/merchant/stores",h,{"name":name,"pickup":PICKUP,"contact_phone":"+1-555-0120"},201)
    item=post(c,f"/merchant/stores/{shop['id']}/items",h,
              {"name":"Demo lunch","category":"Lunch","price_cents":1295,"weight_kg":.6},201)
    return shop,item

def create_order(c,h,store_id,item_id,qty=2):
    quote_data={"store_id":store_id,"items":[{"item_id":item_id,"quantity":qty}],"dropoff":DROP}
    quote=post(c,"/food/orders/quote",h,quote_data)
    data={**quote_data,"recipient_name":"Private Customer","recipient_phone":"+1-555-0103",
          "expected_total_cents":quote["total_cents"],"contactless":False}
    return post(c,"/food/orders",h,data,201),quote,data

def online(c,h):
    post(c,"/courier/availability",h,{"online":True,"vehicle_mode":"car"})
    post(c,"/courier/location",h,{"lat":32.716,"lng":-117.162})

def test_food_end_to_end_actual_courier_handoff(svc):
    c,app,u=svc; merchant,mu=u["merchant"]; rider,ru=u["rider"]; courier,cu=u["courier"]; admin,_=u["admin"]
    shop,item=catalog(c,merchant); sid=shop["id"]; iid=item["id"]
    discovered=next(x for x in get(c,"/commerce/stores",rider) if x["id"]==sid)
    assert "contact_phone" not in discovered and "owner_id" not in discovered
    menu=get(c,f"/commerce/stores/{sid}/menu",rider)[0]
    assert menu["price_cents"]==1295 and menu["currency"]==discovered["currency"]
    order,quote,data=create_order(c,{**rider,"Idempotency-Key":"food-one"},sid,iid)
    oid=order["id"]; pin=order["proof_code"]
    assert order["status"]=="placed" and order["subtotal_cents"]==2590
    assert order["total_cents"]==quote["total_cents"]==2590+quote["delivery_fee_cents"]
    assert menu["currency"]==quote["currency"]==order["currency"]
    assert order["payment_status"]=="not_processed" and len(pin)==6
    replay=post(c,"/food/orders",{**rider,"Idempotency-Key":"food-one"},data,201)
    assert replay["id"]==oid and replay["proof_code"] is None
    get(c,"/merchant/stores",rider,403)
    merchant_view=get(c,f"/merchant/orders/{oid}",merchant)
    assert merchant_view["recipient_name"] is None and merchant_view["recipient_phone"] is None
    assert merchant_view["dropoff"] is None and "proof_code" not in merchant_view
    post(c,f"/merchant/orders/{oid}/ready",merchant,status=409)
    assert post(c,f"/merchant/orders/{oid}/accept",merchant)["status"]=="accepted"
    patch(c,f"/merchant/stores/{sid}/items/{iid}",merchant,{"price_cents":1995})
    assert post(c,f"/merchant/orders/{oid}/prepare",merchant)["items"][0]["unit_price_cents"]==1295
    ready=post(c,f"/merchant/orders/{oid}/ready",merchant)
    did=ready["delivery_id"]
    assert ready["status"]=="ready" and ready["fulfillment_status"]=="ready" and did
    assert "proof_code" not in ready
    assert post(c,f"/merchant/orders/{oid}/ready",merchant)["delivery_id"]==did
    get(c,f"/deliveries/{did}",merchant,404)
    get(c,f"/deliveries/{did}",courier,404)
    online(c,courier)
    offer=next(x for x in get(c,"/courier/requests",courier) if x["id"]==did)
    assert offer["approximate_locations"] and offer["recipient_phone"] is None
    accept=post(c,f"/deliveries/{did}/accept",courier)
    assert accept["pickup"]["address"]==PICKUP["address"]
    assert accept["recipient_phone"]==data["recipient_phone"] and accept["sender_name"]==shop["name"]
    assert get(c,f"/food/orders/{oid}",rider)["fulfillment_status"]=="courier_assigned"
    post(c,f"/deliveries/{did}/pickup",courier)
    post(c,f"/food/orders/{oid}/cancel",rider,status=409)
    post(c,f"/merchant/orders/{oid}/cancel",merchant,status=409)
    post(c,f"/deliveries/{did}/in-transit",courier)
    assert get(c,f"/food/orders/{oid}",rider)["fulfillment_status"]=="in_transit"
    done=post(c,f"/deliveries/{did}/deliver",courier,{"proof_method":"pin","pin":pin})
    assert done["status"]=="delivered"
    assert get(c,f"/food/orders/{oid}",rider)["fulfillment_status"]=="delivered"
    earnings=get(c,"/merchant/earnings",merchant)
    assert earnings["gross_subtotal_cents"]==2590 and earnings["delivered_order_count"]==1
    admin_order=next(x for x in get(c,"/admin/food-orders",admin) if x["id"]==oid)
    assert admin_order["dropoff"] is None and admin_order["recipient_phone"] is None
    assert get(c,"/admin/commerce-dashboard",admin)["delivered_order_count"]==1
    with app.state.store.connect() as conn:
        row=conn.execute("SELECT proof_hash,proof_salt FROM food_orders WHERE id=?",(oid,)).fetchone()
        assert row["proof_hash"] is None and row["proof_salt"] is None

def test_merchant_scope_price_validation_and_cancellation(svc):
    c,_,u=svc; merchant,_=u["merchant"]; rider,_=u["rider"]; admin,_=u["admin"]; courier,_=u["courier"]
    shop,item=catalog(c,merchant); sid=shop["id"]; iid=item["id"]
    # Pending merchants cannot manage a store, even after login.
    r=c.post(P+"/auth/register",json={"email":"another-merchant@example.test","name":"Other Merchant",
            "password":PASS,"role":"merchant"})
    assert r.status_code==201,r.text
    other={"Authorization":"Bearer "+r.json()["access_token"]}; other_id=r.json()["user"]["id"]
    get(c,"/merchant/stores",other,403)
    post(c,f"/admin/users/{other_id}/approve",admin,{"approved":True})
    other,_=login(c,"another-merchant@example.test")
    assert get(c,"/merchant/stores",other)==[]
    get(c,f"/merchant/stores/{sid}/items",other,404)
    patch(c,f"/merchant/stores/{sid}/items/{iid}",other,{"price_cents":1},404)
    q={"store_id":sid,"items":[{"item_id":iid,"quantity":1}],"dropoff":DROP}
    data={**q,"recipient_name":"Customer","expected_total_cents":1}
    post(c,"/food/orders",rider,data,409)
    patch(c,f"/merchant/stores/{sid}/items/{iid}",merchant,{"available":False})
    post(c,"/food/orders/quote",rider,q,409)
    patch(c,f"/merchant/stores/{sid}/items/{iid}",merchant,{"available":True})
    order,_,_=create_order(c,rider,sid,iid)
    oid=order["id"]
    get(c,f"/merchant/orders/{oid}",other,404)
    post(c,f"/merchant/orders/{oid}/accept",other,status=404)
    post(c,f"/merchant/orders/{oid}/accept",merchant)
    post(c,f"/merchant/orders/{oid}/prepare",merchant)
    ready=post(c,f"/merchant/orders/{oid}/ready",merchant);did=ready["delivery_id"]
    online(c,courier)
    post(c,f"/deliveries/{did}/accept",courier)
    cancelled=post(c,f"/food/orders/{oid}/cancel",rider,{"reason":"Cancelled before pickup"})
    assert cancelled["status"]=="cancelled" and cancelled["delivery_status"]=="cancelled"
    assert get(c,f"/deliveries/{did}",courier)["status"]=="cancelled"
    post(c,f"/merchant/orders/{oid}/ready",merchant,status=409)
    patch(c,f"/merchant/stores/{sid}",merchant,{"open":False})
    get(c,f"/commerce/stores/{sid}/menu",rider,404)

def test_business_order_and_pin_rotation(svc):
    c,_,u=svc; merchant,_=u["merchant"]; business,_=u["business"]; courier,_=u["courier"]
    shop,item=catalog(c,merchant)
    order,_,_=create_order(c,business,shop["id"],item["id"])
    oid=order["id"]
    rotated=post(c,f"/food/orders/{oid}/proof-code",business)
    assert len(rotated["proof_code"])==6
    post(c,f"/food/orders/{oid}/proof-code",merchant,status=403)
    post(c,f"/merchant/orders/{oid}/accept",merchant)
    post(c,f"/merchant/orders/{oid}/prepare",merchant)
    did=post(c,f"/merchant/orders/{oid}/ready",merchant)["delivery_id"]
    rotated=post(c,f"/food/orders/{oid}/proof-code",business)
    assert rotated["delivery_id"]==did
    online(c,courier);post(c,f"/deliveries/{did}/accept",courier)
    post(c,f"/deliveries/{did}/pickup",courier);post(c,f"/deliveries/{did}/in-transit",courier)
    assert post(c,f"/deliveries/{did}/deliver",courier,
                {"proof_method":"pin","pin":rotated["proof_code"]})["status"]=="delivered"


