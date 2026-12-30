"""Least-privilege local dispatcher, support and financial operator APIs.

Staff are provisioned by an administrator, never through public signup.
Dispatch commands use the same state and vehicle constraints as driver commands.
Finance APIs are read-only local simulated ledgers, not payout execution.
"""
from __future__ import annotations

from typing import Annotated,Literal
from fastapi import Depends, HTTPException
from pydantic import Field,StringConstraints

import models as m
from storage import uid,now,hash_password
from notifications import account_notification,support_updated_notification

StaffRole=Literal["dispatcher","support_agent","financial_operator"]
ROLES=("dispatcher","support_agent","financial_operator")

class StaffCreate(m.Login):
    name:m.Name
    phone:m.Phone|None=None
    role:StaffRole
    password:Annotated[str,StringConstraints(strip_whitespace=False,min_length=14,max_length=128)]

class StaffPatch(m.Input):
    name:m.Name|None=None
    phone:m.Phone|None=None
    role:StaffRole|None=None
    approved:bool|None=None

class DispatchAssignment(m.Input):
    driver_id:m.Id

class DispatchCancel(m.Input):
    reason:Annotated[str,Field(min_length=1,max_length=500)]

class CaseNote(m.Input):
    text:m.Text

def register_staff_routes(api,store,current_user,require_admin,currency,payment_service):
    from main import (fail,one,public_user,driver_profile,ride_view,eligible_driver,has_active_driver_ride,
                      haversine,event,audit,ASSIGNED)

    with store.connect() as conn:
        conn.executescript("""
        CREATE TABLE IF NOT EXISTS support_notes(
          id TEXT PRIMARY KEY,ticket_id TEXT NOT NULL REFERENCES support(id),
          author_id TEXT NOT NULL REFERENCES users(id),text TEXT NOT NULL,created_at TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS support_notes_ticket_idx ON support_notes(ticket_id,created_at,id);
        """)
    def scoped(role):
        def guard(user=Depends(current_user)):
            if not user["approved"] or user["role"] not in (role,"admin"):
                fail(403,f"{role} role required")
            return user
        return guard
    dispatcher=scoped("dispatcher")
    support_agent=scoped("support_agent")
    finance=scoped("financial_operator")

    @api.get("/admin/staff")
    def list_staff(user=Depends(require_admin)):
        with store.connect() as conn:
            return [public_user(r) for r in conn.execute("SELECT * FROM users WHERE role IN ('dispatcher','support_agent','financial_operator') ORDER BY created_at DESC,id DESC LIMIT 1000")]
    @api.post("/admin/staff",status_code=201)
    def create_staff(data:StaffCreate,user=Depends(require_admin)):
        hashed=hash_password(data.password)
        id=uid()
        with store.connect(write=True) as conn:
            if conn.execute("SELECT 1 FROM users WHERE email=?",(data.email,)).fetchone(): fail(409,"Email already registered")
            conn.execute("INSERT INTO users(id,name,email,phone,role,password_hash,approved,created_at) VALUES(?,?,?,?,?,?,1,?)",
                         (id,data.name,data.email,data.phone,data.role,hashed,now()))
            audit(conn,user["id"],"staff.created",id,data.role)
            account_notification(conn,id,True)
            return public_user(one(conn,"SELECT * FROM users WHERE id=?",(id,)))
    @api.patch("/admin/staff/{id}")
    def patch_staff(id:str,data:StaffPatch,user=Depends(require_admin)):
        changes=data.model_dump(exclude_unset=True)
        with store.connect(write=True) as conn:
            previous=one(conn,"SELECT * FROM users WHERE id=? AND role IN ('dispatcher','support_agent','financial_operator')",(id,),"Staff member not found")
            for field,val in changes.items():
                if val is None and field!="phone": fail(422,f"{field} cannot be null")
                conn.execute(f"UPDATE users SET {field}=? WHERE id=?",(int(val) if field=="approved" else val,id))
            if ("role" in changes and changes["role"]!=previous["role"]) or changes.get("approved") is False:
                conn.execute("DELETE FROM sessions WHERE user_id=?",(id,))
            if "approved" in changes and bool(previous["approved"])!=changes["approved"]:
                account_notification(conn,id,changes["approved"])
            if changes: audit(conn,user["id"],"staff.updated",id,",".join(sorted(changes)))
            return public_user(one(conn,"SELECT * FROM users WHERE id=?",(id,)))

    def dispatch_driver(conn,id):
        prof=driver_profile(conn,id)
        active=conn.execute("SELECT id FROM rides WHERE driver_id=? AND status IN ('accepted','arrived','in_progress')",(id,)).fetchone()
        eligible=False
        if active is None:
            try:
                eligible_driver(conn,id)
                eligible=True
            except HTTPException: pass
        return {**prof,"available_for_dispatch":eligible,"active_ride_id":active["id"] if active else None}
    @api.get("/dispatch/dashboard")
    def dispatch_dashboard(user=Depends(dispatcher)):
        with store.connect() as conn:
            ids=[r["user_id"] for r in conn.execute("SELECT user_id FROM drivers")]
            available=[dispatch_driver(conn,id) for id in ids]
            requested=conn.execute("SELECT COUNT(*) FROM rides WHERE status='requested'").fetchone()[0]
            active=conn.execute("SELECT COUNT(*) FROM rides WHERE status IN ('accepted','arrived','in_progress')").fetchone()[0]
            return {"requested_count":requested,"active_ride_count":active,
                    "online_drivers":sum(1 for d in available if d["online"]),
                    "available_drivers":sum(1 for d in available if d["available_for_dispatch"]),"driver_count":len(ids)}
    @api.get("/dispatch/queue")
    def dispatch_queue(user=Depends(dispatcher)):
        with store.connect() as conn:
            return [ride_view(conn,r) for r in conn.execute("SELECT * FROM rides WHERE status='requested' ORDER BY created_at,id LIMIT 500")]
    @api.get("/dispatch/rides")
    def dispatch_rides(user=Depends(dispatcher)):
        with store.connect() as conn:
            return [ride_view(conn,r) for r in conn.execute("SELECT * FROM rides WHERE status IN ('accepted','arrived','in_progress') ORDER BY created_at,id LIMIT 500")]
    @api.get("/dispatch/drivers")
    def dispatch_drivers(user=Depends(dispatcher)):
        with store.connect() as conn:
            return [dispatch_driver(conn,r["user_id"]) for r in conn.execute("SELECT user_id FROM drivers ORDER BY user_id LIMIT 1000")]
    @api.post("/dispatch/rides/{id}/assign")
    def manual_assign(id:str,data:DispatchAssignment,user=Depends(dispatcher)):
        with store.connect(write=True) as conn:
            r=one(conn,"SELECT * FROM rides WHERE id=?",(id,),"Ride not found")
            if r["status"]=="accepted" and r["driver_id"]==data.driver_id: return ride_view(conn,r)
            if r["status"]!="requested": fail(409,"Ride no longer available")
            d=eligible_driver(conn,data.driver_id)
            if r["vehicle_type"]!=d["vehicle_type"]: fail(409,"Driver vehicle type not eligible")
            if conn.execute("SELECT 1 FROM ride_declines WHERE ride_id=? AND driver_id=?",(id,data.driver_id)).fetchone():
                fail(409,"Driver has declined this ride")
            if d["lat"] is not None and haversine(d["lat"],d["lng"],r["pickup_lat"],r["pickup_lng"])>50: fail(409,"Driver outside dispatch radius")
            if has_active_driver_ride(conn,data.driver_id): fail(409,"Driver already has an active ride")
            ts=now()
            conn.execute("UPDATE rides SET status='accepted',driver_id=?,fleet_id=?,vehicle_id=?,accepted_at=?,updated_at=? WHERE id=?",
                (data.driver_id,d["fleet_id"],d["vehicle_id"],ts,ts,id))
            event(conn,id,user["id"],"accepted")
            audit(conn,user["id"],"dispatch.assigned",id,data.driver_id)
            return ride_view(conn,one(conn,"SELECT * FROM rides WHERE id=?",(id,)))
    @api.post("/dispatch/rides/{id}/cancel")
    def dispatch_cancel(id:str,data:DispatchCancel,user=Depends(dispatcher)):
        with store.connect(write=True) as conn:
            r=one(conn,"SELECT * FROM rides WHERE id=?",(id,),"Ride not found")
            if r["status"]=="cancelled": return ride_view(conn,r)
            if r["status"] not in ("requested","accepted","arrived"): fail(409,"Dispatch can cancel only before trip start")
            conn.execute("UPDATE rides SET status='cancelled',cancel_reason=?,cancelled_by=?,updated_at=? WHERE id=?",
                         (data.reason,user["id"],now(),id))
            event(conn,id,user["id"],"cancelled")
            audit(conn,user["id"],"dispatch.cancelled",id)
            return ride_view(conn,one(conn,"SELECT * FROM rides WHERE id=?",(id,)))

    def support_case(conn,id,include_notes=False):
        row=one(conn,"""SELECT s.*,u.name AS user_name,
                       (SELECT COUNT(*) FROM support_notes sn WHERE sn.ticket_id=s.id) AS note_count
                       FROM support s JOIN users u ON u.id=s.user_id WHERE s.id=?""",(id,),"Support case not found")
        out=dict(row)
        if include_notes:
            out["notes"]=[dict(r) for r in conn.execute("""SELECT n.*,u.name AS author_name FROM support_notes n
                         JOIN users u ON u.id=n.author_id WHERE n.ticket_id=? ORDER BY n.created_at,n.id""",(id,))]
        return out
    @api.get("/support-agent/cases")
    def case_queue(user=Depends(support_agent)):
        with store.connect() as conn:
            rows=conn.execute("""SELECT s.*,u.name AS user_name,
                (SELECT COUNT(*) FROM support_notes sn WHERE sn.ticket_id=s.id) AS note_count
                FROM support s JOIN users u ON s.user_id=u.id
                ORDER BY CASE s.status WHEN 'open' THEN 0 ELSE 1 END,
                CASE s.category WHEN 'safety' THEN 0 ELSE 1 END,s.created_at DESC,s.id DESC LIMIT 500""")
            return [dict(r) for r in rows]
    @api.get("/support-agent/dashboard")
    def case_dashboard(user=Depends(support_agent)):
        with store.connect() as conn:
            a=conn.execute("""SELECT COUNT(*) AS total_count,
                COALESCE(SUM(status='open'),0) AS open_count,
                COALESCE(SUM(status='resolved'),0) AS resolved_count,
                COALESCE(SUM(category='safety' AND status='open'),0) AS open_safety_count FROM support""").fetchone()
            return dict(a)
    @api.get("/support-agent/cases/{id}")
    def read_case(id:str,user=Depends(support_agent)):
        with store.connect() as conn: return support_case(conn,id,True)
    @api.patch("/support-agent/cases/{id}")
    def update_case(id:str,data:m.TicketUpdate,user=Depends(support_agent)):
        with store.connect(write=True) as conn:
            before=one(conn,"SELECT * FROM support WHERE id=?",(id,),"Support case not found")
            response=data.response if "response" in data.model_fields_set else before["response"]
            if data.status!=before["status"] or response!=before["response"]:
                conn.execute("UPDATE support SET status=?,response=?,updated_at=? WHERE id=?",(data.status,response,now(),id))
                audit(conn,user["id"],"support.agent_updated",id,data.status)
                support_updated_notification(conn,dict(one(conn,"SELECT * FROM support WHERE id=?",(id,))))
            return support_case(conn,id,True)
    @api.post("/support-agent/cases/{id}/notes",status_code=201)
    def note_case(id:str,data:CaseNote,user=Depends(support_agent)):
        with store.connect(write=True) as conn:
            one(conn,"SELECT id FROM support WHERE id=?",(id,),"Support case not found")
            note_id=uid()
            conn.execute("INSERT INTO support_notes VALUES(?,?,?,?,?)",(note_id,id,user["id"],data.text,now()))
            audit(conn,user["id"],"support.internal_note_created",id,note_id)
            return dict(one(conn,"SELECT n.*,u.name AS author_name FROM support_notes n JOIN users u ON n.author_id=u.id WHERE n.id=?",(note_id,)))

    def payout_ledger(conn):
        captured_states={"captured","partially_refunded","refunded"}
        rows=conn.execute("""SELECT r.id AS ride_id,r.driver_id,d.name AS driver_name,r.fleet_id,f.name AS fleet_name,
                    r.completed_at,r.currency,r.fare_cents,p.status AS payment_status,
                    p.amount_cents,p.refunded_cents,b.fare_cents AS business_fare_cents
                    FROM rides r LEFT JOIN users d ON d.id=r.driver_id LEFT JOIN fleets f ON f.id=r.fleet_id
                    LEFT JOIN payment_intents p ON p.ride_id=r.id LEFT JOIN business_trip_billings b ON b.ride_id=r.id
                    WHERE r.status='completed' AND r.currency=? ORDER BY r.completed_at DESC,r.id DESC""",(currency,))
        items=[];count=0
        total={k:0 for k in ("fare_cents","driver_earnings_cents","fleet_share_cents","captured_cents","refunded_cents","net_captured_cents","business_billed_cents")}
        for r in rows:
            fare=int(r["fare_cents"])
            business=r["business_fare_cents"] is not None
            gross=int(r["amount_cents"] or 0) if r["payment_status"] in captured_states and not business else 0
            refunded=int(r["refunded_cents"] or 0) if gross else 0
            d={k:r[k] for k in ("ride_id","driver_id","driver_name","fleet_id","fleet_name","completed_at","currency","fare_cents")}
            driver_earnings=fare*80//100
            d.update(driver_earnings_cents=driver_earnings,fleet_share_cents=fare-driver_earnings,
                     payment_status="business_internal" if business else (r["payment_status"] or "not_created"),captured_cents=gross,refunded_cents=refunded,
                     business_billed_cents=int(r["business_fare_cents"] or 0),
                     net_captured_cents=gross-refunded,settled=False)
            for k in total: total[k]+=d[k]
            count+=1
            if len(items)<1000: items.append(d)
        return {"generated_at":now(),"settled":False,"currency":currency,"items":items,"totals":total,
                "completed_ride_count":count,"truncated":count>len(items)}
    @api.get("/finance/reconciliation")
    def reconcile_finance(user=Depends(finance)): return payment_service.reconciliation()
    @api.get("/finance/payment-ledger")
    def payment_ledger(user=Depends(finance)):
        with store.connect() as conn:
            return [dict(r) for r in conn.execute("""SELECT id,ride_id,amount_cents,currency,status,refunded_cents,provider,created_at,updated_at
                FROM payment_intents ORDER BY created_at DESC,id DESC LIMIT 1000""")]
    @api.get("/finance/payout-ledger")
    def ledger(user=Depends(finance)):
        with store.connect() as conn: return payout_ledger(conn)
    @api.get("/finance/trips")
    def finance_trips(user=Depends(finance)):
        with store.connect() as conn:return payout_ledger(conn)["items"]
    def delivery_ledger(conn):
        totals={"fare_cents":0,"courier_earnings_cents":0,"platform_share_cents":0}
        items=[];count=0
        rows=conn.execute("""SELECT j.id AS delivery_id,j.courier_id,u.name AS courier_name,j.delivered_at,
             j.currency,j.fare_cents,j.courier_earnings_cents FROM delivery_jobs j
             LEFT JOIN users u ON u.id=j.courier_id WHERE j.status='delivered' AND j.currency=?
             ORDER BY j.delivered_at DESC,j.id DESC""",(currency,))
        for row in rows:
            d=dict(row)
            d.update(platform_share_cents=int(row["fare_cents"])-int(row["courier_earnings_cents"]),
                     payment_status="not_processed",settled=False)
            for key in totals: totals[key]+=d[key]
            count+=1
            if len(items)<1000: items.append(d)
        return {"generated_at":now(),"currency":currency,"settled":False,"items":items,"totals":totals,
                "delivered_count":count,"truncated":count>len(items)}
    @api.get("/finance/delivery-ledger")
    def finance_deliveries(user=Depends(finance)):
        with store.connect() as conn: return delivery_ledger(conn)

    def merchant_ledger(conn):
        totals={"subtotal_cents":0,"delivery_fee_cents":0,"total_cents":0}
        items=[];count=0
        rows=conn.execute("""SELECT o.id AS order_id,o.store_id,o.store_name,d.delivered_at,o.currency,
             o.subtotal_cents,o.delivery_fee_cents,o.total_cents
             FROM food_orders o JOIN delivery_jobs d ON d.id=o.delivery_id
             WHERE o.status='ready' AND d.status='delivered' AND o.currency=?
             ORDER BY d.delivered_at DESC,o.id DESC""",(currency,))
        for row in rows:
            d=dict(row);d.update(payment_status="not_processed",settled=False)
            for key in totals: totals[key]+=d[key]
            count+=1
            if len(items)<1000: items.append(d)
        return {"generated_at":now(),"currency":currency,"settled":False,"items":items,"totals":totals,
                "delivered_count":count,"truncated":count>len(items),"delivery_fee_already_in_delivery_ledger":True}
    @api.get("/finance/merchant-ledger")
    def finance_merchant(user=Depends(finance)):
        with store.connect() as conn: return merchant_ledger(conn)

    @api.get("/finance/dashboard")
    def finance_dashboard(user=Depends(finance)):
        with store.connect() as conn:
            d=payout_ledger(conn)
            deliveries=delivery_ledger(conn)
            merchant=merchant_ledger(conn)
            return {**d["totals"],"totals":d["totals"],"currency":currency,"completed_ride_count":d["completed_ride_count"],"unsettled":True,"settled":False,
                    "deliveries":{**deliveries["totals"],"delivered_count":deliveries["delivered_count"],"settled":False},
                    "merchant_orders":{**merchant["totals"],"delivered_count":merchant["delivered_count"],"settled":False,"delivery_fee_already_in_delivery_ledger":True}}




