"""Optional bounded conditional polling for foreground clients.

No WebSocket/SSE resources, no token in query strings. The authenticated snapshot
contains only scoped identifiers, lifecycle statuses and revision timestamps.
Clients must still fetch canonical resource APIs before acting.
"""
from __future__ import annotations

from collections import OrderedDict
import hashlib
import hmac
import json
import secrets
import threading
import time

from fastapi import Depends, Header, HTTPException, Response
from fastapi.responses import JSONResponse

MAX_ACTIVE=50
MAX_QUEUE=200
ACTIVE_RIDES="('requested','accepted','arrived','in_progress')"
ACTIVE_DELIVERIES="('requested','accepted','picked_up','in_transit')"

class PollBudget:
    """Bounded per-process fairness guard, not production distributed limiting."""
    def __init__(self,*,burst=12,rate=2.0,max_users=2048,clock=time.monotonic):
        self.burst=burst;self.rate=rate;self.max_users=max_users;self.clock=clock
        self._lock=threading.Lock();self._entries=OrderedDict()
    def allow(self,key):
        now=self.clock()
        with self._lock:
            previous=self._entries.pop(key,None)
            if previous:
                tokens=min(self.burst,previous[0]+max(0,now-previous[1])*self.rate)
            else: tokens=self.burst
            permitted=tokens>=1
            self._entries[key]=(tokens-1 if permitted else tokens,now)
            while len(self._entries)>self.max_users:self._entries.popitem(last=False)
            return permitted

def register_sync_routes(api,store,current_user):
    from main import eligible_driver,has_active_driver_ride,haversine
    from delivery import profile_row,active_job,location_view,MODE_LIMITS,DISPATCH_RADIUS_KM,LOCATION_TTL,distance_km
    # Reconnection to a restarted app intentionally invalidates old ETags.
    secret=secrets.token_bytes(32)
    budget=PollBudget()

    def digest(user_id,value):
        raw=json.dumps(value,sort_keys=True,separators=(",",":"),ensure_ascii=False).encode("utf-8")
        return hmac.new(secret,user_id.encode()+b"\0"+raw,hashlib.sha256).hexdigest()
    def scoped_rows(conn,query,args=()):
        rows=conn.execute(query+" LIMIT ?",(*args,MAX_ACTIVE+1)).fetchall()
        return [dict(r) for r in rows[:MAX_ACTIVE]],len(rows)>MAX_ACTIVE
    def queue_view(user_id,rows,truncated=False):
        return {"page_count":len(rows),"revision":digest(user_id,rows),"truncated":truncated}

    def ride_queue(conn,user):
        try:
            d=eligible_driver(conn,user["id"])
        except HTTPException:
            return queue_view(user["id"],[])
        if has_active_driver_ride(conn,user["id"]):return queue_view(user["id"],[])
        rows=conn.execute("""SELECT r.id,r.updated_at,r.pickup_lat,r.pickup_lng FROM rides r
            WHERE r.status='requested' AND r.vehicle_type=? AND NOT EXISTS(
              SELECT 1 FROM ride_declines rd WHERE rd.ride_id=r.id AND rd.driver_id=?)
            ORDER BY r.created_at,r.id LIMIT ?""",(d["vehicle_type"],user["id"],MAX_QUEUE+1)).fetchall()
        matching=[{"id":r["id"],"updated_at":r["updated_at"]} for r in rows[:MAX_QUEUE]
                  if d["lat"] is None or haversine(d["lat"],d["lng"],r["pickup_lat"],r["pickup_lng"])<=50]
        return queue_view(user["id"],matching,len(rows)>MAX_QUEUE)
    def delivery_queue(conn,user):
        prof=profile_row(conn,user["id"]);loc=location_view(prof)
        if not loc or active_job(conn,user["id"]):return queue_view(user["id"],[])
        modes=sorted(MODE_LIMITS[prof["vehicle_mode"]])
        in_list=",".join("?" for _ in modes)
        rows=conn.execute(f"""SELECT j.id,j.updated_at,j.pickup_lat,j.pickup_lng FROM delivery_jobs j
            WHERE j.status='requested' AND j.package_size IN ({in_list}) AND NOT EXISTS(
              SELECT 1 FROM delivery_declines dd WHERE dd.delivery_id=j.id AND dd.courier_id=?)
            ORDER BY j.created_at,j.id LIMIT ?""",(*modes,user["id"],MAX_QUEUE+1)).fetchall()
        matching=[{"id":r["id"],"updated_at":r["updated_at"]} for r in rows[:MAX_QUEUE]
                  if distance_km(loc["lat"],loc["lng"],r["pickup_lat"],r["pickup_lng"])<=DISPATCH_RADIUS_KM]
        return queue_view(user["id"],matching,len(rows)>MAX_QUEUE)

    def aggregate(conn,query,args=()):
        return dict(conn.execute(query,args).fetchone())

    def snapshot(conn,user):
        id=user["id"];role=user["role"]
        latest=conn.execute("SELECT id,created_at FROM notifications WHERE user_id=? ORDER BY created_at DESC,id DESC LIMIT 1",(id,)).fetchone()
        stats=conn.execute("SELECT COALESCE(SUM(read_at IS NULL),0) AS unread_count,MAX(read_at) AS last_read_at FROM notifications WHERE user_id=?",(id,)).fetchone()
        out={"role":role,"approved":bool(user["approved"]),
             "notifications":{"unread_count":stats["unread_count"],"latest_id":latest["id"] if latest else None,
                 "latest_created_at":latest["created_at"] if latest else None,"last_read_at":stats["last_read_at"]},
             "active_rides":[],"active_deliveries":[],"active_food_orders":[],"active_business_rides":[],
             "dispatch_queue":None,"operations":None,"truncated":{"rides":False,"deliveries":False,"food_orders":False,"business_rides":False},
             "poll_after_seconds":15}
        if not user["approved"]:return out

        ride_where=None;ride_args=()
        if role in ("rider","business_manager","business_member"):
            ride_where="r.rider_id=?";ride_args=(id,)
        elif role=="driver":
            ride_where="r.driver_id=?";ride_args=(id,);out["dispatch_queue"]=ride_queue(conn,user)
        elif role=="fleet_owner":
            ride_where="EXISTS(SELECT 1 FROM fleets f WHERE f.id=r.fleet_id AND f.owner_id=?)";ride_args=(id,)
        elif role in ("admin","dispatcher"):
            ride_where="1=1"
        if ride_where:
            track="d.location_at" if role in ("rider","driver","business_manager","business_member","fleet_owner") else "NULL"
            rows,cut=scoped_rows(conn,f"""SELECT r.id,r.status,r.updated_at,{track} AS location_updated_at
                FROM rides r LEFT JOIN drivers d ON d.user_id=r.driver_id
                WHERE r.status IN {ACTIVE_RIDES} AND {ride_where} ORDER BY r.updated_at DESC,r.id DESC""",ride_args)
            out["active_rides"]=rows;out["truncated"]["rides"]=cut

        delivery_where=None;delivery_args=()
        if role in ("rider","merchant","business_manager","business_member"):
            delivery_where="j.sender_id=?";delivery_args=(id,)
        elif role=="courier":
            delivery_where="j.courier_id=?";delivery_args=(id,);out["dispatch_queue"]=delivery_queue(conn,user)
        elif role=="admin":delivery_where="1=1"
        if delivery_where:
            track="CASE WHEN cp.online=1 AND cp.location_epoch>=? THEN cp.location_at ELSE NULL END" if role!="admin" else "NULL"
            rows,cut=scoped_rows(conn,f"""SELECT j.id,j.status,j.updated_at,{track} AS location_updated_at
                FROM delivery_jobs j LEFT JOIN courier_profiles cp ON cp.user_id=j.courier_id
                WHERE j.status IN {ACTIVE_DELIVERIES} AND {delivery_where} ORDER BY j.updated_at DESC,j.id DESC""",((int(time.time())-LOCATION_TTL,*delivery_args) if role!="admin" else delivery_args))
            out["active_deliveries"]=rows;out["truncated"]["deliveries"]=cut

        food_where=None;food_args=()
        if role in ("rider","business_manager","business_member"):
            food_where="o.consumer_id=?";food_args=(id,)
        elif role=="merchant":
            food_where="EXISTS(SELECT 1 FROM merchant_stores s WHERE s.id=o.store_id AND s.owner_id=?)";food_args=(id,)
        elif role=="admin":food_where="1=1"
        if food_where:
            track="CASE WHEN cp.online=1 AND cp.location_epoch>=? THEN cp.location_at ELSE NULL END" if role!="admin" else "NULL"
            rows,cut=scoped_rows(conn,f"""SELECT o.id,o.status,o.updated_at,o.delivery_id,j.status AS delivery_status,
                j.updated_at AS delivery_updated_at,{track} AS location_updated_at
                FROM food_orders o LEFT JOIN delivery_jobs j ON j.id=o.delivery_id
                LEFT JOIN courier_profiles cp ON cp.user_id=j.courier_id
                WHERE o.status IN ('placed','accepted','preparing','ready')
                    AND (j.id IS NULL OR j.status IN {ACTIVE_DELIVERIES}) AND {food_where}
                ORDER BY CASE WHEN j.updated_at>o.updated_at THEN j.updated_at ELSE o.updated_at END DESC,o.id DESC""",((int(time.time())-LOCATION_TTL,*food_args) if role!="admin" else food_args))
            out["active_food_orders"]=rows;out["truncated"]["food_orders"]=cut

        if role in ("business_manager","business_member"):
            member=conn.execute("""SELECT organization_id,member_role FROM business_memberships
                                   WHERE user_id=? AND active=1""",(id,)).fetchone()
            if member and role==("business_manager" if member["member_role"]=="manager" else "business_member"):
                where="b.organization_id=?"
                args=[member["organization_id"]]
                if role=="business_member":where+=" AND b.member_user_id=?";args.append(id)
                rows,cut=scoped_rows(conn,f"""SELECT b.id AS record_id,b.ride_id,r.status,r.updated_at,d.location_at AS location_updated_at
                    FROM business_trip_billings b JOIN rides r ON r.id=b.ride_id LEFT JOIN drivers d ON d.user_id=r.driver_id
                    WHERE r.status IN {ACTIVE_RIDES} AND {where} ORDER BY r.updated_at DESC,b.id DESC""",args)
                out["active_business_rides"]=rows;out["truncated"]["business_rides"]=cut

        operations={}
        if role in ("admin","dispatcher"):
            operations["ride_queue"]=aggregate(conn,"SELECT COUNT(*) AS count,MAX(updated_at) AS last_updated_at FROM rides WHERE status='requested'")
            operations["drivers"]=aggregate(conn,"SELECT COUNT(*) AS count,COALESCE(SUM(online),0) AS online_count,MAX(location_at) AS last_location_at FROM drivers")
        if role in ("admin","support_agent"):
            operations["support"]=aggregate(conn,"SELECT COUNT(*) AS count,COALESCE(SUM(status='open'),0) AS open_count,MAX(updated_at) AS last_updated_at FROM support")
            operations["support_notes"]=aggregate(conn,"SELECT COUNT(*) AS count,MAX(created_at) AS last_created_at FROM support_notes")
        if role in ("admin","financial_operator"):
            operations["finance"]=aggregate(conn,"SELECT COUNT(*) AS completed_count,MAX(completed_at) AS last_completed_at FROM rides WHERE status='completed'")
            operations["payments"]=aggregate(conn,"SELECT COUNT(*) AS count,MAX(updated_at) AS last_updated_at FROM payment_intents")
            operations["delivered"]=aggregate(conn,"SELECT COUNT(*) AS count,MAX(delivered_at) AS last_delivered_at FROM delivery_jobs WHERE status='delivered'")
        if operations:out["operations"]=operations
        if any(out[key] for key in ("active_rides","active_deliveries","active_food_orders","active_business_rides")):
            out["poll_after_seconds"]=4
        elif role in ("driver","courier","admin","dispatcher","support_agent","merchant"):
            out["poll_after_seconds"]=8
        return out

    @api.get("/sync")
    def live_sync(if_none_match:str|None=Header(default=None,alias="If-None-Match",max_length=1024),user=Depends(current_user)):
        if not budget.allow(user["id"]):
            raise HTTPException(429,"Live update polling too frequent; back off",headers={"Retry-After":"1","Cache-Control":"no-store"})
        with store.connect() as conn:
            # A single short read transaction gives all revision fields a
            # consistent local snapshot; never hold it open across requests.
            conn.execute("BEGIN")
            try:
                data=snapshot(conn,user)
            finally:
                conn.rollback()
        etag='"sync-v1-'+digest(user["id"],data)+'"'
        headers={"ETag":etag,"Cache-Control":"private, no-store","Vary":"Authorization"}
        if if_none_match:
            tags=[x.strip() for x in if_none_match.split(",")]
            if any(x=="*" or x.removeprefix("W/")==etag for x in tags):
                return Response(status_code=304,headers=headers)
        return JSONResponse(data,headers=headers)


