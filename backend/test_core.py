"""Backend contract and authorization tests using isolated SQLite databases."""
from __future__ import annotations

import concurrent.futures
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from main import create_app

P="/api/v1"
PASS="DemoPass123!"
REQUEST={"pickup":{"address":"Downtown","lat":32.7157,"lng":-117.1611},
         "dropoff":{"address":"Balboa Park","lat":32.7341,"lng":-117.1447},
         "vehicle_type":"standard"}

def login(c,email,password=PASS):
    r=c.post(P+"/auth/login",json={"email":email,"password":password})
    assert r.status_code==200,r.text
    return {"Authorization":"Bearer "+r.json()["access_token"]},r.json()["user"]

def reg(c,email,role):
    r=c.post(P+"/auth/register",json={"email":email,"name":role,"password":PASS,"role":role})
    assert r.status_code==201,r.text
    return {"Authorization":"Bearer "+r.json()["access_token"]},r.json()["user"]

def post(c,path,h,data=None,status=200):
    r=c.post(P+path,headers=h,json=data)
    assert r.status_code==status,(r.status_code,r.text,path)
    return r.json() if r.content else None

def get(c,path,h,status=200):
    r=c.get(P+path,headers=h)
    assert r.status_code==status,(r.status_code,r.text,path)
    return r.json()

@pytest.fixture
def svc(tmp_path):
    app=create_app(tmp_path/"test.db",demo=True)
    with TestClient(app) as c:
        yield c,app

@pytest.fixture
def users(svc):
    c,_=svc
    return {role:login(c,email) for role,email in (
        ("rider","rider@example.test"),("driver","driver@example.test"),("admin","admin@example.test"),("fleet_owner","fleet@example.test"))}

def test_lifecycle(svc,users):
    c,_=svc; rider,rider_id=users["rider"]; driver,du=users["driver"]; adm,_=users["admin"]; fleet,_=users["fleet_owner"]
    assert c.get("/health").json()["status"]=="ok"
    estimate=post(c,"/rides/estimate",rider,REQUEST)
    assert estimate["fare_cents"]>=650
    assert estimate["distance_km"]>0
    ride=post(c,"/rides",rider,REQUEST,201)
    id=ride["id"]
    assert ride["status"]=="requested" and ride["fare_cents"]==estimate["fare_cents"]
    assert c.post(P+"/rides",headers=rider,json=REQUEST).status_code==409
    assert get(c,"/driver/requests",driver)==[]
    prof=post(c,"/driver/availability",driver,{"online":True})
    assert prof["online"] is True
    post(c,"/driver/location",driver,{"lat":32.715,"lng":-117.162})
    assert id==get(c,"/driver/requests",driver)[0]["id"]
    assert c.get(P+f"/rides/{id}",headers=driver).status_code==404
    ride=post(c,f"/rides/{id}/accept",driver)
    assert ride["driver_id"]==du["id"] and ride["driver_location"]["lat"]==32.715
    assert c.post(P+f"/rides/{id}/start",headers=driver).status_code==409
    assert c.post(P+"/driver/availability",headers=driver,json={"online":False}).status_code==409
    post(c,f"/rides/{id}/messages",driver,{"text":"On my way"},201)
    assert get(c,f"/rides/{id}/messages",rider)[0]["text"]=="On my way"
    post(c,f"/rides/{id}/arrive",driver)
    post(c,f"/rides/{id}/start",driver)
    assert c.post(P+f"/rides/{id}/cancel",headers=rider).status_code==409
    done=post(c,f"/rides/{id}/complete",driver)
    assert done["status"]=="completed" and done["driver_location"] is None
    assert [e["status"] for e in get(c,f"/rides/{id}/events",rider)]==["requested","accepted","arrived","in_progress","completed"]
    assert get(c,f"/rides/{id}/receipt",rider)["fare_cents"]==estimate["fare_cents"]
    post(c,f"/rides/{id}/rating",rider,{"stars":5},201)
    assert c.post(P+f"/rides/{id}/rating",headers=rider,json={"stars":3}).status_code==409
    post(c,f"/rides/{id}/rating",driver,{"stars":4},201)
    assert get(c,"/driver/earnings",driver)["total_cents"]==int(done["fare_cents"]*.8)
    assert get(c,"/admin/dashboard",adm)["completed_rides"]==1
    assert get(c,"/fleet/dashboard",fleet)["gross_fare_cents"]==done["fare_cents"]
    assert get(c,"/fleet/rides",fleet)[0]["id"]==id
    post(c,"/driver/availability",driver,{"online":False})

def test_immutable_roles_and_private_data(svc,users):
    c,_=svc; rider,u=users["rider"]; driver,du=users["driver"]; adm,_=users["admin"]
    assert c.get(P+"/me").status_code==401
    assert c.post(P+"/auth/register",json={"name":"Bad","email":"bad@example.test","password":PASS,"role":"admin"}).status_code==422
    assert c.post(P+"/auth/login",json={"email":"rider@example.test","password":"wrongpassword"}).status_code==401
    assert c.get(P+"/admin/users",headers=rider).status_code==403
    assert c.patch(P+"/me",headers=rider,json={"role":"admin"}).status_code==422
    new,nu=reg(c,"other@example.test","rider")
    ride=post(c,"/rides",rider,REQUEST,201)
    assert c.get(P+f"/rides/{ride['id']}",headers=new).status_code==404
    assert c.post(P+f"/rides/{ride['id']}/cancel",headers=new).status_code==404
    assert c.post(P+"/driver/location",headers=rider,json={"lat":0,"lng":0}).status_code==403
    assert c.post(P+"/driver/location",headers=driver,json={"lat":100,"lng":0}).status_code==422
    assert "password_hash" not in get(c,"/me",rider)
    assert "password_hash" not in get(c,"/admin/users",adm)[0]
    assert c.post(P+"/auth/logout",headers=new).status_code==204
    assert c.get(P+"/me",headers=new).status_code==401

def test_fleet_permissions_and_state(svc,users):
    c,_=svc; admin,_=users["admin"]; owner,ou=users["fleet_owner"]
    other,otheru=reg(c,"otherfleet@example.test","fleet_owner")
    assert c.get(P+"/fleet/fleets",headers=other).status_code==403
    post(c,f"/admin/users/{otheru['id']}/approve",admin,{"approved":True})
    bad_fleet=post(c,"/admin/fleets",admin,{"name":"Other fleet","owner_id":otheru["id"]},201)
    my=get(c,"/fleet/fleets",owner)[0]
    assert [f["id"] for f in get(c,"/fleet/fleets",other)]==[bad_fleet["id"]]
    veh={"fleet_id":bad_fleet["id"],"make":"Honda","model":"Civic","year":2022,"plate":"OTHER123","vehicle_type":"standard"}
    assert c.post(P+"/fleet/vehicles",headers=owner,json=veh).status_code==404
    foreign=post(c,"/fleet/vehicles",other,veh,201)
    assert c.patch(P+f"/fleet/vehicles/{foreign['id']}",headers=owner,json={"status":"inactive"}).status_code==404
    d,du=reg(c,"newdriver@example.test","driver")
    assert c.post(P+"/driver/availability",headers=d,json={"online":True}).status_code==403
    post(c,f"/admin/drivers/{du['id']}/approve",admin,{"approved":True})
    assert c.post(P+f"/fleet/drivers/{du['id']}/enroll",headers=owner,json={"fleet_id":my["id"]}).status_code==409
    post(c,"/driver/fleet-consent",d,{"fleet_id":my["id"]})
    post(c,f"/fleet/drivers/{du['id']}/enroll",owner,{"fleet_id":my["id"]})
    veh["fleet_id"]=my["id"]; veh["plate"]="NEW123"
    mine=post(c,"/fleet/vehicles",owner,veh,201)
    post(c,f"/fleet/vehicles/{mine['id']}/assign",owner,{"driver_id":du["id"]})
    assert post(c,"/driver/availability",d,{"online":True})["online"]
    resp=c.patch(P+f"/fleet/vehicles/{mine['id']}",headers=owner,json={"status":"maintenance"})
    assert resp.status_code==200,resp.text
    assert not get(c,"/driver/profile",d)["online"]
    assert c.post(P+"/driver/availability",headers=d,json={"online":True}).status_code==409
    assert any(e["action"]=="vehicle.updated" for e in get(c,"/admin/audit",admin))

def test_atomic_accept_and_cancel(svc,users):
    c,_=svc; rider,_=users["rider"]; driver,du=users["driver"]; admin,_=users["admin"]
    other,ou=reg(c,"second@example.test","driver")
    post(c,f"/admin/drivers/{ou['id']}/approve",admin,{"approved":True})
    fleet=get(c,"/admin/fleets",admin)[0]["id"]
    vehicle=post(c,"/admin/vehicles",admin,{"fleet_id":fleet,"make":"Toyota","model":"Corolla","year":2024,"plate":"SECOND","vehicle_type":"standard"},201)
    post(c,f"/admin/vehicles/{vehicle['id']}/assign",admin,{"driver_id":ou["id"]})
    post(c,"/driver/availability",driver,{"online":True})
    post(c,"/driver/availability",other,{"online":True})
    id=post(c,"/rides",rider,REQUEST,201)["id"]
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as executor:
        response=list(executor.map(lambda h:c.post(P+f"/rides/{id}/accept",headers=h),[driver,other]))
    assert sorted(r.status_code for r in response)==[200,409]
    selected=get(c,f"/rides/{id}",rider)["driver_id"]
    assert selected in (du["id"],ou["id"])
    assert post(c,f"/rides/{id}/cancel",rider,{"reason":"changed plans"})["status"]=="cancelled"
    new=post(c,"/rides",rider,REQUEST,201)
    assert new["id"]!=id

def test_support_places_pricing(svc,users):
    c,_=svc; rider,_=users["rider"]; admin,_=users["admin"]
    place=post(c,"/places",rider,{"label":"Home",**REQUEST["pickup"]},201)
    assert get(c,"/places",rider)[0]["id"]==place["id"]
    assert c.delete(P+f"/places/{place['id']}",headers=rider).status_code==204
    r=post(c,"/rides",rider,REQUEST,201)
    ticket=post(c,f"/rides/{r['id']}/safety",rider,{"message":"Safety issue","lat":32.71,"lng":-117.16},201)
    assert ticket["emergency_dispatch"] is False and ticket["category"]=="safety"
    assert get(c,"/admin/support",admin)[0]["id"]==ticket["id"]
    response=c.patch(P+f"/admin/support/{ticket['id']}",headers=admin,json={"status":"resolved","response":"Reviewed"})
    assert response.status_code==200
    assert get(c,"/support",rider)[0]["status"]=="resolved"
    before=post(c,"/rides/estimate",rider,REQUEST)["fare_cents"]
    updated=c.patch(P+"/admin/pricing",headers=admin,json={"base_cents":5000})
    assert updated.status_code==200,updated.text
    assert post(c,"/rides/estimate",rider,REQUEST)["fare_cents"]>before
    assert get(c,f"/rides/{r['id']}",rider)["fare_cents"]==before

def test_persistence_after_restart(svc,users,tmp_path):
    c,app=svc; rider,_=users["rider"]; id=post(c,"/rides",rider,REQUEST,201)["id"]
    reloaded=create_app(app.state.store.path,demo=False)
    with TestClient(reloaded) as c2:
        assert get(c2,f"/rides/{id}",rider)["status"]=="requested"

def test_no_demo_accounts_default(tmp_path):
    app=create_app(tmp_path/"production-like.db",demo=False)
    with TestClient(app) as c:
        assert c.post(P+"/auth/login",json={"email":"admin@example.test","password":PASS}).status_code==401
        assert c.get("/health").json()["demo"] is False


def test_persistent_driver_decline_is_scoped(svc,users):
    c,app=svc; rider,_=users["rider"]; driver,du=users["driver"]; admin,_=users["admin"]
    second,su=reg(c,"decline-second@example.test","driver")
    post(c,f"/admin/drivers/{su['id']}/approve",admin,{"approved":True})
    fleet=get(c,"/admin/fleets",admin)[0]["id"]
    car=post(c,"/admin/vehicles",admin,{"fleet_id":fleet,"make":"Toyota","model":"Corolla","year":2024,"plate":"DECLINE2","vehicle_type":"standard"},201)
    post(c,f"/admin/vehicles/{car['id']}/assign",admin,{"driver_id":su["id"]})
    post(c,"/driver/availability",driver,{"online":True})
    post(c,"/driver/availability",second,{"online":True})
    rid=post(c,"/rides",rider,REQUEST,201)["id"]
    assert [r["id"] for r in get(c,"/driver/requests",driver)]==[rid]
    assert [r["id"] for r in get(c,"/driver/requests",second)]==[rid]
    assert c.post(P+f"/rides/{rid}/decline",headers=rider).status_code==403
    assert c.post(P+f"/rides/{rid}/decline").status_code==401
    declined=post(c,f"/rides/{rid}/decline",driver)
    assert declined["declined"] is True and declined["ride_id"]==rid
    assert post(c,f"/rides/{rid}/decline",driver)==declined
    assert get(c,"/driver/requests",driver)==[]
    assert [r["id"] for r in get(c,"/driver/requests",second)]==[rid]
    assert get(c,f"/rides/{rid}",rider)["status"]=="requested"
    assert c.post(P+f"/rides/{rid}/accept",headers=driver).status_code==409
    # New application instance shares durable storage, not process-local memory.
    reloaded=create_app(app.state.store.path,demo=False)
    with TestClient(reloaded) as c2:
        assert get(c2,"/driver/requests",driver)==[]
        assert post(c2,f"/rides/{rid}/decline",driver)==declined
        assert [r["id"] for r in get(c2,"/driver/requests",second)]==[rid]
        assert post(c2,f"/rides/{rid}/accept",second)["driver_id"]==su["id"]

