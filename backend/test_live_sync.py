"""Authenticated conditional polling regression and privacy tests."""
from __future__ import annotations

import time
from fastapi.testclient import TestClient
from main import create_app
from live_sync import PollBudget
from test_core import P,REQUEST,login,reg,post,get
from test_delivery import ORDER

def sync(c,h,etag=None,status=200):
    r=c.get(P+"/sync",headers={**h,**({"If-None-Match":etag} if etag else {})})
    assert r.status_code==status,r.text
    assert "Authorization" in r.headers.get("Vary","")
    assert "no-store" in r.headers.get("Cache-Control","")
    assert r.headers.get("ETag","").startswith('"sync-v1-')
    return (r.json() if r.content else None),r.headers["ETag"]

def test_sync_conditional_auth_privacy_and_reconnect(tmp_path):
    app=create_app(tmp_path/"sync.db",demo=True)
    with TestClient(app) as c:
        rider,_=login(c,"rider@example.test");driver,_=login(c,"driver@example.test")
        stranger,_=reg(c,"sync-stranger@example.test","rider")
        initial,tag=sync(c,rider)
        assert initial["active_rides"]==[] and initial["notifications"]["unread_count"]==0
        assert sync(c,rider,tag,304)==(None,tag)
        assert sync(c,rider,"W/"+tag,304)==(None,tag)
        assert c.get(P+"/sync",headers={"If-None-Match":tag}).status_code==401
        unrelated,other_tag=sync(c,stranger,tag)
        assert unrelated["active_rides"]==[] and other_tag!=tag
        ride=post(c,"/rides",rider,REQUEST,201);rid=ride["id"]
        changed,tag2=sync(c,rider,tag)
        assert tag2!=tag and changed["active_rides"][0]["id"]==rid
        assert "Downtown" not in str(changed) and "Balboa Park" not in str(changed)
        assert "lat" not in changed["active_rides"][0] and "lng" not in changed["active_rides"][0]
        assert sync(c,rider,tag2,304)==(None,tag2)
        other,_=sync(c,stranger,tag2)
        assert other["active_rides"]==[] and other["notifications"]["unread_count"]==0
        before_driver,driver_tag=sync(c,driver)
        assert before_driver["dispatch_queue"]["page_count"]==0
        post(c,"/driver/location",driver,{"lat":32.716,"lng":-117.162})
        post(c,"/driver/availability",driver,{"online":True})
        queue,driver_tag2=sync(c,driver,driver_tag)
        assert queue["dispatch_queue"]["page_count"]==1
        assert queue["active_rides"]==[] and rid not in str(queue["dispatch_queue"])
        post(c,f"/rides/{rid}/accept",driver)
        active,tag3=sync(c,rider,tag2)
        assert active["active_rides"][0]["status"]=="accepted" and active["active_rides"][0]["location_updated_at"]
        time.sleep(.01)
        post(c,"/driver/location",driver,{"lat":32.72,"lng":-117.17})
        moved,tag4=sync(c,rider,tag3)
        assert moved["active_rides"][0]["location_updated_at"]!=active["active_rides"][0]["location_updated_at"]
        n=changed["notifications"]["latest_id"]
        post(c,f"/notifications/{n}/read",rider)
        read,tag5=sync(c,rider,tag4)
        assert read["notifications"]["last_read_at"] and tag5!=tag4
        # CORS supports conditional headers without exposing Authorization values.
        opts=c.options(P+"/sync",headers={"Origin":"http://localhost:8101","Access-Control-Request-Method":"GET","Access-Control-Request-Headers":"authorization, if-none-match"})
        assert opts.status_code==200 and "if-none-match" in opts.headers["Access-Control-Allow-Headers"].lower()
        actual=c.get(P+"/sync",headers={**rider,"Origin":"http://localhost:8101"})
        assert "etag" in actual.headers["Access-Control-Expose-Headers"].lower()
    restarted=create_app(app.state.store.path,demo=False)
    with TestClient(restarted) as c2:
        fresh,reconnect_tag=sync(c2,rider,tag5)
        assert reconnect_tag!=tag5 and fresh["active_rides"][0]["id"]==rid
        assert sync(c2,rider,reconnect_tag,304)==(None,reconnect_tag)
        post(c2,"/auth/logout",rider,status=204)
        assert c2.get(P+"/sync",headers={**rider,"If-None-Match":reconnect_tag}).status_code==401

def test_sync_delivery_freshness_and_staff_scope(tmp_path):
    app=create_app(tmp_path/"sync-delivery.db",demo=True)
    with TestClient(app) as c:
        rider,_=login(c,"rider@example.test");courier,cu=login(c,"courier@example.test")
        merchant,_=login(c,"merchant@example.test");dispatcher,_=login(c,"dispatcher@example.test")
        finance,_=login(c,"finance@example.test");support,_=login(c,"support@example.test")
        order=post(c,"/deliveries",rider,{**ORDER,"contactless":True},201);id=order["id"]
        post(c,"/courier/availability",courier,{"online":True,"vehicle_mode":"car"})
        post(c,"/courier/location",courier,{"lat":32.716,"lng":-117.162})
        waiting,_=sync(c,courier)
        assert waiting["dispatch_queue"]["page_count"]==1 and waiting["active_deliveries"]==[]
        post(c,f"/deliveries/{id}/accept",courier)
        live,tag=sync(c,rider)
        assert live["active_deliveries"][0]["id"]==id and live["active_deliveries"][0]["location_updated_at"]
        for pii in ("Private pickup 123","Private dropoff 456","Recipient Private","+1-555-0102","Fragile demo parcel"):
            assert pii not in str(live)
        assert sync(c,rider,tag,304)==(None,tag)
        # Simulate expiry without wall-clock sleep; isolated test DB only.
        with app.state.store.connect(write=True) as conn:
            conn.execute("UPDATE courier_profiles SET location_epoch=? WHERE user_id=?",(int(time.time())-999,cu["id"]))
        stale,new=sync(c,rider,tag)
        assert new!=tag and stale["active_deliveries"][0]["location_updated_at"] is None
        for h in (merchant,dispatcher,finance,support):
            other,_=sync(c,h)
            assert other["active_deliveries"]==[]
        dis,_=sync(c,dispatcher);fin,_=sync(c,finance);sup,_=sync(c,support)
        assert "ride_queue" in dis["operations"] and "support" not in dis["operations"]
        assert "payments" in fin["operations"] and "ride_queue" not in fin["operations"]
        assert "support" in sup["operations"] and "payments" not in sup["operations"]
        assert fin["active_rides"]==sup["active_rides"]==[]

def test_sync_business_and_merchant_ownership(tmp_path):
    app=create_app(tmp_path/"sync-business-food.db",demo=True)
    with TestClient(app) as c:
        rider,_=login(c,"rider@example.test");manager,_=login(c,"business@example.test")
        employee,eu=login(c,"employee@example.test");merchant,_=login(c,"merchant@example.test")
        other,_=reg(c,"other-sync-customer@example.test","rider")
        business=post(c,"/business/rides",manager,{**REQUEST,"member_user_id":eu["id"],"cost_center":"TEST"},201)
        rid=business["ride_id"];record=business["id"]
        a,_=sync(c,manager);b,_=sync(c,employee);unrelated,_=sync(c,rider)
        assert a["active_business_rides"][0]["record_id"]==record
        assert b["active_business_rides"][0]["ride_id"]==rid
        assert unrelated["active_business_rides"]==[] and unrelated["active_rides"]==[]
        # New scoped lookup enables notification ride link navigation.
        assert get(c,f"/business/rides/by-ride/{rid}",manager)["id"]==record
        assert get(c,f"/business/rides/by-ride/{rid}",employee)["id"]==record
        assert c.get(P+f"/business/rides/by-ride/{rid}",headers=rider).status_code==403
        store=get(c,"/commerce/stores",rider)[0]
        item=get(c,f"/commerce/stores/{store['id']}/menu",rider)[0]
        order=post(c,"/food/orders",rider,{"store_id":store["id"],"items":[{"item_id":item["id"],"quantity":1}],
            "dropoff":{"address":"Private order address","lat":32.7341,"lng":-117.1447},"recipient_name":"Private name","contactless":True},201)
        r,_=sync(c,rider);m,_=sync(c,merchant);o,_=sync(c,other)
        assert r["active_food_orders"][0]["id"]==order["id"]
        assert m["active_food_orders"][0]["id"]==order["id"]
        assert o["active_food_orders"]==[] and "Private name" not in str(r)

def test_bounded_poll_budget_and_recovery():
    now=[0.0];budget=PollBudget(burst=2,rate=1,max_users=2,clock=lambda:now[0])
    assert budget.allow("a") and budget.allow("a") and not budget.allow("a")
    now[0]=1.0
    assert budget.allow("a") and not budget.allow("a")
    assert budget.allow("b") and budget.allow("c")
    assert len(budget._entries)==2
    # Old entries evicted; no unbounded account-key growth.
    assert budget.allow("a") and len(budget._entries)==2

