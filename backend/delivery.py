"""Persistent local courier/delivery domain for RidePlatform.

No delivery, payment, messaging or proof media provider is contacted. Optional
configured routing is shared with the ride service. All job state transitions
are transactional; precise contact and tracking information is participant-scoped.
"""
from __future__ import annotations

import hashlib
import hmac
import json
import math
import os
import secrets
import sqlite3
import time
from datetime import datetime, timezone
from typing import Annotated, Literal

from fastapi import Depends, Header, HTTPException, Query
from pydantic import Field, StringConstraints, model_validator

from models import Input, Location, Position
from notifications import notify
from routing import RoutingService, RoutingUnavailable
from service_zones import ServiceZones
from storage import now, uid


SENDER_ROLES = {"rider", "merchant", "business_manager", "business_member"}
ACTIVE = ("accepted", "picked_up", "in_transit")
TERMINAL = ("delivered", "cancelled")
SIZE_LIMITS = {"small": 5, "medium": 20, "large": 50}
MODE_LIMITS = {"bike": {"small"}, "car": {"small", "medium"}, "van": set(SIZE_LIMITS)}
QUOTE_TTL = 600
LOCATION_TTL = 300
PIN_ATTEMPTS = 5
DISPATCH_RADIUS_KM = 50
MAX_DELIVERY_KM = 150

SCHEMA = """
CREATE TABLE IF NOT EXISTS courier_profiles(
 user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
 online INTEGER NOT NULL DEFAULT 0 CHECK(online IN (0,1)),
 vehicle_mode TEXT NOT NULL DEFAULT 'car' CHECK(vehicle_mode IN ('bike','car','van')),
 lat REAL, lng REAL, location_at TEXT, location_epoch INTEGER
);
CREATE TABLE IF NOT EXISTS delivery_quotes(
 id TEXT PRIMARY KEY, sender_id TEXT NOT NULL REFERENCES users(id),
 fingerprint TEXT NOT NULL, distance_km REAL NOT NULL, duration_min INTEGER NOT NULL,
 fare_cents INTEGER NOT NULL, courier_earnings_cents INTEGER NOT NULL,
 currency TEXT NOT NULL, route_source TEXT NOT NULL, created_at TEXT NOT NULL,
 expires_epoch INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS delivery_quotes_expiry_idx ON delivery_quotes(expires_epoch);
CREATE TABLE IF NOT EXISTS delivery_jobs(
 id TEXT PRIMARY KEY, sender_id TEXT NOT NULL REFERENCES users(id),
 courier_id TEXT REFERENCES users(id), quote_id TEXT UNIQUE REFERENCES delivery_quotes(id),
 idempotency_key TEXT, request_fingerprint TEXT NOT NULL,
 status TEXT NOT NULL CHECK(status IN ('requested','accepted','picked_up','in_transit','delivered','cancelled')),
 pickup_address TEXT NOT NULL, pickup_lat REAL NOT NULL, pickup_lng REAL NOT NULL,
 dropoff_address TEXT NOT NULL, dropoff_lat REAL NOT NULL, dropoff_lng REAL NOT NULL,
 sender_name TEXT NOT NULL, sender_phone TEXT,
 recipient_name TEXT NOT NULL, recipient_phone TEXT,
 package_size TEXT NOT NULL CHECK(package_size IN ('small','medium','large')),
 weight_kg REAL NOT NULL CHECK(weight_kg>0 AND weight_kg<=50), package_note TEXT,
 contactless INTEGER NOT NULL CHECK(contactless IN (0,1)),
 distance_km REAL NOT NULL, duration_min INTEGER NOT NULL,
 fare_cents INTEGER NOT NULL CHECK(fare_cents>=0),
 courier_earnings_cents INTEGER NOT NULL CHECK(courier_earnings_cents>=0),
 currency TEXT NOT NULL, route_source TEXT NOT NULL,
 created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
 accepted_at TEXT, picked_up_at TEXT, in_transit_at TEXT, delivered_at TEXT, cancelled_at TEXT,
 cancel_reason TEXT, cancelled_by TEXT REFERENCES users(id),
 proof_salt TEXT, proof_hash TEXT, proof_attempts INTEGER NOT NULL DEFAULT 0,
 proof_method TEXT CHECK(proof_method IN ('pin','contactless')), proof_at TEXT,
 UNIQUE(sender_id,idempotency_key)
);
CREATE INDEX IF NOT EXISTS delivery_sender_idx ON delivery_jobs(sender_id,created_at DESC);
CREATE INDEX IF NOT EXISTS delivery_courier_idx ON delivery_jobs(courier_id,created_at DESC);
CREATE INDEX IF NOT EXISTS delivery_queue_idx ON delivery_jobs(status,created_at);
CREATE UNIQUE INDEX IF NOT EXISTS courier_one_active_delivery ON delivery_jobs(courier_id)
 WHERE courier_id IS NOT NULL AND status IN ('accepted','picked_up','in_transit');
CREATE TABLE IF NOT EXISTS delivery_events(
 id TEXT PRIMARY KEY, delivery_id TEXT NOT NULL REFERENCES delivery_jobs(id),
 actor_id TEXT NOT NULL REFERENCES users(id), status TEXT NOT NULL, created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS delivery_events_idx ON delivery_events(delivery_id,created_at);
CREATE TABLE IF NOT EXISTS delivery_declines(
 delivery_id TEXT NOT NULL REFERENCES delivery_jobs(id),
 courier_id TEXT NOT NULL REFERENCES users(id), created_at TEXT NOT NULL,
 PRIMARY KEY(delivery_id,courier_id)
);
CREATE TABLE IF NOT EXISTS delivery_issues(
 id TEXT PRIMARY KEY, delivery_id TEXT NOT NULL REFERENCES delivery_jobs(id),
 reporter_id TEXT NOT NULL REFERENCES users(id),
 category TEXT NOT NULL CHECK(category IN ('recipient_unavailable','package_damaged','address_problem','safety','other')),
 note TEXT, status TEXT NOT NULL CHECK(status IN ('open','resolved')),
 created_at TEXT NOT NULL, updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS delivery_issues_idx ON delivery_issues(delivery_id,created_at);
"""


class QuoteRequest(Input):
    pickup: Location
    dropoff: Location
    package_size: Literal["small", "medium", "large"] = "small"
    weight_kg: Annotated[float, Field(gt=0, le=50, allow_inf_nan=False)] = 1

    @model_validator(mode="after")
    def validate_weight(self):
        if self.weight_kg > SIZE_LIMITS[self.package_size]:
            raise ValueError("Parcel weight exceeds selected package size limit")
        return self


Name = Annotated[str, StringConstraints(min_length=1, max_length=120)]
Phone = Annotated[str, StringConstraints(min_length=1, max_length=32)]
Note = Annotated[str, StringConstraints(max_length=500)]


class DeliveryCreate(QuoteRequest):
    quote_id: Annotated[str, StringConstraints(min_length=1, max_length=64)] | None = None
    recipient_name: Name
    recipient_phone: Phone | None = None
    sender_name: Name | None = None
    sender_phone: Phone | None = None
    package_note: Note | None = None
    contactless: bool = False


class CourierAvailability(Input):
    online: bool
    vehicle_mode: Literal["bike", "car", "van"] | None = None


class Proof(Input):
    proof_method: Literal["pin", "contactless"]
    pin: Annotated[str, StringConstraints(pattern=r"^[0-9]{6}$")] | None = None

    @model_validator(mode="after")
    def validate_pin(self):
        if self.proof_method == "pin" and self.pin is None:
            raise ValueError("A six-digit recipient PIN is required")
        if self.proof_method == "contactless" and self.pin is not None:
            raise ValueError("Contactless proof must not include a PIN")
        return self


class Cancel(Input):
    reason: Note | None = None


class DeliveryIssue(Input):
    category: Literal["recipient_unavailable", "package_damaged", "address_problem", "safety", "other"]
    note: Note | None = None


class IssueUpdate(Input):
    status: Literal["open", "resolved"]


def fail(status: int, detail: str):
    raise HTTPException(status, detail)


def fingerprint(value) -> str:
    encoded = json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return hashlib.sha256(encoded.encode()).hexdigest()


def quote_fingerprint(data: QuoteRequest):
    return fingerprint({
        "pickup": data.pickup.model_dump(mode="json"),
        "dropoff": data.dropoff.model_dump(mode="json"),
        "package_size": data.package_size,
        "weight_kg": data.weight_kg,
    })


def utc_at(epoch):
    return datetime.fromtimestamp(epoch, timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")


def distance_km(a, b, c, d):
    p1, p2 = math.radians(a), math.radians(c)
    dl, dp = math.radians(d-b), p2-p1
    x = math.sin(dp/2)**2 + math.cos(p1)*math.cos(p2)*math.sin(dl/2)**2
    return 6371.0088 * 2 * math.asin(math.sqrt(max(0, min(1, x))))


def pin_digest(pin, salt):
    return hashlib.pbkdf2_hmac("sha256", pin.encode("ascii"), bytes.fromhex(salt), 100000).hex()


def new_pin():
    value = f"{secrets.randbelow(1000000):06d}"
    salt = secrets.token_hex(16)
    return value, salt, pin_digest(value, salt)


def approved_role(user, roles):
    if not user.get("approved") or user.get("role") not in roles:
        fail(403, "Approved account with the required role is needed")


def quote_metrics(data, currency, routing, zones):
    if not zones.contains(data.pickup.lat, data.pickup.lng):
        fail(422, "Pickup is outside configured service areas")
    if not zones.contains(data.dropoff.lat, data.dropoff.lng):
        fail(422, "Drop-off is outside configured service areas")
    straight = distance_km(data.pickup.lat, data.pickup.lng, data.dropoff.lat, data.dropoff.lng)
    if straight > MAX_DELIVERY_KM:
        fail(422, "Parcel exceeds the local delivery distance limit")
    try:
        actual = routing.route(data.pickup.lat, data.pickup.lng, data.dropoff.lat, data.dropoff.lng)
    except RoutingUnavailable:
        fail(503, "Configured road routing unavailable; try again later")
    km, minutes = actual or (round(max(.1, straight*1.28), 2), max(5, math.ceil(straight*1.28/26*60+4)))
    if km > MAX_DELIVERY_KM:
        fail(422, "Route exceeds the local delivery distance limit")
    size_surcharge = {"small": 0, "medium": 225, "large": 550}[data.package_size]
    # Server-computed local quotes. No actual monetary charge or settled payout.
    fare = max(795, round(350 + km*125 + minutes*16 + size_surcharge + data.weight_kg*15))
    return {
        "distance_km": km, "duration_min": minutes, "fare_cents": fare,
        "courier_earnings_cents": fare*80//100, "currency": currency,
        "route_source": "road_provider" if actual else "local_estimate",
    }


def profile_row(conn, user_id):
    return conn.execute("SELECT cp.* FROM courier_profiles cp JOIN users u ON u.id=cp.user_id WHERE cp.user_id=? AND u.approved=1 AND u.role='courier'", (user_id,)).fetchone()


def ensure_profile(conn, user_id):
    conn.execute("INSERT OR IGNORE INTO courier_profiles(user_id) VALUES(?)", (user_id,))
    return profile_row(conn, user_id)


def active_job(conn, user_id):
    return conn.execute(
        "SELECT id FROM delivery_jobs WHERE courier_id=? AND status IN ('accepted','picked_up','in_transit')",
        (user_id,),
    ).fetchone()


def location_view(row):
    if not row or not row["online"] or row["lat"] is None or row["lng"] is None:
        return None
    if row["location_epoch"] is None or int(time.time()) - row["location_epoch"] > LOCATION_TTL:
        return None
    return {"lat": row["lat"], "lng": row["lng"], "updated_at": row["location_at"]}


def profile_view(conn, user):
    row = profile_row(conn, user["id"])
    active = active_job(conn, user["id"])
    return {
        **{k: user.get(k) for k in ("id", "name", "email", "role", "phone", "approved")},
        "online": bool(row["online"]) if row else False,
        "vehicle_mode": row["vehicle_mode"] if row else "car",
        "location": location_view(row),
        "active_delivery_id": active["id"] if active else None,
    }


def get_row(conn, job_id):
    row = conn.execute("SELECT * FROM delivery_jobs WHERE id=?", (job_id,)).fetchone()
    if row is None:
        fail(404, "Delivery not found")
    return row


def can_view(user, row):
    return bool(user.get("approved") and (
        user["id"] in (row["sender_id"], row["courier_id"]) or user["role"] == "admin"
    ))


def scoped_row(conn, user, job_id):
    row = get_row(conn, job_id)
    if not can_view(user, row):
        fail(404, "Delivery not found")
    return row


def courier_offer_ok(conn, row, courier):
    if not courier or not courier["online"] or row["status"] != "requested":
        return False
    if row["package_size"] not in MODE_LIMITS[courier["vehicle_mode"]]:
        return False
    if active_job(conn, courier["user_id"]) is not None:
        return False
    if conn.execute("SELECT 1 FROM delivery_declines WHERE delivery_id=? AND courier_id=?",
                    (row["id"], courier["user_id"])).fetchone():
        return False
    loc = location_view(courier)
    return bool(loc and distance_km(loc["lat"], loc["lng"], row["pickup_lat"], row["pickup_lng"]) <= DISPATCH_RADIUS_KM)


def endpoint(row, prefix, exact):
    if exact:
        return {"address": row[prefix+"_address"], "lat": row[prefix+"_lat"], "lng": row[prefix+"_lng"]}
    # Coarse preview (~1 km), no names, exact street addresses or contact details.
    return {"address": "Approximate "+("pickup" if prefix == "pickup" else "drop-off")+" area",
            "lat": round(row[prefix+"_lat"], 2), "lng": round(row[prefix+"_lng"], 2)}


def job_view(conn, row, user, *, offer=False):
    sender = not offer and user["id"] == row["sender_id"]
    assigned = not offer and user["id"] == row["courier_id"]
    active = row["status"] in ACTIVE
    exact = sender or (assigned and active)
    courier = conn.execute("SELECT name FROM users WHERE id=?", (row["courier_id"],)).fetchone()
    result = {k: row[k] for k in (
        "id","status","package_size","weight_kg","distance_km","duration_min",
        "fare_cents","courier_earnings_cents","currency","route_source","created_at","updated_at",
        "accepted_at","picked_up_at","in_transit_at","delivered_at","cancelled_at",
    )}
    result.update({
        "sender_id": row["sender_id"] if sender or assigned or (not offer and user["role"]=="admin") else None,
        "courier_id": row["courier_id"] if not offer else None,
        "sender_name": row["sender_name"] if exact else None,
        "courier_name": courier["name"] if courier and (sender or assigned) else None,
        "pickup": endpoint(row, "pickup", exact),
        "dropoff": endpoint(row, "dropoff", exact),
        "recipient_name": row["recipient_name"] if exact else None,
        "recipient_phone": row["recipient_phone"] if exact else None,
        "sender_phone": row["sender_phone"] if exact else None,
        "package_note": row["package_note"] if exact else None,
        "contactless": bool(row["contactless"]),
        "cancel_reason": row["cancel_reason"] if sender or (assigned and row["cancelled_by"] == user["id"]) else None,
        "delivery_proof": ({"method": row["proof_method"], "verified_at": row["proof_at"],
                            "recipient_pin_verified": row["proof_method"]=="pin"}
                           if row["proof_method"] else None),
        "courier_location": location_view(profile_row(conn, row["courier_id"]))
                            if active and row["courier_id"] and (sender or assigned) else None,
        "payment_status": "not_processed",
        "approximate_locations": not exact,
    })
    return result


EVENT_TITLES = {
    "requested": "Delivery requested",
    "accepted": "Courier accepted delivery",
    "picked_up": "Parcel picked up",
    "in_transit": "Parcel in transit",
    "delivered": "Parcel delivered",
    "cancelled": "Delivery cancelled",
}


def dispatch_delivery_notices(conn, *, job_id=None, courier_id=None):
    """Idempotent in-app offer notices, without location, recipient or contact."""
    if job_id is not None:
        jobs=conn.execute("SELECT * FROM delivery_jobs WHERE id=? AND status='requested'",(job_id,)).fetchall()
    else:
        jobs=conn.execute("SELECT * FROM delivery_jobs WHERE status='requested' ORDER BY created_at LIMIT 1000").fetchall()
    if courier_id is not None:
        row=profile_row(conn,courier_id)
        profiles=[row] if row else []
    else:
        profiles=conn.execute("""SELECT cp.* FROM courier_profiles cp JOIN users u ON u.id=cp.user_id
          WHERE cp.online=1 AND u.approved=1 AND u.role='courier' AND cp.location_epoch>=?
          LIMIT 1000""",(int(time.time())-LOCATION_TTL,)).fetchall()
    for courier in profiles:
        if not location_view(courier) or active_job(conn,courier["user_id"]):
            continue
        for row in jobs:
            if courier_offer_ok(conn,row,courier):
                notify(conn,courier["user_id"],"delivery_offer","Available courier delivery",
                       "A parcel delivery is available in your dispatch area. Open your live queue to review it.",
                       event_key=f"delivery-offer:{row['id']}")



def record_event(conn, row, actor_id, status):
    conn.execute("INSERT INTO delivery_events VALUES(?,?,?,?,?)", (uid(), row["id"], actor_id, status, now()))
    # Private inbox only; no address, phone, proof PIN, recipient, or external notification.
    for user_id in {row["sender_id"], row["courier_id"]} - {None}:
        notify(conn, user_id, "delivery_"+status, EVENT_TITLES[status],
               "Open your delivery history to view current status.",
               event_key=f"delivery:{row['id']}:{status}")
    if status=='requested':
        dispatch_delivery_notices(conn,job_id=row['id'])
    elif status in TERMINAL and row['courier_id']:
        dispatch_delivery_notices(conn,courier_id=row['courier_id'])


def select_metrics(row):
    return {k: row[k] for k in ("distance_km","duration_min","fare_cents",
                                 "courier_earnings_cents","currency","route_source")}


def register_delivery_routes(api, store, current_user, require_admin, currency, demo=False):
    """Mount on the authenticated shared /api/v1 APIRouter before inclusion."""
    with store.connect() as conn:
        conn.executescript(SCHEMA)
    routing = RoutingService(os.environ.get("RIDE_ROUTING_URL"), os.environ.get("RIDE_MAPBOX_PUBLIC_TOKEN"))
    zones = ServiceZones.from_env()

    def sender_user(user=Depends(current_user)):
        approved_role(user, SENDER_ROLES)
        return user

    def courier_user(user=Depends(current_user)):
        approved_role(user, {"courier"})
        return user

    @api.post("/deliveries/quote")
    def create_quote(data: QuoteRequest, user=Depends(sender_user)):
        metrics = quote_metrics(data, currency, routing, zones)
        ident, expiry, ts = uid(), int(time.time())+QUOTE_TTL, now()
        with store.connect(write=True) as conn:
            # Remove expired unconsumed quotes; no raw address or PII is retained in quotes.
            conn.execute("""DELETE FROM delivery_quotes WHERE expires_epoch<? AND
               NOT EXISTS(SELECT 1 FROM delivery_jobs j WHERE j.quote_id=delivery_quotes.id)""",
               (int(time.time()),))
            conn.execute("""INSERT INTO delivery_quotes
                (id,sender_id,fingerprint,distance_km,duration_min,fare_cents,courier_earnings_cents,
                 currency,route_source,created_at,expires_epoch)
                VALUES(?,?,?,?,?,?,?,?,?,?,?)""",
                (ident,user["id"],quote_fingerprint(data),metrics["distance_km"],metrics["duration_min"],
                 metrics["fare_cents"],metrics["courier_earnings_cents"],metrics["currency"],
                 metrics["route_source"],ts,expiry))
        return {"quote_id": ident, **metrics, "expires_at": utc_at(expiry)}

    @api.post("/deliveries", status_code=201)
    def create_delivery(data: DeliveryCreate, user=Depends(sender_user),
                        idempotency_key: str | None = Header(default=None, alias="Idempotency-Key",
                                                            min_length=1, max_length=128)):
        req_fingerprint = fingerprint(data.model_dump(mode="json"))
        if idempotency_key:
            # Fast replay before optional provider calls. Repeat under write lock below.
            with store.connect() as conn:
                existing = conn.execute("SELECT * FROM delivery_jobs WHERE sender_id=? AND idempotency_key=?",
                                        (user["id"],idempotency_key)).fetchone()
                if existing:
                    if existing["request_fingerprint"] != req_fingerprint:
                        fail(409,"Idempotency key was used with different delivery details")
                    return {**job_view(conn,existing,user),"proof_code":None,"replayed":True}
        # Re-check zones even for preexisting quote; quoting does not grant authorization.
        if not zones.contains(data.pickup.lat,data.pickup.lng) or not zones.contains(data.dropoff.lat,data.dropoff.lng):
            fail(422,"Delivery address outside configured service areas")
        metrics = None if data.quote_id else quote_metrics(data, currency, routing, zones)
        code, salt, digest = new_pin()
        ident, ts = uid(), now()
        with store.connect(write=True) as conn:
            if idempotency_key:
                existing = conn.execute("SELECT * FROM delivery_jobs WHERE sender_id=? AND idempotency_key=?",
                                        (user["id"],idempotency_key)).fetchone()
                if existing:
                    if existing["request_fingerprint"] != req_fingerprint:
                        fail(409,"Idempotency key was used with different delivery details")
                    return {**job_view(conn,existing,user),"proof_code":None,"replayed":True}
            if data.quote_id:
                quote = conn.execute("SELECT * FROM delivery_quotes WHERE id=? AND sender_id=?",
                                     (data.quote_id,user["id"])).fetchone()
                if not quote:
                    fail(404,"Delivery quote not found")
                if quote["expires_epoch"] <= int(time.time()) or quote["fingerprint"] != quote_fingerprint(data):
                    fail(409,"Delivery quote expired or details changed; request a new quote")
                if conn.execute("SELECT 1 FROM delivery_jobs WHERE quote_id=?", (data.quote_id,)).fetchone():
                    fail(409,"Delivery quote was already booked")
                metrics = select_metrics(quote)
            assert metrics is not None
            conn.execute("""INSERT INTO delivery_jobs
                (id,sender_id,quote_id,idempotency_key,request_fingerprint,status,
                 pickup_address,pickup_lat,pickup_lng,dropoff_address,dropoff_lat,dropoff_lng,
                 sender_name,sender_phone,recipient_name,recipient_phone,package_size,weight_kg,
                 package_note,contactless,distance_km,duration_min,fare_cents,courier_earnings_cents,
                 currency,route_source,created_at,updated_at,proof_salt,proof_hash)
                VALUES(?,?,?,?,?,'requested',?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
                (ident,user["id"],data.quote_id,idempotency_key,req_fingerprint,
                 data.pickup.address,data.pickup.lat,data.pickup.lng,
                 data.dropoff.address,data.dropoff.lat,data.dropoff.lng,
                 data.sender_name or user["name"],data.sender_phone,data.recipient_name,data.recipient_phone,
                 data.package_size,data.weight_kg,data.package_note,int(data.contactless),
                 metrics["distance_km"],metrics["duration_min"],metrics["fare_cents"],
                 metrics["courier_earnings_cents"],metrics["currency"],metrics["route_source"],ts,ts,salt,digest))
            row=get_row(conn,ident)
            record_event(conn,row,user["id"],"requested")
            return {**job_view(conn,row,user),"proof_code":code,"replayed":False}

    @api.get("/deliveries")
    def list_deliveries(user=Depends(current_user), limit:int=Query(100,ge=1,le=200),
                        offset:int=Query(0,ge=0,le=10000)):
        if not user.get("approved"):
            fail(403,"Approved account required")
        with store.connect() as conn:
            if user["role"]=="admin":
                rows=conn.execute("SELECT * FROM delivery_jobs ORDER BY created_at DESC,id DESC LIMIT ? OFFSET ?",
                                  (limit,offset)).fetchall()
            elif user["role"] in SENDER_ROLES:
                rows=conn.execute("SELECT * FROM delivery_jobs WHERE sender_id=? ORDER BY created_at DESC,id DESC LIMIT ? OFFSET ?",
                                  (user["id"],limit,offset)).fetchall()
            elif user["role"]=="courier":
                rows=conn.execute("SELECT * FROM delivery_jobs WHERE courier_id=? ORDER BY created_at DESC,id DESC LIMIT ? OFFSET ?",
                                  (user["id"],limit,offset)).fetchall()
            else:
                fail(403,"Delivery account required")
            return [job_view(conn,row,user) for row in rows]

    @api.get("/deliveries/{delivery_id}")
    @api.get("/deliveries/{delivery_id}/tracking")
    def delivery_status(delivery_id:str,user=Depends(current_user)):
        with store.connect() as conn:
            return job_view(conn,scoped_row(conn,user,delivery_id),user)

    @api.get("/deliveries/{delivery_id}/events")
    def events(delivery_id:str,user=Depends(current_user)):
        with store.connect() as conn:
            scoped_row(conn,user,delivery_id)
            return [dict(row) for row in conn.execute(
                "SELECT id,status,created_at FROM delivery_events WHERE delivery_id=? ORDER BY rowid",
                (delivery_id,))]

    @api.get("/courier/profile")
    def get_profile(user=Depends(courier_user)):
        with store.connect() as conn:
            return profile_view(conn,user)

    @api.post("/courier/availability")
    def set_availability(data:CourierAvailability,user=Depends(courier_user)):
        with store.connect(write=True) as conn:
            row=ensure_profile(conn,user["id"])
            active=active_job(conn,user["id"])
            if active and (not data.online or data.vehicle_mode not in (None,row["vehicle_mode"])):
                fail(409,"Complete the active delivery before going offline or changing vehicle mode")
            mode=data.vehicle_mode or row["vehicle_mode"]
            conn.execute("""UPDATE courier_profiles SET online=?,vehicle_mode=?,
               lat=CASE WHEN ? THEN lat ELSE NULL END,lng=CASE WHEN ? THEN lng ELSE NULL END,
               location_at=CASE WHEN ? THEN location_at ELSE NULL END,
               location_epoch=CASE WHEN ? THEN location_epoch ELSE NULL END WHERE user_id=?""",
               (int(data.online),mode,int(data.online),int(data.online),int(data.online),int(data.online),user["id"]))
            return profile_view(conn,user)

    @api.post("/courier/location")
    def update_location(data:Position,user=Depends(courier_user)):
        with store.connect(write=True) as conn:
            row=profile_row(conn,user["id"])
            if not row or not row["online"]:
                fail(409,"Courier must be online to publish location")
            conn.execute("UPDATE courier_profiles SET lat=?,lng=?,location_at=?,location_epoch=? WHERE user_id=?",
                         (data.lat,data.lng,now(),int(time.time()),user["id"]))
            dispatch_delivery_notices(conn,courier_id=user['id'])
            return profile_view(conn,user)

    @api.get("/courier/requests")
    def pending_requests(user=Depends(courier_user),limit:int=Query(50,ge=1,le=100)):
        with store.connect() as conn:
            courier=profile_row(conn,user["id"])
            location=location_view(courier)
            if not location or active_job(conn,user["id"]):
                return []
            rows=conn.execute("SELECT * FROM delivery_jobs WHERE status='requested' ORDER BY created_at LIMIT 1000").fetchall()
            found=[row for row in rows if courier_offer_ok(conn,row,courier)]
            found.sort(key=lambda row: distance_km(location["lat"],location["lng"],row["pickup_lat"],row["pickup_lng"]))
            # Round proximity to whole kilometers; do not leak precise offer origin.
            result=[]
            for row in found[:limit]:
                view=job_view(conn,row,user,offer=True)
                view["pickup_distance_km"]=round(distance_km(location["lat"],location["lng"],row["pickup_lat"],row["pickup_lng"]))
                result.append(view)
            return result

    @api.post("/deliveries/{delivery_id}/accept")
    def accept(delivery_id:str,user=Depends(courier_user)):
        with store.connect(write=True) as conn:
            row=get_row(conn,delivery_id)
            if row["courier_id"]==user["id"] and row["status"]=="accepted":
                return job_view(conn,row,user)
            courier=profile_row(conn,user["id"])
            if not courier_offer_ok(conn,row,courier):
                fail(409,"Delivery no longer available, or courier is offline, busy, out of range, or vehicle mode unsuitable")
            ts=now()
            try:
                result=conn.execute("""UPDATE delivery_jobs SET courier_id=?,status='accepted',accepted_at=?,updated_at=?
                   WHERE id=? AND status='requested' AND courier_id IS NULL""",(user["id"],ts,ts,delivery_id))
            except sqlite3.IntegrityError:
                fail(409,"Courier already has an active delivery")
            if result.rowcount!=1:
                fail(409,"Delivery no longer available")
            row=get_row(conn,delivery_id)
            record_event(conn,row,user["id"],"accepted")
            return job_view(conn,row,user)

    @api.post("/deliveries/{delivery_id}/decline")
    def decline(delivery_id:str,user=Depends(courier_user)):
        with store.connect(write=True) as conn:
            row=get_row(conn,delivery_id)
            courier=profile_row(conn,user["id"])
            if conn.execute("SELECT 1 FROM delivery_declines WHERE delivery_id=? AND courier_id=?",
                            (delivery_id,user["id"])).fetchone():
                return {"declined":True}
            if not courier_offer_ok(conn,row,courier):
                fail(409,"Delivery offer unavailable")
            conn.execute("INSERT INTO delivery_declines VALUES(?,?,?)",(delivery_id,user["id"],now()))
            return {"declined":True}

    def transition(delivery_id,user,expected,target,stamp):
        with store.connect(write=True) as conn:
            row=scoped_row(conn,user,delivery_id)
            if row["courier_id"]!=user["id"]:
                fail(404,"Delivery not found")
            if row["status"]==target:
                return job_view(conn,row,user)
            if row["status"]!=expected:
                fail(409,"Invalid delivery state transition")
            ts=now()
            # stamp is chosen exclusively from constant route handlers below.
            conn.execute(f"UPDATE delivery_jobs SET status=?,{stamp}=?,updated_at=? WHERE id=?",
                         (target,ts,ts,delivery_id))
            row=get_row(conn,delivery_id)
            record_event(conn,row,user["id"],target)
            return job_view(conn,row,user)

    @api.post("/deliveries/{delivery_id}/pickup")
    def pickup(delivery_id:str,user=Depends(courier_user)):
        return transition(delivery_id,user,"accepted","picked_up","picked_up_at")

    @api.post("/deliveries/{delivery_id}/in-transit")
    @api.post("/deliveries/{delivery_id}/start")
    def in_transit(delivery_id:str,user=Depends(courier_user)):
        return transition(delivery_id,user,"picked_up","in_transit","in_transit_at")

    @api.post("/deliveries/{delivery_id}/deliver")
    @api.post("/deliveries/{delivery_id}/complete")
    def delivered(delivery_id:str,data:Proof,user=Depends(courier_user)):
        wrong=None
        with store.connect(write=True) as conn:
            row=scoped_row(conn,user,delivery_id)
            if row["courier_id"]!=user["id"]:
                fail(404,"Delivery not found")
            if row["status"]=="delivered":
                return job_view(conn,row,user)
            if row["status"]!="in_transit":
                fail(409,"Parcel must be in transit before delivery")
            if data.proof_method=="contactless":
                if not row["contactless"]:
                    fail(409,"Sender has not enabled contactless delivery")
            else:
                if row["proof_attempts"]>=PIN_ATTEMPTS:
                    fail(409,"PIN verification locked; sender must rotate the proof code")
                if not row["proof_salt"] or not row["proof_hash"]:
                    fail(409,"Sender must rotate the proof code")
                if not hmac.compare_digest(pin_digest(data.pin,row["proof_salt"]),row["proof_hash"]):
                    conn.execute("UPDATE delivery_jobs SET proof_attempts=proof_attempts+1 WHERE id=?",(delivery_id,))
                    wrong="Incorrect recipient PIN" if row["proof_attempts"]+1<PIN_ATTEMPTS else "PIN verification locked; sender must rotate the proof code"
            if wrong is None:
                ts=now()
                conn.execute("""UPDATE delivery_jobs SET status='delivered',delivered_at=?,updated_at=?,
                    proof_method=?,proof_at=?,proof_salt=NULL,proof_hash=NULL,proof_attempts=0 WHERE id=?""",
                    (ts,ts,data.proof_method,ts,delivery_id))
                row=get_row(conn,delivery_id)
                record_event(conn,row,user["id"],"delivered")
                return job_view(conn,row,user)
        # Commit failed-attempt counter before rejecting. Never echo the supplied PIN.
        fail(400 if wrong=="Incorrect recipient PIN" else 409,wrong)

    @api.post("/deliveries/{delivery_id}/proof-code")
    def rotate_code(delivery_id:str,user=Depends(sender_user)):
        code,salt,digest=new_pin()
        with store.connect(write=True) as conn:
            row=scoped_row(conn,user,delivery_id)
            if row["sender_id"]!=user["id"]:
                fail(404,"Delivery not found")
            if row["status"] in TERMINAL:
                fail(409,"Delivery is already closed")
            conn.execute("UPDATE delivery_jobs SET proof_salt=?,proof_hash=?,proof_attempts=0,updated_at=? WHERE id=?",
                         (salt,digest,now(),delivery_id))
            return {"delivery_id":delivery_id,"proof_code":code}

    @api.post("/deliveries/{delivery_id}/cancel")
    def cancel(delivery_id:str,data:Cancel=Cancel(),user=Depends(current_user)):
        with store.connect(write=True) as conn:
            row=scoped_row(conn,user,delivery_id)
            if row["status"]=="cancelled":
                return job_view(conn,row,user)
            if row["status"] not in ("requested","accepted"):
                fail(409,"Cannot cancel after pickup; report a delivery issue instead")
            ts=now()
            conn.execute("""UPDATE delivery_jobs SET status='cancelled',cancelled_at=?,updated_at=?,
                cancel_reason=?,cancelled_by=?,proof_salt=NULL,proof_hash=NULL,proof_attempts=0 WHERE id=?""",
                (ts,ts,data.reason,user["id"],delivery_id))
            row=get_row(conn,delivery_id)
            record_event(conn,row,user["id"],"cancelled")
            return job_view(conn,row,user)

    @api.get("/deliveries/{delivery_id}/receipt")
    def receipt(delivery_id:str,user=Depends(current_user)):
        with store.connect() as conn:
            row=scoped_row(conn,user,delivery_id)
            if row["status"]!="delivered":
                fail(409,"Delivery receipt available when completed")
            return {
                "delivery_id":row["id"],"fare_cents":row["fare_cents"],"currency":row["currency"],
                "distance_km":row["distance_km"],"duration_min":row["duration_min"],
                "delivered_at":row["delivered_at"],"payment_status":"not_processed",
                "courier_earnings_cents":row["courier_earnings_cents"],
            }

    @api.post("/deliveries/{delivery_id}/issues",status_code=201)
    def create_issue(delivery_id:str,data:DeliveryIssue,user=Depends(current_user)):
        with store.connect(write=True) as conn:
            row=scoped_row(conn,user,delivery_id)
            if user["id"] not in (row["sender_id"],row["courier_id"]):
                fail(403,"Delivery participant required")
            ident,ts=uid(),now()
            conn.execute("INSERT INTO delivery_issues VALUES(?,?,?,?,?,'open',?,?)",
                         (ident,delivery_id,user["id"],data.category,data.note,ts,ts))
            for admin in conn.execute("SELECT id FROM users WHERE role='admin' AND approved=1").fetchall():
                notify(conn,admin["id"],"delivery_issue","Delivery issue reported",
                       "A delivery support issue awaits review. This is not an emergency dispatch service.",
                       event_key=f"delivery-issue:{ident}")
            return {"id":ident,"delivery_id":delivery_id,"category":data.category,"note":data.note,
                    "status":"open","created_at":ts,"updated_at":ts}

    @api.get("/deliveries/{delivery_id}/issues")
    def get_issues(delivery_id:str,user=Depends(current_user)):
        with store.connect() as conn:
            scoped_row(conn,user,delivery_id)
            rows=conn.execute("""SELECT id,delivery_id,reporter_id,category,note,status,created_at,updated_at
                FROM delivery_issues WHERE delivery_id=? ORDER BY created_at DESC""",(delivery_id,)).fetchall()
            # Reporters and operations admins may read notes. Other participant sees category/status only.
            result=[]
            for row in rows:
                view=dict(row)
                if row["reporter_id"]!=user["id"] and user["role"]!="admin":
                    view["note"]=None
                result.append(view)
            return result

    @api.get("/courier/earnings")
    def courier_earnings(user=Depends(courier_user)):
        with store.connect() as conn:
            row=conn.execute("""SELECT COALESCE(SUM(courier_earnings_cents),0) total,
                COALESCE(SUM(CASE WHEN substr(delivered_at,1,10)=? THEN courier_earnings_cents ELSE 0 END),0) today,
                COUNT(*) n FROM delivery_jobs WHERE courier_id=? AND status='delivered' AND currency=?""",
                (now()[:10],user["id"],currency)).fetchone()
            return {"total_cents":row["total"],"today_cents":row["today"],"delivery_count":row["n"],"currency":currency,
                    "payout_status":"not_processed"}

    @api.get("/admin/deliveries")
    def admin_deliveries(user=Depends(require_admin),limit:int=Query(100,ge=1,le=200),
                         offset:int=Query(0,ge=0,le=10000)):
        with store.connect() as conn:
            rows=conn.execute("SELECT * FROM delivery_jobs ORDER BY created_at DESC,id DESC LIMIT ? OFFSET ?",
                              (limit,offset)).fetchall()
            return [job_view(conn,row,user) for row in rows]

    @api.get("/admin/delivery-dashboard")
    def admin_delivery_dashboard(user=Depends(require_admin)):
        with store.connect() as conn:
            stats={row["status"]:row["n"] for row in conn.execute(
                "SELECT status,COUNT(*) n FROM delivery_jobs GROUP BY status")}
            return {
                "status_counts":{status:stats.get(status,0) for status in EVENT_TITLES},
                "online_couriers":conn.execute("""SELECT COUNT(*) FROM courier_profiles cp
                    JOIN users u ON u.id=cp.user_id WHERE cp.online=1 AND u.approved=1 AND u.role='courier'""").fetchone()[0],
                "open_issues":conn.execute("SELECT COUNT(*) FROM delivery_issues WHERE status='open'").fetchone()[0],
                "gross_fare_cents":conn.execute("SELECT COALESCE(SUM(fare_cents),0) FROM delivery_jobs WHERE status='delivered' AND currency=?",(currency,)).fetchone()[0],
                "currency":currency,"payment_status":"not_processed",
            }

    @api.get("/admin/delivery-issues")
    def admin_issues(user=Depends(require_admin),limit:int=Query(100,ge=1,le=200)):
        with store.connect() as conn:
            return [dict(row) for row in conn.execute("SELECT * FROM delivery_issues ORDER BY created_at DESC LIMIT ?",(limit,))]

    @api.patch("/admin/delivery-issues/{issue_id}")
    def admin_update_issue(issue_id:str,data:IssueUpdate,user=Depends(require_admin)):
        with store.connect(write=True) as conn:
            row=conn.execute("SELECT * FROM delivery_issues WHERE id=?",(issue_id,)).fetchone()
            if not row:
                fail(404,"Delivery issue not found")
            ts=now()
            conn.execute("UPDATE delivery_issues SET status=?,updated_at=? WHERE id=?",(data.status,ts,issue_id))
            return dict(conn.execute("SELECT * FROM delivery_issues WHERE id=?",(issue_id,)).fetchone())



