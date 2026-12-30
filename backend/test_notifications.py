"""Durable scoped notification tests; never contact external services."""
from __future__ import annotations

from fastapi.testclient import TestClient
from main import create_app
from test_core import P,REQUEST,PASS,login,reg,post,get

def list_items(c,h,**params):
    r=c.get(P+"/notifications",headers=h,params=params)
    assert r.status_code==200,r.text
    return r.json()

def test_ride_inbox_privacy_read_pagination_and_persistence(tmp_path):
    app=create_app(tmp_path/"notify.db",demo=True)
    with TestClient(app) as c:
        rider,_=login(c,"rider@example.test"); driver,_=login(c,"driver@example.test")
        fleet,_=login(c,"fleet@example.test"); admin,_=login(c,"admin@example.test")
        stranger,_=reg(c,"unrelated@example.test","rider")
        assert list_items(c,rider)=={"items":[],"unread_count":0,"next_before_id":None}
        assert c.get(P+"/notifications").status_code==401
        # Driver receives no dispatch when offline; coming online queues it.
        ride=post(c,"/rides",rider,REQUEST,201); rid=ride["id"]
        assert [n["type"] for n in list_items(c,rider)["items"]]==["ride_requested"]
        assert list_items(c,driver)["items"]==[]
        post(c,"/driver/location",driver,{"lat":32.715,"lng":-117.162})
        post(c,"/driver/availability",driver,{"online":True})
        assert [n["type"] for n in list_items(c,driver)["items"]]==["ride_requested"]
        # Repeated heartbeat does not generate duplicates.
        post(c,"/driver/location",driver,{"lat":32.716,"lng":-117.162})
        post(c,"/driver/availability",driver,{"online":True})
        assert len(list_items(c,driver)["items"])==1
        post(c,f"/rides/{rid}/accept",driver)
        post(c,f"/rides/{rid}/accept",driver) # idempotent replay
        post(c,f"/rides/{rid}/messages",driver,{"text":"Private message contents"},201)
        post(c,f"/rides/{rid}/arrive",driver)
        post(c,f"/rides/{rid}/start",driver)
        post(c,f"/rides/{rid}/complete",driver)
        rider_inbox=list_items(c,rider)
        assert rider_inbox["unread_count"]==6
        assert {n["type"] for n in rider_inbox["items"]}=={"ride_requested","ride_accepted","ride_message","ride_arrived","ride_started","ride_completed"}
        assert "Private message contents" not in str(rider_inbox)
        assert "Downtown" not in str(rider_inbox)
        assert len(list_items(c,driver)["items"])==5
        assert {n["type"] for n in list_items(c,fleet)["items"]}=={"ride_accepted","ride_arrived","ride_started","ride_completed"}
        assert list_items(c,stranger)["items"]==[]
        # Unrelated admin does not get all private trip/message notifications.
        assert list_items(c,admin)["items"]==[]
        latest=rider_inbox["items"][0]["id"]
        assert c.post(P+f"/notifications/{latest}/read",headers=stranger).status_code==404
        assert c.get(P+"/notifications",headers=stranger,params={"before_id":latest}).status_code==404
        first_page=list_items(c,rider,limit=2)
        second_page=list_items(c,rider,limit=2,before_id=first_page["next_before_id"])
        third_page=list_items(c,rider,limit=2,before_id=second_page["next_before_id"])
        assert third_page["next_before_id"] is None
        ids=[n["id"] for page in (first_page,second_page,third_page) for n in page["items"]]
        assert len(set(ids))==6
        read=post(c,f"/notifications/{latest}/read",rider)
        assert read["read_at"]
        assert post(c,f"/notifications/{latest}/read",rider)["read_at"]==read["read_at"]
        assert get(c,"/notifications/unread-count",rider)["unread_count"]==5
        assert len(list_items(c,rider,unread_only=True)["items"])==5
        assert c.get(P+"/notifications",headers=rider,params={"limit":201}).status_code==422
    restarted=create_app(app.state.store.path,demo=False)
    with TestClient(restarted) as c2:
        assert get(c2,"/notifications/unread-count",rider)["unread_count"]==5
        assert post(c2,"/notifications/read-all",rider)=={"updated_count":5,"unread_count":0}
        assert list_items(c2,rider,unread_only=True)["items"]==[]
        assert len(list_items(c2,rider)["items"])==6

def test_support_approval_and_fleet_notifications_are_scoped(tmp_path):
    app=create_app(tmp_path/"notify2.db",demo=True)
    with TestClient(app) as c:
        rider,_=login(c,"rider@example.test"); admin,_=login(c,"admin@example.test")
        owner,_=login(c,"fleet@example.test")
        d,du=reg(c,"notifydriver@example.test","driver")
        assert "account_approval" in {n["type"] for n in list_items(c,admin)["items"]}
        assert list_items(c,d)["items"]==[]
        post(c,f"/admin/drivers/{du['id']}/approve",admin,{"approved":True})
        assert {n["type"] for n in list_items(c,d)["items"]}=={"account_approval"}
        fleet=get(c,"/fleet/fleets",owner)[0]["id"]
        post(c,"/driver/fleet-consent",d,{"fleet_id":fleet})
        post(c,f"/fleet/drivers/{du['id']}/enroll",owner,{"fleet_id":fleet})
        vehicle=post(c,"/fleet/vehicles",owner,{"fleet_id":fleet,"make":"Toyota","model":"Prius","year":2024,"plate":"NOTIFY2"},201)
        post(c,f"/fleet/vehicles/{vehicle['id']}/assign",owner,{"driver_id":du["id"]})
        assert "fleet_vehicle_assignment" in {n["type"] for n in list_items(c,d)["items"]}
        assert "fleet_vehicle_assignment" in {n["type"] for n in list_items(c,owner)["items"]}
        ride=post(c,"/rides",rider,REQUEST,201); rid=ride["id"]
        ticket=post(c,f"/rides/{rid}/safety",rider,{"message":"Private concern details","lat":32.7,"lng":-117.1},201)
        assert ticket["emergency_dispatch"] is False
        for h in (rider,admin):
            s=[n for n in list_items(c,h)["items"] if n["support_id"]==ticket["id"]]
            assert len(s)==1 and s[0]["type"]=="support_received"
            assert "Private concern details" not in str(s)
        assert all(n["support_id"]!=ticket["id"] for n in list_items(c,owner)["items"])
        p=c.patch(P+f"/admin/support/{ticket['id']}",headers=admin,json={"status":"resolved","response":"Confidential support resolution"})
        assert p.status_code==200,p.text
        n=[n for n in list_items(c,rider)["items"] if n["type"]=="support_updated"]
        assert n and n[0]["support_id"]==ticket["id"]
        assert "Confidential support resolution" not in str(n)
        post(c,f"/rides/{rid}/cancel",rider)
        assert "ride_cancelled" in {n["type"] for n in list_items(c,rider)["items"]}

def test_no_dispatch_to_far_and_declined_driver(tmp_path):
    app=create_app(tmp_path/"notify3.db",demo=True)
    with TestClient(app) as c:
        rider,_=login(c,"rider@example.test"); driver,_=login(c,"driver@example.test")
        post(c,"/driver/location",driver,{"lat":36.1,"lng":-115.1})
        post(c,"/driver/availability",driver,{"online":True})
        rid=post(c,"/rides",rider,REQUEST,201)["id"]
        assert list_items(c,driver)["items"]==[]
        post(c,"/driver/location",driver,{"lat":32.715,"lng":-117.162})
        assert len(list_items(c,driver)["items"])==1
        post(c,f"/rides/{rid}/decline",driver)
        post(c,"/driver/location",driver,{"lat":32.72,"lng":-117.17})
        assert len(list_items(c,driver)["items"])==1
        assert not get(c,"/driver/requests",driver)

