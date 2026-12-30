"""Core RidePlatform app factory, authentication, and transactional ride lifecycle."""
from __future__ import annotations

import math
import os
import secrets
import sqlite3
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Optional

from fastapi import APIRouter, Depends, FastAPI, HTTPException, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from fastapi.responses import JSONResponse

import models as m
from storage import Store, hash_password, verify_password, token_digest, uid, now
from routing import RoutingService, RoutingUnavailable
from service_zones import ServiceZones
from notifications import (register_notification_routes,ride_status_notification,ride_message_notification,support_received_notification,dispatch_notifications,notify)

ACTIVE = ("requested","accepted","arrived","in_progress")
ASSIGNED = ("accepted","arrived","in_progress")
DEFAULT_PRICING = {"base_cents":250,"per_km_cents":105,"per_min_cents":18,"minimum_cents":650,
                   "xl_multiplier":1.5,"premium_multiplier":2.1}

def fail(status, detail):
    raise HTTPException(status, detail)

def one(conn, sql, args=(), detail="Not found"):
    row = conn.execute(sql, args).fetchone()
    if row is None:
        fail(404, detail)
    return row

def public_user(row):
    return {k: bool(row[k]) if k == "approved" else row[k]
            for k in ("id","name","email","role","phone","approved")}

def haversine(a, b, c, d):
    p1,p2 = math.radians(a),math.radians(c)
    dl=math.radians(d-b); dp=p2-p1
    x = math.sin(dp/2)**2 + math.cos(p1)*math.cos(p2)*math.sin(dl/2)**2
    return 6371.0088 * 2 * math.asin(math.sqrt(max(0,min(1,x))))

def price(conn):
    out=DEFAULT_PRICING.copy()
    for row in conn.execute("SELECT key,value FROM pricing"):
        if row["key"] in DEFAULT_PRICING:
            out[row["key"]] = float(row["value"]) if row["key"].endswith("multiplier") else int(float(row["value"]))
    return out

def estimate(data, conn, currency, metrics=None):
    dist = haversine(data.pickup.lat, data.pickup.lng, data.dropoff.lat, data.dropoff.lng)
    if dist > 500:
        fail(422,"Trips over 500 km are not supported")
    km,minutes = metrics or (round(max(0.1,dist*1.28),2),max(4,math.ceil(max(.1,dist*1.28)/28*60 + 3)))
    p = price(conn)
    multiplier = 1 if data.vehicle_type=="standard" else p[data.vehicle_type+"_multiplier"]
    fare = max(p["minimum_cents"],round((p["base_cents"]+p["per_km_cents"]*km+p["per_min_cents"]*minutes)*multiplier))
    return {"distance_km":km,"duration_min":minutes,"fare_cents":fare,"currency":currency,"route_source":"road_provider" if metrics else "local_estimate"}

def fleet_view(conn,row):
    d = dict(row)
    d["vehicle_count"] = conn.execute("SELECT COUNT(*) FROM vehicles WHERE fleet_id=?", (row["id"],)).fetchone()[0]
    d["driver_count"] = conn.execute("SELECT COUNT(*) FROM drivers WHERE fleet_id=?", (row["id"],)).fetchone()[0]
    return d

def vehicle_view(conn,row):
    d=dict(row)
    f=conn.execute("SELECT name FROM fleets WHERE id=?", (row["fleet_id"],)).fetchone()
    u=conn.execute("SELECT name FROM users WHERE id=?", (row["driver_id"],)).fetchone()
    d["fleet_name"]=f["name"] if f else None; d["driver_name"]=u["name"] if u else None
    return d

def driver_profile(conn,user_id):
    user=one(conn,"SELECT * FROM users WHERE id=? AND role='driver'",(user_id,),"Driver not found")
    d=one(conn,"SELECT * FROM drivers WHERE user_id=?",(user_id,),"Driver not found")
    vehicle=conn.execute("SELECT * FROM vehicles WHERE driver_id=?",(user_id,)).fetchone()
    fleet=conn.execute("SELECT id,name FROM fleets WHERE id=?",(d["fleet_id"],)).fetchone()
    return {**public_user(user), "online":bool(d["online"]), "location": {"lat":d["lat"],"lng":d["lng"],"updated_at":d["location_at"]} if d["lat"] is not None and d["lng"] is not None else None,
            "vehicle":vehicle_view(conn,vehicle) if vehicle else None,"fleet":dict(fleet) if fleet else None,
            "consent_fleet_id":d["consent_fleet_id"]}

def ride_view(conn,row, *, location_allowed=True):
    d={k:row[k] for k in ("id","rider_id","driver_id","fleet_id","vehicle_id","vehicle_type","status","distance_km","duration_min","fare_cents","currency","created_at","updated_at","cancel_reason","cancelled_by","accepted_at","arrived_at","started_at","completed_at")}
    d["pickup"]={"address":row["pickup_address"],"lat":row["pickup_lat"],"lng":row["pickup_lng"]}
    d["dropoff"]={"address":row["dropoff_address"],"lat":row["dropoff_lat"],"lng":row["dropoff_lng"]}
    rider=conn.execute("SELECT name FROM users WHERE id=?",(row["rider_id"],)).fetchone()
    driver=conn.execute("SELECT u.name,d.lat,d.lng,d.location_at FROM users u JOIN drivers d ON d.user_id=u.id WHERE u.id=?",(row["driver_id"],)).fetchone()
    d["rider_name"]=rider["name"] if rider else None
    d["driver_name"]=driver["name"] if driver else None
    d["driver_location"]=None
    d["vehicle"]=None
    if row["status"] in ASSIGNED and row["vehicle_id"]:
        car=conn.execute("SELECT id,make,model,year,plate,color,vehicle_type FROM vehicles WHERE id=?",(row["vehicle_id"],)).fetchone()
        if car: d["vehicle"]=dict(car)
    if location_allowed and row["status"] in ASSIGNED and driver and driver["lat"] is not None and driver["lng"] is not None:
        d["driver_location"]={"lat":driver["lat"],"lng":driver["lng"],"updated_at":driver["location_at"]}
    return d

def event(conn, ride_id, actor_id, status):
    conn.execute("INSERT INTO ride_events VALUES(?,?,?,?,?)",(uid(),ride_id,actor_id,status,now()))
    ride_status_notification(conn,ride_id,status)

def audit(conn, actor_id, action, target_id, detail=""):
    conn.execute("INSERT INTO audit_events VALUES(?,?,?,?,?,?)",(uid(),actor_id,action,target_id,detail,now()))

def can_view_ride(conn, user, row):
    return (user["role"]=="admin" or user["id"] in (row["rider_id"],row["driver_id"]) or
            (user["role"]=="fleet_owner" and user["approved"] and bool(conn.execute("SELECT id FROM fleets WHERE id=? AND owner_id=?",(row["fleet_id"],user["id"])).fetchone())))

def get_ride(conn,user,id):
    row=one(conn,"SELECT * FROM rides WHERE id=?",(id,),"Ride not found")
    if not can_view_ride(conn,user,row):
        fail(404,"Ride not found")
    return row

def eligible_driver(conn,user_id, *, require_online=True):
    row = one(conn, """SELECT u.approved,d.online,d.lat,d.lng,d.fleet_id,v.id AS vehicle_id,
        v.vehicle_type,v.status AS vehicle_status,f.status AS fleet_status
        FROM users u JOIN drivers d ON d.user_id=u.id
        LEFT JOIN vehicles v ON v.driver_id=d.user_id
        LEFT JOIN fleets f ON f.id=v.fleet_id
        WHERE u.id=? AND u.role='driver'""", (user_id,), "Driver not found")
    if not row["approved"]:
        fail(403,"Driver approval required")
    if not row["vehicle_id"] or row["vehicle_status"]!="active" or row["fleet_status"]!="active":
        fail(409,"An active assigned vehicle in an active fleet is required")
    if require_online and not row["online"]:
        fail(409,"Driver must be online")
    return row

def has_active_driver_ride(conn, user_id):
    return bool(conn.execute("SELECT 1 FROM rides WHERE driver_id=? AND status IN ('accepted','arrived','in_progress')",(user_id,)).fetchone())

def create_app(db_path=None,demo=None):
    store = Store(db_path or os.environ.get("RIDE_DB") or Path(__file__).parent/"data"/"ride.db")
    demo = os.environ.get("RIDE_DEMO")=="1" if demo is None else demo
    currency = os.environ.get("RIDE_CURRENCY","USD").strip().upper()
    if len(currency)!=3 or not currency.isalpha():
        raise RuntimeError("RIDE_CURRENCY must be a three-letter currency code")
    with store.connect() as conn:
        conn.executescript("""
          CREATE TABLE IF NOT EXISTS pricing(key TEXT PRIMARY KEY,value REAL NOT NULL);
          CREATE TABLE IF NOT EXISTS audit_events(id TEXT PRIMARY KEY,actor_id TEXT NOT NULL REFERENCES users(id),
            action TEXT NOT NULL,target_id TEXT,detail TEXT,created_at TEXT NOT NULL);
        """)
    if demo:
        store.seed_demo()
    app = FastAPI(title="RidePlatform API", version="1.0.0",
                  description="Local ride-hailing backend. Payment provider is simulated. Not a public service.")
    app.state.store=store; app.state.demo=demo
    routing=RoutingService(os.environ.get("RIDE_ROUTING_URL"),os.environ.get("RIDE_MAPBOX_PUBLIC_TOKEN"))
    zones=ServiceZones.from_env()
    def route_metrics(data):
        if not zones.contains(data.pickup.lat,data.pickup.lng): fail(422,"Pickup is outside configured service areas")
        if not zones.contains(data.dropoff.lat,data.dropoff.lng): fail(422,"Drop-off is outside configured service areas")
        try: return routing.route(data.pickup.lat,data.pickup.lng,data.dropoff.lat,data.dropoff.lng)
        except RoutingUnavailable: fail(503,"Configured road routing unavailable; try again later")
    # Restrict cross-origin access to explicit origins or development localhost.
    origins=[x.strip() for x in os.environ.get("RIDE_CORS_ORIGINS","").split(",") if x.strip()]
    app.add_middleware(CORSMiddleware, allow_origins=origins,
        allow_origin_regex=r"https?://(localhost|127\.0\.0\.1)(:\d+)?" if not origins else None,
        allow_methods=["GET","POST","PATCH","DELETE","OPTIONS"],
        allow_headers=["Authorization","Content-Type","Idempotency-Key","If-None-Match"], expose_headers=["ETag","Retry-After"], allow_credentials=False)
    api=APIRouter(prefix="/api/v1")
    security=HTTPBearer(auto_error=False)
    dummy_hash=hash_password(secrets.token_hex(32))
    ttl=60*60*24
    def current_user(credentials: Optional[HTTPAuthorizationCredentials]=Depends(security)):
        if not credentials or credentials.scheme.lower()!="bearer":
            fail(401,"Bearer token required")
        token=credentials.credentials
        if not 24 <= len(token) <= 200:
            fail(401,"Invalid session")
        with store.connect() as conn:
            row=conn.execute(
                "SELECT u.* FROM sessions s JOIN users u ON u.id=s.user_id WHERE s.token_hash=? AND s.expires_at>?",
                (token_digest(token),int(time.time()))).fetchone()
            if not row: fail(401,"Invalid or expired session")
            return public_user(row)
    def require_admin(user=Depends(current_user)):
        if user["role"]!="admin" or not user["approved"]:
            fail(403,"Admin role required")
        return user
    def require_driver(user=Depends(current_user)):
        if user["role"]!="driver":
            fail(403,"Driver role required")
        return user
    def require_rider(user=Depends(current_user)):
        if user["role"]!="rider" or not user["approved"]:
            fail(403,"Rider role required")
        return user
    def fleet_owner(user=Depends(current_user)):
        if user["role"]!="fleet_owner" or not user["approved"]:
            fail(403,"Approved fleet owner required")
        return user
    app.state.current_user=current_user; app.state.require_admin=require_admin

    def session(conn,user):
        token=secrets.token_urlsafe(40)
        ts=int(time.time())
        conn.execute("DELETE FROM sessions WHERE expires_at<=?",(ts,))
        conn.execute("INSERT INTO sessions VALUES(?,?,?,?)",(token_digest(token),user["id"],ts+ttl,now()))
        return {"access_token":token,"token_type":"bearer","user":public_user(user)}

    @app.get("/health")
    def health():
        with store.connect() as conn:
            conn.execute("SELECT 1").fetchone()
        return {"status":"ok","database":"sqlite","demo":demo,"payment_mode":"simulated","routing_mode":"road_provider" if routing.configured else "local_estimate","routing_provider":routing.provider,"service_zones_enabled":zones.enabled}

    @app.exception_handler(sqlite3.IntegrityError)
    async def integrity_error(request:Request, exc:sqlite3.IntegrityError):
        return JSONResponse(status_code=409,content={"detail":"The request conflicts with an existing record or active assignment."})

    @api.post("/auth/register",status_code=201)
    def register(data:m.Register):
        hp=hash_password(data.password)
        id=uid()
        with store.connect(write=True) as conn:
            if conn.execute("SELECT 1 FROM users WHERE email=?",(data.email,)).fetchone():
                fail(409,"Email already registered")
            conn.execute("INSERT INTO users VALUES(?,?,?,?,?,?,?,?)",
                         (id,data.name,data.email,data.phone,data.role,hp,int(data.role=="rider"),now()))
            if data.role=="driver":
                conn.execute("INSERT INTO drivers(user_id) VALUES(?)",(id,))
            if data.role in ("driver","fleet_owner","courier","merchant"):
                for admin in conn.execute("SELECT id FROM users WHERE role='admin' AND approved=1"):
                    notify(conn,admin["id"],"account_approval","Account pending approval","A new operator account awaits review. Open the admin console.",event_key=f"account:pending:{id}")
            return session(conn,one(conn,"SELECT * FROM users WHERE id=?",(id,)))
    @api.post("/auth/login")
    def login(data:m.Login,request:Request):
        ip=request.client.host if request.client else "unknown"
        key=token_digest(data.email+"|"+ip)
        ts=int(time.time())
        with store.connect() as conn:
            f=conn.execute("SELECT * FROM login_failures WHERE key=?",(key,)).fetchone()
            if f and ts-f["window_start"]<600 and f["failures"]>=8:
                fail(429,"Too many login attempts; try later")
            row=conn.execute("SELECT * FROM users WHERE email=?",(data.email,)).fetchone()
        valid=verify_password(data.password,row["password_hash"] if row else dummy_hash) and row is not None
        if not valid:
            with store.connect(write=True) as conn:
                previous=conn.execute("SELECT * FROM login_failures WHERE key=?",(key,)).fetchone()
                if previous and ts-previous["window_start"]<600:
                    conn.execute("UPDATE login_failures SET failures=failures+1 WHERE key=?",(key,))
                else:
                    conn.execute("INSERT INTO login_failures(key,failures,window_start) VALUES(?,1,?) ON CONFLICT(key) DO UPDATE SET failures=1,window_start=excluded.window_start",(key,ts))
            fail(401,"Invalid email or password")
        with store.connect(write=True) as conn:
            conn.execute("DELETE FROM login_failures WHERE key=?",(key,))
            fresh=one(conn,"SELECT * FROM users WHERE id=?",(row["id"],))
            if fresh["password_hash"]!=row["password_hash"]:
                fail(401,"Invalid email or password")
            return session(conn,fresh)
    @api.post("/auth/logout", status_code=204)
    def logout(user=Depends(current_user), credentials:HTTPAuthorizationCredentials=Depends(security)):
        with store.connect(write=True) as conn:
            conn.execute("DELETE FROM sessions WHERE token_hash=?",(token_digest(credentials.credentials),))
        return Response(status_code=204)
    @api.get("/me")
    def me(user=Depends(current_user)): return user
    @api.patch("/me")
    def edit_me(data:m.ProfilePatch,user=Depends(current_user)):
        with store.connect(write=True) as conn:
            if "name" in data.model_fields_set:
                if data.name is None: fail(422,"Name cannot be null")
                conn.execute("UPDATE users SET name=? WHERE id=?",(data.name,user["id"]))
            if "phone" in data.model_fields_set:
                conn.execute("UPDATE users SET phone=? WHERE id=?",(data.phone,user["id"]))
            return public_user(one(conn,"SELECT * FROM users WHERE id=?",(user["id"],)))
    @api.post("/auth/change-password",status_code=204)
    def change_password(data:m.PasswordChange,user=Depends(current_user)):
        with store.connect() as conn:
            u=one(conn,"SELECT password_hash FROM users WHERE id=?",(user["id"],))
        if not verify_password(data.current_password,u["password_hash"]):
            fail(401,"Invalid current password")
        hashed=hash_password(data.new_password)
        with store.connect(write=True) as conn:
            cur=conn.execute("UPDATE users SET password_hash=? WHERE id=? AND password_hash=?",(hashed,user["id"],u["password_hash"]))
            if cur.rowcount!=1: fail(409,"Password changed; sign in again")
            conn.execute("DELETE FROM sessions WHERE user_id=?",(user["id"],))
        return Response(status_code=204)

    @api.get("/service-zones")
    def service_zones(user=Depends(current_user)):
        return zones.policy

    @api.post("/rides/estimate")
    def estimate_ride(data:m.RideRequest,user=Depends(current_user)):
        metrics=route_metrics(data)
        with store.connect() as conn: return {**estimate(data,conn,currency,metrics),"routing_provider":routing.provider,"service_zones_enabled":zones.enabled}
    @api.post("/rides",status_code=201)
    def request_ride(data:m.RideRequest,user=Depends(require_rider)):
        id=uid(); ts=now(); metrics=route_metrics(data)
        with store.connect(write=True) as conn:
            if conn.execute("SELECT 1 FROM rides WHERE rider_id=? AND status IN ('requested','accepted','arrived','in_progress')",(user["id"],)).fetchone():
                fail(409,"Rider already has an active ride")
            p=estimate(data,conn,currency,metrics)
            conn.execute("""INSERT INTO rides(id,rider_id,status,pickup_address,pickup_lat,pickup_lng,
              dropoff_address,dropoff_lat,dropoff_lng,vehicle_type,distance_km,duration_min,fare_cents,currency,created_at,updated_at)
              VALUES(?,?,'requested',?,?,?,?,?,?,?,?,?,?,?,?,?)""",
              (id,user["id"],data.pickup.address,data.pickup.lat,data.pickup.lng,data.dropoff.address,data.dropoff.lat,data.dropoff.lng,
               data.vehicle_type,p["distance_km"],p["duration_min"],p["fare_cents"],currency,ts,ts))
            event(conn,id,user["id"],"requested")
            return ride_view(conn,one(conn,"SELECT * FROM rides WHERE id=?",(id,)))
    @api.get("/rides")
    def list_rides(user=Depends(current_user)):
        with store.connect() as conn:
            if user["role"]=="admin": rows=conn.execute("SELECT * FROM rides ORDER BY created_at DESC LIMIT 500")
            elif user["role"]=="fleet_owner":
                rows=conn.execute("SELECT r.* FROM rides r JOIN fleets f ON r.fleet_id=f.id WHERE f.owner_id=? ORDER BY r.created_at DESC LIMIT 500",(user["id"],)) if user["approved"] else []
            else:
                rows=conn.execute("SELECT * FROM rides WHERE rider_id=? OR driver_id=? ORDER BY created_at DESC LIMIT 500",(user["id"],user["id"]))
            return [ride_view(conn,r) for r in rows]
    @api.get("/rides/{id}")
    def read_ride(id:str,user=Depends(current_user)):
        with store.connect() as conn: return ride_view(conn,get_ride(conn,user,id))
    @api.post("/rides/{id}/decline")
    def decline_ride(id:str,user=Depends(require_driver)):
        with store.connect(write=True) as conn:
            previous=conn.execute("SELECT created_at FROM ride_declines WHERE ride_id=? AND driver_id=?",(id,user["id"])).fetchone()
            if previous:
                return {"ride_id":id,"declined":True,"created_at":previous["created_at"]}
            d=eligible_driver(conn,user["id"])
            r=one(conn,"SELECT * FROM rides WHERE id=?",(id,),"Ride not found")
            if r["status"]!="requested" or r["vehicle_type"]!=d["vehicle_type"]:
                fail(404,"Ride not available")
            if d["lat"] is not None and haversine(d["lat"],d["lng"],r["pickup_lat"],r["pickup_lng"])>50:
                fail(404,"Ride not available")
            if has_active_driver_ride(conn,user["id"]): fail(409,"Driver already has an active ride")
            ts=now()
            conn.execute("INSERT INTO ride_declines(ride_id,driver_id,created_at) VALUES(?,?,?)",(id,user["id"],ts))
            return {"ride_id":id,"declined":True,"created_at":ts}


    @api.post("/rides/{id}/accept")
    def accept_ride(id:str,user=Depends(require_driver)):
        with store.connect(write=True) as conn:
            d=eligible_driver(conn,user["id"])
            r=one(conn,"SELECT * FROM rides WHERE id=?",(id,),"Ride not found")
            if r["status"]=="accepted" and r["driver_id"]==user["id"]:
                return ride_view(conn,r)
            if r["status"]!="requested": fail(409,"Ride no longer available")
            if conn.execute("SELECT 1 FROM ride_declines WHERE ride_id=? AND driver_id=?",(id,user["id"])).fetchone():
                fail(409,"Ride was declined by this driver")
            if r["vehicle_type"]!=d["vehicle_type"]: fail(409,"Vehicle type not eligible")
            if d["lat"] is not None and haversine(d["lat"],d["lng"],r["pickup_lat"],r["pickup_lng"])>50:
                fail(409,"Pickup outside dispatch radius")
            if has_active_driver_ride(conn,user["id"]): fail(409,"Driver already has an active ride")
            ts=now()
            conn.execute("UPDATE rides SET status='accepted',driver_id=?,fleet_id=?,vehicle_id=?,accepted_at=?,updated_at=? WHERE id=?",
                         (user["id"],d["fleet_id"],d["vehicle_id"],ts,ts,id))
            event(conn,id,user["id"],"accepted")
            return ride_view(conn,one(conn,"SELECT * FROM rides WHERE id=?",(id,)))
    def transition(id,user,previous,target,stamp):
        with store.connect(write=True) as conn:
            r=get_ride(conn,user,id)
            if r["driver_id"]!=user["id"]: fail(403,"Assigned driver required")
            if r["status"]==target: return ride_view(conn,r)
            if r["status"]!=previous: fail(409,f"Cannot change ride from {r['status']} to {target}")
            ts=now()
            conn.execute(f"UPDATE rides SET status=?,{stamp}=?,updated_at=? WHERE id=?",(target,ts,ts,id))
            event(conn,id,user["id"],target)
            return ride_view(conn,one(conn,"SELECT * FROM rides WHERE id=?",(id,)))
    @api.post("/rides/{id}/arrive")
    def arrive(id:str,user=Depends(require_driver)): return transition(id,user,"accepted","arrived","arrived_at")
    @api.post("/rides/{id}/start")
    def start(id:str,user=Depends(require_driver)): return transition(id,user,"arrived","in_progress","started_at")
    @api.post("/rides/{id}/complete")
    def complete(id:str,user=Depends(require_driver)): return transition(id,user,"in_progress","completed","completed_at")
    @api.post("/rides/{id}/cancel")
    def cancel_ride(id:str,data:m.Cancel|None=None,user=Depends(current_user)):
        with store.connect(write=True) as conn:
            r=get_ride(conn,user,id)
            if user["role"]!="admin" and user["id"] not in (r["rider_id"],r["driver_id"]): fail(403,"Ride participant required")
            if r["status"]=="cancelled": return ride_view(conn,r)
            if r["status"]=="completed" or (r["status"]=="in_progress" and user["id"]==r["rider_id"]):
                fail(409,"Cannot cancel in the current ride state")
            conn.execute("UPDATE rides SET status='cancelled',cancel_reason=?,cancelled_by=?,updated_at=? WHERE id=?",
                         (data.reason if data else None,user["id"],now(),id))
            event(conn,id,user["id"],"cancelled")
            return ride_view(conn,one(conn,"SELECT * FROM rides WHERE id=?",(id,)))
    @api.post("/rides/{id}/rating",status_code=201)
    def rate(id:str,data:m.Rating,user=Depends(current_user)):
        with store.connect(write=True) as conn:
            r=get_ride(conn,user,id)
            if user["id"] not in (r["rider_id"],r["driver_id"]): fail(403,"Ride participant required")
            if r["status"]!="completed": fail(409,"Ride must be completed")
            target=r["driver_id"] if user["id"]==r["rider_id"] else r["rider_id"]
            rating_id=uid()
            conn.execute("INSERT INTO ratings VALUES(?,?,?,?,?,?,?)",
                         (rating_id,id,user["id"],target,data.stars,data.comment,now()))
            return {"id":rating_id,"ride_id":id,"stars":data.stars,"comment":data.comment}
    @api.get("/rides/{id}/events")
    def events(id:str,user=Depends(current_user)):
        with store.connect() as conn:
            get_ride(conn,user,id)
            return [dict(r) for r in conn.execute("SELECT * FROM ride_events WHERE ride_id=? ORDER BY created_at,rowid",(id,))]
    @api.get("/rides/{id}/messages")
    def messages(id:str,user=Depends(current_user)):
        with store.connect() as conn:
            r=get_ride(conn,user,id)
            if user["id"] not in (r["rider_id"],r["driver_id"]) and user["role"]!="admin": fail(403,"Ride participant required")
            return [dict(r) for r in conn.execute("SELECT * FROM ride_messages WHERE ride_id=? ORDER BY created_at,rowid LIMIT 1000",(id,))]
    @api.post("/rides/{id}/messages",status_code=201)
    def post_message(id:str,data:m.Message,user=Depends(current_user)):
        with store.connect(write=True) as conn:
            r=get_ride(conn,user,id)
            if user["id"] not in (r["rider_id"],r["driver_id"]) or r["status"] not in ASSIGNED:
                fail(403,"Only active assigned ride participants may send messages")
            d={"id":uid(),"ride_id":id,"sender_id":user["id"],"text":data.text,"created_at":now()}
            conn.execute("INSERT INTO ride_messages VALUES(?,?,?,?,?)",tuple(d.values()))
            ride_message_notification(conn,id,user["id"],d["id"])
            return d
    @api.get("/rides/{id}/receipt")
    def receipt(id:str,user=Depends(current_user)):
        with store.connect() as conn:
            r=get_ride(conn,user,id)
            if r["status"]!="completed": fail(409,"Ride incomplete")
            return {**ride_view(conn,r),"receipt_type":"ride_fare","settlement_status":"See payment receipt"}

    @api.get("/driver/profile")
    def profile(user=Depends(require_driver)):
        with store.connect() as conn: return driver_profile(conn,user["id"])
    @api.post("/driver/location")
    def set_location(data:m.Position,user=Depends(require_driver)):
        if not user["approved"]: fail(403,"Driver approval required")
        with store.connect(write=True) as conn:
            conn.execute("UPDATE drivers SET lat=?,lng=?,location_at=? WHERE user_id=?",(data.lat,data.lng,now(),user["id"]))
            dispatch_notifications(conn,driver_id=user["id"])
            return driver_profile(conn,user["id"])
    @api.post("/driver/availability")
    def set_online(data:m.Online,user=Depends(require_driver)):
        with store.connect(write=True) as conn:
            if data.online: eligible_driver(conn,user["id"],require_online=False)
            elif has_active_driver_ride(conn,user["id"]): fail(409,"Complete or cancel active ride before going offline")
            conn.execute("UPDATE drivers SET online=? WHERE user_id=?",(int(data.online),user["id"]))
            if data.online: dispatch_notifications(conn,driver_id=user["id"])
            return driver_profile(conn,user["id"])
    @api.get("/driver/requests")
    def requests(user=Depends(require_driver)):
        with store.connect() as conn:
            try: d=eligible_driver(conn,user["id"])
            except HTTPException as e:
                if e.status_code==409: return []
                raise
            if has_active_driver_ride(conn,user["id"]): return []
            rows=conn.execute("SELECT r.* FROM rides r WHERE r.status='requested' AND r.vehicle_type=? AND NOT EXISTS(SELECT 1 FROM ride_declines rd WHERE rd.ride_id=r.id AND rd.driver_id=?) ORDER BY r.created_at LIMIT 200",(d["vehicle_type"],user["id"])).fetchall()
            if d["lat"] is not None:
                rows=sorted((r for r in rows if haversine(d["lat"],d["lng"],r["pickup_lat"],r["pickup_lng"])<=50),
                            key=lambda r:haversine(d["lat"],d["lng"],r["pickup_lat"],r["pickup_lng"]))
            return [ride_view(conn,r) for r in rows]
    @api.get("/driver/earnings")
    def earnings(user=Depends(require_driver)):
        with store.connect() as conn:
            r=conn.execute("""SELECT COUNT(*) n,COALESCE(SUM(fare_cents),0) total,
                COALESCE(SUM(CASE WHEN substr(completed_at,1,10)=? THEN fare_cents ELSE 0 END),0) today
                FROM rides WHERE driver_id=? AND status='completed' AND currency=?""",
                (now()[:10],user["id"],currency)).fetchone()
            return {"total_cents":int(r["total"]*0.8),"today_cents":int(r["today"]*0.8),
                    "trip_count":r["n"],"currency":currency,"settled":False,"driver_share":0.8}
    @api.post("/driver/fleet-consent")
    def consent(data:m.Enrollment,user=Depends(require_driver)):
        with store.connect(write=True) as conn:
            one(conn,"SELECT id FROM fleets WHERE id=? AND status='active'",(data.fleet_id,),"Active fleet not found")
            conn.execute("UPDATE drivers SET consent_fleet_id=? WHERE user_id=?",(data.fleet_id,user["id"]))
            return driver_profile(conn,user["id"])

    @api.get("/places")
    def places(user=Depends(current_user)):
        with store.connect() as conn: return [dict(r) for r in conn.execute("SELECT * FROM places WHERE user_id=? ORDER BY created_at DESC",(user["id"],))]
    @api.post("/places",status_code=201)
    def add_place(data:m.Place,user=Depends(current_user)):
        d={"id":uid(),"user_id":user["id"],"label":data.label,"address":data.address,"lat":data.lat,"lng":data.lng,"created_at":now()}
        with store.connect(write=True) as conn:
            conn.execute("INSERT INTO places VALUES(?,?,?,?,?,?,?)",tuple(d.values()))
        return d
    @api.delete("/places/{id}",status_code=204)
    def remove_place(id:str,user=Depends(current_user)):
        with store.connect(write=True) as conn:
            cur=conn.execute("DELETE FROM places WHERE id=? AND user_id=?",(id,user["id"]))
            if cur.rowcount!=1: fail(404,"Place not found")
        return Response(status_code=204)
    def add_ticket(conn,user,data):
        if data.ride_id:
            get_ride(conn,user,data.ride_id)
        d={"id":uid(),"user_id":user["id"],"ride_id":data.ride_id,"subject":data.subject,"message":data.message,
           "category":data.category,"status":"open","response":None,"created_at":now(),"updated_at":now()}
        conn.execute("INSERT INTO support VALUES(?,?,?,?,?,?,?,?,?,?)",tuple(d.values()))
        support_received_notification(conn,d)
        return d
    @api.get("/support")
    def support(user=Depends(current_user)):
        with store.connect() as conn:
            return [dict(r) for r in conn.execute("SELECT * FROM support WHERE user_id=? ORDER BY created_at DESC",(user["id"],))]
    @api.post("/support",status_code=201)
    def ticket(data:m.Ticket,user=Depends(current_user)):
        with store.connect(write=True) as conn: return add_ticket(conn,user,data)
    @api.post("/rides/{id}/safety",status_code=201)
    def safety(id:str,data:m.Safety,user=Depends(current_user)):
        with store.connect(write=True) as conn:
            r=get_ride(conn,user,id)
            if user["id"] not in (r["rider_id"],r["driver_id"]): fail(403,"Ride participant required")
            msg=data.message
            if data.lat is not None and data.lng is not None: msg+=f" [Location: {data.lat}, {data.lng}]"
            return {**add_ticket(conn,user,m.Ticket(subject="Safety concern",message=msg,ride_id=id,category="safety")),
                    "emergency_dispatch":False}

    from operations import register_operations
    register_operations(api,store,current_user,require_admin,fleet_owner,currency)
    register_notification_routes(api,store,current_user)

    from payments import PaymentService, register_routes
    payment_service=PaymentService(str(store.path))
    app.state.payment_service=payment_service
    from staff import register_staff_routes
    register_staff_routes(api,store,current_user,require_admin,currency,payment_service)
    from delivery import register_delivery_routes
    register_delivery_routes(api,store,current_user,require_admin,currency,demo=demo)
    from merchant import register_merchant_routes
    register_merchant_routes(api,store,current_user,require_admin,currency,demo=demo)
    from business import register_business_routes
    register_business_routes(api,store,current_user,require_admin,currency,route_metrics,demo=demo)
    from live_sync import register_sync_routes
    register_sync_routes(api,store,current_user)
    app.include_router(api)
    register_routes(app,payment_service,current_user,require_admin)
    return app

# ASGI entry point. Environment configuration is read when this module is imported.
app=create_app()















