"""Persistent local merchant catalog and food-order fulfillment.

Merchant creates a catalog; consumer order prices are server-derived and
snapshotted. A merchant's ready action atomically creates a real local courier
delivery job. No payment, external merchant purchase, or external communication.
"""
from __future__ import annotations

import os
from typing import Annotated, Literal

from fastapi import Depends, Header, Query
from pydantic import Field, StringConstraints, model_validator

from delivery import (SENDER_ROLES, QuoteRequest, approved_role, fail, fingerprint,
                      job_view, new_pin, quote_metrics, record_event)
from models import Input, Location
from notifications import notify
from routing import RoutingService
from service_zones import ServiceZones
from storage import now, uid


SCHEMA = """
CREATE TABLE IF NOT EXISTS merchant_stores(
 id TEXT PRIMARY KEY, owner_id TEXT NOT NULL REFERENCES users(id),
 name TEXT NOT NULL, description TEXT, pickup_address TEXT NOT NULL,
 pickup_lat REAL NOT NULL,pickup_lng REAL NOT NULL,contact_phone TEXT,
 open INTEGER NOT NULL DEFAULT 1 CHECK(open IN (0,1)),
 active INTEGER NOT NULL DEFAULT 1 CHECK(active IN (0,1)),
 created_at TEXT NOT NULL,updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS merchant_store_owner_idx ON merchant_stores(owner_id);
CREATE TABLE IF NOT EXISTS merchant_items(
 id TEXT PRIMARY KEY,store_id TEXT NOT NULL REFERENCES merchant_stores(id),
 name TEXT NOT NULL,description TEXT,category TEXT NOT NULL,
 price_cents INTEGER NOT NULL CHECK(price_cents>0),
 weight_kg REAL NOT NULL CHECK(weight_kg>0),
 available INTEGER NOT NULL DEFAULT 1 CHECK(available IN (0,1)),
 created_at TEXT NOT NULL,updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS merchant_menu_idx ON merchant_items(store_id,available,name);
CREATE TABLE IF NOT EXISTS food_orders(
 id TEXT PRIMARY KEY,store_id TEXT NOT NULL REFERENCES merchant_stores(id),
 consumer_id TEXT NOT NULL REFERENCES users(id),
 delivery_id TEXT UNIQUE REFERENCES delivery_jobs(id),
 idempotency_key TEXT,request_fingerprint TEXT NOT NULL,
 status TEXT NOT NULL CHECK(status IN ('placed','accepted','preparing','ready','cancelled')),
 store_name TEXT NOT NULL,pickup_address TEXT NOT NULL,pickup_lat REAL NOT NULL,pickup_lng REAL NOT NULL,
 store_phone TEXT,dropoff_address TEXT NOT NULL,dropoff_lat REAL NOT NULL,dropoff_lng REAL NOT NULL,
 recipient_name TEXT NOT NULL,recipient_phone TEXT,contactless INTEGER NOT NULL CHECK(contactless IN (0,1)),
 package_size TEXT NOT NULL,weight_kg REAL NOT NULL,
 subtotal_cents INTEGER NOT NULL,delivery_fee_cents INTEGER NOT NULL,total_cents INTEGER NOT NULL,
 courier_earnings_cents INTEGER NOT NULL,currency TEXT NOT NULL,
 distance_km REAL NOT NULL,duration_min INTEGER NOT NULL,route_source TEXT NOT NULL,
 proof_salt TEXT,proof_hash TEXT,created_at TEXT NOT NULL,updated_at TEXT NOT NULL,
 cancel_reason TEXT,UNIQUE(consumer_id,idempotency_key)
);
CREATE INDEX IF NOT EXISTS food_consumer_idx ON food_orders(consumer_id,created_at DESC);
CREATE INDEX IF NOT EXISTS food_store_idx ON food_orders(store_id,status,created_at DESC);
CREATE TABLE IF NOT EXISTS food_order_items(
 id TEXT PRIMARY KEY,order_id TEXT NOT NULL REFERENCES food_orders(id),
 item_id TEXT NOT NULL REFERENCES merchant_items(id),name TEXT NOT NULL,
 quantity INTEGER NOT NULL CHECK(quantity>0),unit_price_cents INTEGER NOT NULL,line_total_cents INTEGER NOT NULL,
 weight_kg REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS food_order_items_idx ON food_order_items(order_id);
CREATE TABLE IF NOT EXISTS food_order_events(
 id TEXT PRIMARY KEY,order_id TEXT NOT NULL REFERENCES food_orders(id),
 actor_id TEXT NOT NULL REFERENCES users(id),status TEXT NOT NULL,created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS food_events_idx ON food_order_events(order_id,created_at);
"""

CONSUMER_ROLES = {"rider","business_manager","business_member"}
Name = Annotated[str,StringConstraints(min_length=1,max_length=120)]
Description = Annotated[str,StringConstraints(max_length=1000)]
Phone = Annotated[str,StringConstraints(min_length=1,max_length=32)]
Category = Annotated[str,StringConstraints(min_length=1,max_length=80)]
Price = Annotated[int,Field(ge=1,le=1000000)]
Weight = Annotated[float,Field(gt=0,le=50,allow_inf_nan=False)]


class StoreCreate(Input):
    name: Name
    description: Description | None = None
    pickup: Location
    contact_phone: Phone | None = None
    open: bool = True


class StorePatch(Input):
    name: Name | None = None
    description: Description | None = None
    pickup: Location | None = None
    contact_phone: Phone | None = None
    open: bool | None = None
    active: bool | None = None


class ItemCreate(Input):
    name: Name
    description: Description | None = None
    category: Category = "General"
    price_cents: Price
    weight_kg: Weight = .5
    available: bool = True


class ItemPatch(Input):
    name: Name | None = None
    description: Description | None = None
    category: Category | None = None
    price_cents: Price | None = None
    weight_kg: Weight | None = None
    available: bool | None = None


class Line(Input):
    item_id: Annotated[str,StringConstraints(min_length=1,max_length=64)]
    quantity: Annotated[int,Field(ge=1,le=20)]


class FoodQuote(Input):
    store_id: Annotated[str,StringConstraints(min_length=1,max_length=64)]
    items: Annotated[list[Line],Field(min_length=1,max_length=50)]
    dropoff: Location

    @model_validator(mode="after")
    def validate_lines(self):
        if len({line.item_id for line in self.items}) != len(self.items):
            raise ValueError("Combine quantities for identical menu items")
        if sum(line.quantity for line in self.items)>100:
            raise ValueError("Maximum order quantity is 100 items")
        return self


class FoodCreate(FoodQuote):
    recipient_name: Name
    recipient_phone: Phone | None = None
    contactless: bool = False
    expected_total_cents: Annotated[int,Field(ge=0,le=100000000)] | None = None


class CancelOrder(Input):
    reason: Annotated[str,StringConstraints(max_length=500)] | None = None


def store_row(conn,ident):
    row=conn.execute("SELECT * FROM merchant_stores WHERE id=?",(ident,)).fetchone()
    if not row: fail(404,"Merchant store not found")
    return row


def owned_store(conn,ident,user):
    row=store_row(conn,ident)
    if row["owner_id"]!=user["id"]: fail(404,"Merchant store not found")
    return row


def visible_store(conn,ident):
    row=conn.execute("""SELECT s.* FROM merchant_stores s JOIN users u ON u.id=s.owner_id
      WHERE s.id=? AND s.active=1 AND s.open=1 AND u.approved=1 AND u.role='merchant'""",(ident,)).fetchone()
    if not row: fail(404,"Merchant store is closed or unavailable")
    return row


def store_view(row,private=False):
    result={k:row[k] for k in ("id","name","description","created_at","updated_at")}
    result.update({"pickup":{"address":row["pickup_address"],"lat":row["pickup_lat"],"lng":row["pickup_lng"]},
                   "open":bool(row["open"]),"active":bool(row["active"])})
    if private: result.update({"owner_id":row["owner_id"],"contact_phone":row["contact_phone"]})
    return result


def item_view(row):
    return {**dict(row),"available":bool(row["available"])}


def item_row(conn,store_id,item_id):
    row=conn.execute("SELECT * FROM merchant_items WHERE id=? AND store_id=?",(item_id,store_id)).fetchone()
    if not row: fail(404,"Menu item not found")
    return row


def snapshot(conn,data):
    store=visible_store(conn,data.store_id)
    lines=[]
    for line in data.items:
        item=item_row(conn,data.store_id,line.item_id)
        if not item["available"]: fail(409,"A selected menu item is unavailable")
        lines.append({"item_id":item["id"],"name":item["name"],"quantity":line.quantity,
            "unit_price_cents":item["price_cents"],"line_total_cents":item["price_cents"]*line.quantity,
            "weight_kg":item["weight_kg"]})
    weight=round(sum(line["weight_kg"]*line["quantity"] for line in lines),3)
    if weight<=0 or weight>50: fail(422,"Order exceeds courier package weight limits")
    size="small" if weight<=5 else "medium" if weight<=20 else "large"
    subtotal=sum(line["line_total_cents"] for line in lines)
    if subtotal>100000000: fail(422,"Order total exceeds local checkout limits")
    pickup=Location(address=store["pickup_address"],lat=store["pickup_lat"],lng=store["pickup_lng"])
    delivery=QuoteRequest(pickup=pickup,dropoff=data.dropoff,package_size=size,weight_kg=weight)
    stamp=fingerprint({"store":dict(store),"lines":lines,"dropoff":data.dropoff.model_dump()})
    return store,lines,subtotal,delivery,stamp


def food_row(conn,ident):
    row=conn.execute("SELECT * FROM food_orders WHERE id=?",(ident,)).fetchone()
    if not row: fail(404,"Food order not found")
    return row


def fulfillment(row,delivery):
    if row["status"]!="ready" or not delivery: return row["status"]
    return {"requested":"ready","accepted":"courier_assigned","picked_up":"picked_up",
            "in_transit":"in_transit","delivered":"delivered","cancelled":"delivery_cancelled"}[delivery["status"]]


def order_scope(conn,row,user):
    store=store_row(conn,row["store_id"])
    consumer=user["id"]==row["consumer_id"]
    merchant=user["role"]=="merchant" and user["id"]==store["owner_id"]
    admin=user["role"]=="admin"
    if not user.get("approved") or not (consumer or merchant or admin):
        fail(404,"Food order not found")
    return consumer,merchant,admin,store


def order_view(conn,row,user):
    consumer,merchant,admin,store=order_scope(conn,row,user)
    delivery=conn.execute("SELECT * FROM delivery_jobs WHERE id=?",(row["delivery_id"],)).fetchone() if row["delivery_id"] else None
    out={k:row[k] for k in ("id","store_id","store_name","consumer_id","delivery_id","status",
        "subtotal_cents","delivery_fee_cents","total_cents","currency","distance_km","duration_min",
        "route_source","package_size","weight_kg","created_at","updated_at")}
    out.update({
       "fulfillment_status":fulfillment(row,delivery),"delivery_status":delivery["status"] if delivery else None,
       "payment_status":"not_processed","contactless":bool(row["contactless"]),
       "items":[dict(item) for item in conn.execute("""SELECT item_id,name,quantity,unit_price_cents,
           line_total_cents,weight_kg FROM food_order_items WHERE order_id=? ORDER BY rowid""",(row["id"],))],
       "dropoff":{"address":row["dropoff_address"],"lat":row["dropoff_lat"],"lng":row["dropoff_lng"]}
                 if consumer else None,
       "recipient_name":row["recipient_name"] if consumer else None,
       "recipient_phone":row["recipient_phone"] if consumer else None,
       "courier_location":job_view(conn,delivery,user)["courier_location"] if consumer and delivery else None,
       "cancel_reason":row["cancel_reason"] if consumer else None,
    })
    return out


def food_event(conn,row,user_id,status):
    conn.execute("INSERT INTO food_order_events VALUES(?,?,?,?,?)",(uid(),row["id"],user_id,status,now()))
    owner=store_row(conn,row["store_id"])["owner_id"]
    title={"placed":"Food order placed","accepted":"Order accepted","preparing":"Order preparation started",
           "ready":"Order ready for courier pickup","cancelled":"Food order cancelled"}.get(status,"Food order updated")
    for person in {owner,row["consumer_id"]}:
        notify(conn,person,"food_order_"+status,title,"Open your food-order history for details.",
               event_key=f"food:{row['id']}:{status}")


def register_merchant_routes(api,store,current_user,require_admin,currency,demo=False):
    with store.connect() as conn:
        conn.executescript(SCHEMA)
    if demo:
        # Synthetic catalog only; never modify an existing store or item.
        with store.connect(write=True) as conn:
            owner=conn.execute("SELECT id FROM users WHERE email='merchant@example.test' AND role='merchant'").fetchone()
            if owner and not conn.execute("SELECT 1 FROM merchant_stores WHERE owner_id=?",(owner["id"],)).fetchone():
                ident,ts=uid(),now()
                conn.execute("INSERT INTO merchant_stores VALUES(?,?,?,?,?,?,?,?,1,1,?,?)",
                    (ident,owner["id"],"Demo Market Kitchen","Synthetic local catalog; no real food purchase.",
                     "Demo Kitchen, San Diego",32.7157,-117.1611,None,ts,ts))
                for name,category,price,weight in (
                    ("Garden bowl","Meals",1295,.6),("Herb sandwich","Meals",995,.4),("Sparkling water","Drinks",250,.3)):
                    conn.execute("INSERT INTO merchant_items VALUES(?,?,?,?,?,?,?,1,?,?)",
                                 (uid(),ident,name,"Demo menu item",category,price,weight,ts,ts))
    routing=RoutingService(os.environ.get("RIDE_ROUTING_URL"),os.environ.get("RIDE_MAPBOX_PUBLIC_TOKEN"))
    zones=ServiceZones.from_env()

    def merchant(user=Depends(current_user)):
        approved_role(user,{"merchant"})
        return user

    def consumer(user=Depends(current_user)):
        approved_role(user,CONSUMER_ROLES)
        return user

    @api.get("/merchant/stores")
    def merchant_stores(user=Depends(merchant)):
        with store.connect() as conn:
            return [store_view(row,True) | {"currency":currency} for row in conn.execute(
                "SELECT * FROM merchant_stores WHERE owner_id=? ORDER BY created_at DESC",(user["id"],))]

    @api.post("/merchant/stores",status_code=201)
    def create_store(data:StoreCreate,user=Depends(merchant)):
        ident,ts=uid(),now()
        with store.connect(write=True) as conn:
            conn.execute("INSERT INTO merchant_stores VALUES(?,?,?,?,?,?,?,?,?,1,?,?)",
                         (ident,user["id"],data.name,data.description,data.pickup.address,
                          data.pickup.lat,data.pickup.lng,data.contact_phone,int(data.open),ts,ts))
            return store_view(store_row(conn,ident),True) | {"currency":currency}

    @api.patch("/merchant/stores/{store_id}")
    def update_store(store_id:str,data:StorePatch,user=Depends(merchant)):
        with store.connect(write=True) as conn:
            owned_store(conn,store_id,user)
            updates={}
            for key in ("name","description","contact_phone","open","active"):
                if key in data.model_fields_set and (getattr(data,key) is not None or key in ("description","contact_phone")):
                    value=getattr(data,key); updates[key]=int(value) if key in ("open","active") else value
            if data.pickup is not None:
                updates.update(pickup_address=data.pickup.address,pickup_lat=data.pickup.lat,pickup_lng=data.pickup.lng)
            if updates:
                updates["updated_at"]=now()
                conn.execute("UPDATE merchant_stores SET "+",".join(key+"=?" for key in updates)+" WHERE id=?",
                             (*updates.values(),store_id))
            return store_view(store_row(conn,store_id),True) | {"currency":currency}

    @api.get("/merchant/stores/{store_id}/items")
    def own_menu(store_id:str,user=Depends(merchant)):
        with store.connect() as conn:
            owned_store(conn,store_id,user)
            return [item_view(row) | {"currency":currency} for row in conn.execute(
                "SELECT * FROM merchant_items WHERE store_id=? ORDER BY category,name",(store_id,))]

    @api.post("/merchant/stores/{store_id}/items",status_code=201)
    def create_item(store_id:str,data:ItemCreate,user=Depends(merchant)):
        ident,ts=uid(),now()
        with store.connect(write=True) as conn:
            owned_store(conn,store_id,user)
            conn.execute("INSERT INTO merchant_items VALUES(?,?,?,?,?,?,?,?,?,?)",
                         (ident,store_id,data.name,data.description,data.category,data.price_cents,
                          data.weight_kg,int(data.available),ts,ts))
            return item_view(item_row(conn,store_id,ident)) | {"currency":currency}

    @api.patch("/merchant/stores/{store_id}/items/{item_id}")
    def update_item(store_id:str,item_id:str,data:ItemPatch,user=Depends(merchant)):
        with store.connect(write=True) as conn:
            owned_store(conn,store_id,user)
            item_row(conn,store_id,item_id)
            updates={}
            for key in ("name","description","category","price_cents","weight_kg","available"):
                if key in data.model_fields_set and (getattr(data,key) is not None or key=="description"):
                    value=getattr(data,key); updates[key]=int(value) if key=="available" else value
            if updates:
                updates["updated_at"]=now()
                conn.execute("UPDATE merchant_items SET "+",".join(key+"=?" for key in updates)+" WHERE id=? AND store_id=?",
                             (*updates.values(),item_id,store_id))
            return item_view(item_row(conn,store_id,item_id)) | {"currency":currency}

    @api.get("/commerce/stores")
    def catalog(user=Depends(consumer),limit:int=Query(100,ge=1,le=200),offset:int=Query(0,ge=0,le=10000)):
        with store.connect() as conn:
            rows=conn.execute("""SELECT s.* FROM merchant_stores s JOIN users u ON u.id=s.owner_id
                WHERE s.active=1 AND s.open=1 AND u.approved=1 AND u.role='merchant'
                ORDER BY s.name,s.id LIMIT ? OFFSET ?""",(limit,offset)).fetchall()
            return [store_view(row) | {"currency":currency} for row in rows]

    @api.get("/commerce/stores/{store_id}/menu")
    def catalog_menu(store_id:str,user=Depends(consumer)):
        with store.connect() as conn:
            visible_store(conn,store_id)
            return [item_view(row) | {"currency":currency} for row in conn.execute(
                "SELECT * FROM merchant_items WHERE store_id=? AND available=1 ORDER BY category,name",(store_id,))]

    def totals(data):
        with store.connect() as conn:
            shop,lines,subtotal,delivery,stamp=snapshot(conn,data)
        metrics=quote_metrics(delivery,currency,routing,zones)
        return shop,lines,subtotal,delivery,stamp,metrics

    def quote_view(subtotal,metrics):
        return {"subtotal_cents":subtotal,"delivery_fee_cents":metrics["fare_cents"],
                "total_cents":subtotal+metrics["fare_cents"],"currency":currency,
                "distance_km":metrics["distance_km"],"duration_min":metrics["duration_min"],
                "route_source":metrics["route_source"],"payment_status":"not_processed"}

    @api.post("/food/orders/quote")
    def food_quote(data:FoodQuote,user=Depends(consumer)):
        _,lines,subtotal,_,_,metrics=totals(data)
        return {**quote_view(subtotal,metrics),"items":lines}

    @api.post("/food/orders",status_code=201)
    def place_order(data:FoodCreate,user=Depends(consumer),
                    idempotency_key:str|None=Header(default=None,alias="Idempotency-Key",min_length=1,max_length=128)):
        request_hash=fingerprint(data.model_dump(mode="json"))
        def replay(conn):
            if not idempotency_key: return None
            existing=conn.execute("SELECT * FROM food_orders WHERE consumer_id=? AND idempotency_key=?",
                                  (user["id"],idempotency_key)).fetchone()
            if not existing: return None
            if existing["request_fingerprint"]!=request_hash:
                fail(409,"Idempotency key previously used with different order details")
            return {**order_view(conn,existing,user),"proof_code":None,"replayed":True}
        with store.connect() as conn:
            existing=replay(conn)
            if existing: return existing
        shop,lines,subtotal,delivery,stamp,metrics=totals(data)
        total=subtotal+metrics["fare_cents"]
        if data.expected_total_cents is not None and total!=data.expected_total_cents:
            fail(409,"Order price changed; obtain a new quote")
        code,salt,digest=new_pin()
        ident,ts=uid(),now()
        with store.connect(write=True) as conn:
            existing=replay(conn)
            if existing: return existing
            _,_,_,_,fresh=snapshot(conn,data)
            if fresh!=stamp: fail(409,"Store or menu changed; obtain a new quote")
            conn.execute("""INSERT INTO food_orders
                (id,store_id,consumer_id,idempotency_key,request_fingerprint,status,store_name,
                 pickup_address,pickup_lat,pickup_lng,store_phone,dropoff_address,dropoff_lat,dropoff_lng,
                 recipient_name,recipient_phone,contactless,package_size,weight_kg,subtotal_cents,
                 delivery_fee_cents,total_cents,courier_earnings_cents,currency,distance_km,duration_min,
                 route_source,proof_salt,proof_hash,created_at,updated_at)
                VALUES(?,?,?,?,?,'placed',?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
                (ident,shop["id"],user["id"],idempotency_key,request_hash,shop["name"],
                 delivery.pickup.address,delivery.pickup.lat,delivery.pickup.lng,shop["contact_phone"],
                 data.dropoff.address,data.dropoff.lat,data.dropoff.lng,data.recipient_name,data.recipient_phone,
                 int(data.contactless),delivery.package_size,delivery.weight_kg,subtotal,metrics["fare_cents"],total,
                 metrics["courier_earnings_cents"],currency,metrics["distance_km"],metrics["duration_min"],
                 metrics["route_source"],salt,digest,ts,ts))
            for line in lines:
                conn.execute("INSERT INTO food_order_items VALUES(?,?,?,?,?,?,?,?)",
                    (uid(),ident,line["item_id"],line["name"],line["quantity"],line["unit_price_cents"],
                     line["line_total_cents"],line["weight_kg"]))
            row=food_row(conn,ident)
            food_event(conn,row,user["id"],"placed")
            return {**order_view(conn,row,user),"proof_code":code,"replayed":False}

    @api.get("/food/orders")
    def consumer_orders(user=Depends(consumer),limit:int=Query(100,ge=1,le=200),offset:int=Query(0,ge=0,le=10000)):
        with store.connect() as conn:
            rows=conn.execute("SELECT * FROM food_orders WHERE consumer_id=? ORDER BY created_at DESC,id DESC LIMIT ? OFFSET ?",
                              (user["id"],limit,offset)).fetchall()
            return [order_view(conn,row,user) for row in rows]

    @api.get("/food/orders/{order_id}")
    @api.get("/merchant/orders/{order_id}")
    def order_details(order_id:str,user=Depends(current_user)):
        with store.connect() as conn:
            return order_view(conn,food_row(conn,order_id),user)

    @api.get("/food/orders/{order_id}/events")
    def food_events(order_id:str,user=Depends(current_user)):
        with store.connect() as conn:
            row=food_row(conn,order_id);order_scope(conn,row,user)
            return [dict(event) for event in conn.execute(
                "SELECT id,status,created_at FROM food_order_events WHERE order_id=? ORDER BY rowid",(order_id,))]

    @api.get("/merchant/orders")
    def own_orders(user=Depends(merchant),limit:int=Query(100,ge=1,le=200),offset:int=Query(0,ge=0,le=10000)):
        with store.connect() as conn:
            rows=conn.execute("""SELECT o.* FROM food_orders o JOIN merchant_stores s ON s.id=o.store_id
                WHERE s.owner_id=? ORDER BY o.created_at DESC,o.id DESC LIMIT ? OFFSET ?""",
                (user["id"],limit,offset)).fetchall()
            return [order_view(conn,row,user) for row in rows]

    def transition_food(order_id,user,expected,target):
        with store.connect(write=True) as conn:
            row=food_row(conn,order_id)
            _,owner,_,_=order_scope(conn,row,user)
            if not owner: fail(404,"Food order not found")
            if row["status"]==target:
                return order_view(conn,row,user)
            if row["status"]!=expected: fail(409,"Invalid food order state transition")
            ts=now()
            if target=="ready":
                # Atomic dispatch: order and courier job share the same transaction.
                delivery_id=uid()
                if not zones.contains(row["pickup_lat"],row["pickup_lng"]) or not zones.contains(row["dropoff_lat"],row["dropoff_lng"]):
                    fail(409,"Service coverage changed; resolve this order before dispatch")
                conn.execute("""INSERT INTO delivery_jobs
                    (id,sender_id,request_fingerprint,status,pickup_address,pickup_lat,pickup_lng,
                     dropoff_address,dropoff_lat,dropoff_lng,sender_name,sender_phone,recipient_name,recipient_phone,
                     package_size,weight_kg,package_note,contactless,distance_km,duration_min,fare_cents,
                     courier_earnings_cents,currency,route_source,created_at,updated_at,proof_salt,proof_hash)
                    VALUES(?,?,?,'requested',?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
                    (delivery_id,row["consumer_id"],fingerprint({"food_order_id":row["id"]}),
                     row["pickup_address"],row["pickup_lat"],row["pickup_lng"],
                     row["dropoff_address"],row["dropoff_lat"],row["dropoff_lng"],
                     row["store_name"],row["store_phone"],row["recipient_name"],row["recipient_phone"],
                     row["package_size"],row["weight_kg"],"Prepared merchant order.",row["contactless"],
                     row["distance_km"],row["duration_min"],row["delivery_fee_cents"],
                     row["courier_earnings_cents"],row["currency"],row["route_source"],ts,ts,row["proof_salt"],row["proof_hash"]))
                delivery_row=conn.execute("SELECT * FROM delivery_jobs WHERE id=?",(delivery_id,)).fetchone()
                record_event(conn,delivery_row,user["id"],"requested")
                conn.execute("UPDATE food_orders SET status=?,delivery_id=?,proof_salt=NULL,proof_hash=NULL,updated_at=? WHERE id=?",
                             (target,delivery_id,ts,order_id))
            else:
                conn.execute("UPDATE food_orders SET status=?,updated_at=? WHERE id=?",(target,ts,order_id))
            row=food_row(conn,order_id)
            food_event(conn,row,user["id"],target)
            return order_view(conn,row,user)

    @api.post("/merchant/orders/{order_id}/accept")
    def merchant_accept(order_id:str,user=Depends(merchant)):
        return transition_food(order_id,user,"placed","accepted")

    @api.post("/merchant/orders/{order_id}/prepare")
    def merchant_prepare(order_id:str,user=Depends(merchant)):
        return transition_food(order_id,user,"accepted","preparing")

    @api.post("/merchant/orders/{order_id}/ready")
    def merchant_ready(order_id:str,user=Depends(merchant)):
        return transition_food(order_id,user,"preparing","ready")

    @api.post("/food/orders/{order_id}/cancel")
    @api.post("/merchant/orders/{order_id}/cancel")
    def cancel_food(order_id:str,data:CancelOrder=CancelOrder(),user=Depends(current_user)):
        with store.connect(write=True) as conn:
            row=food_row(conn,order_id)
            buyer,owner,admin,_=order_scope(conn,row,user)
            if not (buyer or owner or admin): fail(404,"Food order not found")
            if row["status"]=="cancelled": return order_view(conn,row,user)
            if row["delivery_id"]:
                job=conn.execute("SELECT * FROM delivery_jobs WHERE id=?",(row["delivery_id"],)).fetchone()
                if not job: fail(409,"Linked courier job unavailable")
                if job["status"] not in ("requested","accepted","cancelled"):
                    fail(409,"Courier already picked up the order; report a delivery issue")
                if job["status"]!="cancelled":
                    ts=now()
                    conn.execute("""UPDATE delivery_jobs SET status='cancelled',cancelled_at=?,updated_at=?,
                        cancel_reason='Food order cancelled',cancelled_by=?,proof_salt=NULL,proof_hash=NULL,
                        proof_attempts=0 WHERE id=?""",(ts,ts,user["id"],job["id"]))
                    record_event(conn,conn.execute("SELECT * FROM delivery_jobs WHERE id=?",(job["id"],)).fetchone(),
                                 user["id"],"cancelled")
            conn.execute("UPDATE food_orders SET status='cancelled',cancel_reason=?,updated_at=?,proof_hash=NULL,proof_salt=NULL WHERE id=?",
                         (data.reason,now(),order_id))
            row=food_row(conn,order_id);food_event(conn,row,user["id"],"cancelled")
            return order_view(conn,row,user)

    @api.post("/food/orders/{order_id}/proof-code")
    def rotate_food_pin(order_id:str,user=Depends(consumer)):
        code,salt,digest=new_pin()
        with store.connect(write=True) as conn:
            row=food_row(conn,order_id)
            buyer,_,_,_=order_scope(conn,row,user)
            if not buyer: fail(404,"Food order not found")
            if row["status"]=="cancelled": fail(409,"Order is closed")
            if row["delivery_id"]:
                job=conn.execute("SELECT status FROM delivery_jobs WHERE id=?",(row["delivery_id"],)).fetchone()
                if not job or job["status"] in ("delivered","cancelled"): fail(409,"Delivery is closed")
                conn.execute("UPDATE delivery_jobs SET proof_salt=?,proof_hash=?,proof_attempts=0,updated_at=? WHERE id=?",
                             (salt,digest,now(),row["delivery_id"]))
            else:
                conn.execute("UPDATE food_orders SET proof_salt=?,proof_hash=?,updated_at=? WHERE id=?",
                             (salt,digest,now(),order_id))
            return {"order_id":order_id,"delivery_id":row["delivery_id"],"proof_code":code}

    @api.get("/merchant/earnings")
    def merchant_earnings(user=Depends(merchant)):
        with store.connect() as conn:
            row=conn.execute("""SELECT COUNT(*) count,COALESCE(SUM(o.subtotal_cents),0) gross
                 FROM food_orders o JOIN merchant_stores s ON s.id=o.store_id
                 JOIN delivery_jobs d ON d.id=o.delivery_id
                 WHERE s.owner_id=? AND o.status='ready' AND d.status='delivered' AND o.currency=?""",
                 (user["id"],currency)).fetchone()
            return {"delivered_order_count":row["count"],"gross_subtotal_cents":row["gross"],
                    "currency":currency,"payout_status":"not_processed"}

    @api.get("/admin/merchant-stores")
    def admin_stores(user=Depends(require_admin)):
        with store.connect() as conn:
            return [store_view(row) | {"owner_id":row["owner_id"]} for row in conn.execute(
                "SELECT * FROM merchant_stores ORDER BY created_at DESC LIMIT 200")]

    @api.get("/admin/food-orders")
    def admin_food_orders(user=Depends(require_admin),limit:int=Query(100,ge=1,le=200),offset:int=Query(0,ge=0,le=10000)):
        with store.connect() as conn:
            rows=conn.execute("SELECT * FROM food_orders ORDER BY created_at DESC,id DESC LIMIT ? OFFSET ?",
                              (limit,offset)).fetchall()
            return [order_view(conn,row,user) for row in rows]

    @api.get("/admin/commerce-dashboard")
    def commerce_dashboard(user=Depends(require_admin)):
        with store.connect() as conn:
            counts={row["status"]:row["n"] for row in conn.execute("SELECT status,COUNT(*) n FROM food_orders GROUP BY status")}
            complete=conn.execute("""SELECT COUNT(*) n,COALESCE(SUM(o.subtotal_cents),0) gross
                FROM food_orders o JOIN delivery_jobs d ON d.id=o.delivery_id WHERE d.status='delivered' AND o.currency=?""",
                (currency,)).fetchone()
            return {"stores":conn.execute("SELECT COUNT(*) FROM merchant_stores WHERE active=1").fetchone()[0],
                    "available_items":conn.execute("SELECT COUNT(*) FROM merchant_items WHERE available=1").fetchone()[0],
                    "status_counts":{k:counts.get(k,0) for k in ("placed","accepted","preparing","ready","cancelled")},
                    "delivered_order_count":complete["n"],"gross_subtotal_cents":complete["gross"],
                    "currency":currency,"payment_status":"not_processed"}


