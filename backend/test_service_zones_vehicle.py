"""Authoritative opt-in service areas and limited active vehicle detail."""
from __future__ import annotations
import json
import pytest
from fastapi.testclient import TestClient
from main import create_app
from service_zones import ServiceZones
from test_core import P,REQUEST,login,reg,post,get

CIRCLE={"id":"downtown","name":"Downtown","type":"circle","center":{"latitude":32.7157,"longitude":-117.1611},"radiusMeters":5000}
POLYGON={"id":"polygon","name":"Polygon","type":"polygon","vertices":[{"latitude":0,"longitude":0},{"latitude":0,"longitude":1},{"latitude":1,"longitude":1},{"latitude":1,"longitude":0}]}

def test_service_zone_geometry_and_default():
    assert ServiceZones().contains(80,0)
    assert not ServiceZones({"enabled":True,"areas":[]}).contains(0,0)
    svc=ServiceZones({"enabled":True,"areas":[CIRCLE,POLYGON]})
    assert svc.contains(32.7157,-117.1611)
    assert svc.contains(0,0) and svc.contains(.5,1) and svc.contains(.5,.5)
    assert not svc.contains(2,2)
    with pytest.raises(ValueError): ServiceZones({"enabled":True,"areas":[{**CIRCLE,"radiusMeters":0}]})
    with pytest.raises(ValueError): ServiceZones({"enabled":True,"areas":[CIRCLE,CIRCLE]})

def test_service_zone_blocks_estimates_and_creation_before_routing(tmp_path,monkeypatch):
    monkeypatch.setenv("RIDE_SERVICE_ZONES_JSON",json.dumps({"enabled":True,"areas":[CIRCLE]}))
    monkeypatch.delenv("RIDE_SERVICE_ZONES_FILE",raising=False)
    monkeypatch.delenv("RIDE_ROUTING_URL",raising=False)
    monkeypatch.delenv("RIDE_MAPBOX_PUBLIC_TOKEN",raising=False)
    app=create_app(tmp_path/"zone.db",demo=True)
    with TestClient(app) as c:
        rider,_=login(c,"rider@example.test")
        assert get(c,"/service-zones",rider)["enabled"] is True
        assert c.get("/health").json()["service_zones_enabled"] is True
        assert post(c,"/rides/estimate",rider,REQUEST)["fare_cents"]>0
        outside={**REQUEST,"dropoff":{"address":"Away","lat":33.1,"lng":-117.1}}
        assert c.post(P+"/rides/estimate",headers=rider,json=outside).status_code==422
        assert c.post(P+"/rides",headers=rider,json=outside).status_code==422
        assert get(c,"/rides",rider)==[]
        assert post(c,"/rides",rider,REQUEST,201)["status"]=="requested"

def test_active_ride_vehicle_visibility_and_color(tmp_path):
    app=create_app(tmp_path/"vehicle.db",demo=True)
    with TestClient(app) as c:
        rider,_=login(c,"rider@example.test"); driver,_=login(c,"driver@example.test"); admin,_=login(c,"admin@example.test")
        stranger,_=reg(c,"vehicle-stranger@example.test","rider")
        car=get(c,"/driver/profile",driver)["vehicle"]
        assert car["color"]=="Silver"
        updated=c.patch(P+f"/admin/vehicles/{car['id']}",headers=admin,json={"color":"Blue"})
        assert updated.status_code==200,updated.text
        ride=post(c,"/rides",rider,REQUEST,201)
        assert ride["vehicle"] is None
        rid=ride["id"]
        post(c,"/driver/availability",driver,{"online":True})
        assert get(c,"/driver/requests",driver)[0]["vehicle"] is None
        assigned=post(c,f"/rides/{rid}/accept",driver)
        expected={"id":car["id"],"make":car["make"],"model":car["model"],"year":car["year"],"plate":car["plate"],"color":"Blue","vehicle_type":"standard"}
        assert assigned["vehicle"]==expected
        assert get(c,f"/rides/{rid}",rider)["vehicle"]==expected
        assert c.get(P+f"/rides/{rid}",headers=stranger).status_code==404
        assert c.patch(P+f"/admin/vehicles/{car['id']}",headers=admin,json={"color":"Red"}).status_code==409
        post(c,f"/rides/{rid}/arrive",driver)
        post(c,f"/rides/{rid}/start",driver)
        assert post(c,f"/rides/{rid}/complete",driver)["vehicle"] is None
        cleared=c.patch(P+f"/admin/vehicles/{car['id']}",headers=admin,json={"color":None})
        assert cleared.status_code==200 and cleared.json()["color"] is None

def test_additive_vehicle_color_migration(tmp_path):
    p=tmp_path/"migrate.db"
    app=create_app(p,demo=True)
    with app.state.store.connect(write=True) as conn:
        conn.execute("ALTER TABLE vehicles DROP COLUMN color")
    # New schema init upgrades existing local DB without deleting old vehicles.
    upgraded=create_app(p,demo=False)
    with upgraded.state.store.connect() as conn:
        assert conn.execute("SELECT plate,color FROM vehicles WHERE plate='DEMO001'").fetchone()["color"] is None

