"""Admin and fleet-owner routes. Every write checks role, ownership and active assignments."""
from __future__ import annotations

from fastapi import Depends
import models as m
from storage import uid, now
from notifications import account_notification,vehicle_assignment_notification,fleet_driver_notification,support_updated_notification

def register_operations(api,store,current_user,require_admin,fleet_owner,currency):
    from main import (fail,one,public_user,driver_profile,vehicle_view,fleet_view,ride_view,
                      has_active_driver_ride,audit,price,DEFAULT_PRICING)

    def owned_fleet(conn,id,user):
        r=one(conn,"SELECT * FROM fleets WHERE id=?",(id,),"Fleet not found")
        if user["role"]!="admin" and r["owner_id"]!=user["id"]: fail(404,"Fleet not found")
        return r
    def owned_vehicle(conn,id,user):
        r=one(conn,"SELECT * FROM vehicles WHERE id=?",(id,),"Vehicle not found")
        owned_fleet(conn,r["fleet_id"],user)
        return r
    def all_rows(conn,table,user,*,order=None):
        # Table is selected exclusively by fixed internal callsites.
        if table=="fleets":
            return conn.execute("SELECT * FROM fleets"+(" WHERE owner_id=?" if user["role"]!="admin" else "")+" ORDER BY name",
                                (user["id"],) if user["role"]!="admin" else ()).fetchall()
        if table=="vehicles":
            return conn.execute("SELECT v.* FROM vehicles v JOIN fleets f ON v.fleet_id=f.id"+(" WHERE f.owner_id=?" if user["role"]!="admin" else "")+" ORDER BY v.created_at DESC",
                                (user["id"],) if user["role"]!="admin" else ()).fetchall()
        if table=="drivers":
            return conn.execute("SELECT d.user_id FROM drivers d LEFT JOIN fleets f ON d.fleet_id=f.id"+(" WHERE f.owner_id=?" if user["role"]!="admin" else "")+" ORDER BY d.user_id",
                                (user["id"],) if user["role"]!="admin" else ()).fetchall()
        if table=="rides":
            return conn.execute("SELECT r.* FROM rides r LEFT JOIN fleets f ON r.fleet_id=f.id"+(" WHERE f.owner_id=?" if user["role"]!="admin" else "")+" ORDER BY r.created_at DESC LIMIT 500",
                                (user["id"],) if user["role"]!="admin" else ()).fetchall()
        raise RuntimeError("Unknown list source")
    def dashboard(conn,user):
        fleets=all_rows(conn,"fleets",user)
        vehicles=all_rows(conn,"vehicles",user)
        drivers=all_rows(conn,"drivers",user)
        active=0; completed=0; gross=0
        if user["role"]=="admin":
            rider_count=conn.execute("SELECT COUNT(*) FROM users WHERE role='rider'").fetchone()[0]
            online=conn.execute("SELECT COUNT(*) FROM drivers WHERE online=1").fetchone()[0]
            active=conn.execute("SELECT COUNT(*) FROM rides WHERE status IN ('requested','accepted','arrived','in_progress')").fetchone()[0]
            completed,gross=conn.execute("SELECT COUNT(*),COALESCE(SUM(fare_cents),0) FROM rides WHERE status='completed' AND currency=?",(currency,)).fetchone()
            tickets=conn.execute("SELECT COUNT(*) FROM support WHERE status='open'").fetchone()[0]
        else:
            rider_count=conn.execute("SELECT COUNT(DISTINCT rider_id) FROM rides r JOIN fleets f ON r.fleet_id=f.id WHERE f.owner_id=?",(user["id"],)).fetchone()[0]
            online=conn.execute("SELECT COUNT(*) FROM drivers d JOIN fleets f ON d.fleet_id=f.id WHERE d.online=1 AND f.owner_id=?",(user["id"],)).fetchone()[0]
            active=conn.execute("SELECT COUNT(*) FROM rides r JOIN fleets f ON r.fleet_id=f.id WHERE f.owner_id=? AND r.status IN ('accepted','arrived','in_progress')",(user["id"],)).fetchone()[0]
            completed,gross=conn.execute("SELECT COUNT(*),COALESCE(SUM(fare_cents),0) FROM rides r JOIN fleets f ON r.fleet_id=f.id WHERE f.owner_id=? AND r.status='completed' AND r.currency=?",(user["id"],currency)).fetchone()
            tickets=0
        return {"rider_count":rider_count,"driver_count":len(drivers),"online_drivers":online,"active_rides":active,
                "completed_rides":completed,"revenue_cents":gross,"gross_fare_cents":gross,"driver_earnings_cents":int(gross*.8),
                "fleet_share_cents":int(gross*.2),"fleet_count":len(fleets),"vehicle_count":len(vehicles),
                "open_tickets":tickets,"currency":currency,"settled":False}
    @api.get("/admin/dashboard")
    def admin_dashboard(user=Depends(require_admin)):
        with store.connect() as conn: return dashboard(conn,user)
    @api.get("/fleet/dashboard")
    def fleet_dashboard(user=Depends(fleet_owner)):
        with store.connect() as conn: return dashboard(conn,user)
    @api.get("/admin/users")
    def admin_users(user=Depends(require_admin)):
        with store.connect() as conn: return [public_user(r) for r in conn.execute("SELECT * FROM users ORDER BY created_at DESC LIMIT 1000")]
    @api.get("/admin/drivers")
    def admin_drivers(user=Depends(require_admin)):
        with store.connect() as conn: return [driver_profile(conn,r["user_id"]) for r in all_rows(conn,"drivers",user)]
    @api.get("/fleet/drivers")
    def fleet_drivers(user=Depends(fleet_owner)):
        with store.connect() as conn: return [driver_profile(conn,r["user_id"]) for r in all_rows(conn,"drivers",user)]

    def approve(id,data,user,driver_only=False):
        with store.connect(write=True) as conn:
            r=one(conn,"SELECT * FROM users WHERE id=?",(id,),"User not found")
            if r["role"]=="admin" or (driver_only and r["role"]!="driver"):
                fail(403,"Cannot modify this account")
            if r["role"] in ("rider","business_manager","business_member") and not data.approved:
                # No rider suspension until active rides are settled.
                if conn.execute("SELECT id FROM rides WHERE rider_id=? AND status IN ('requested','accepted','arrived','in_progress')",(id,)).fetchone():
                    fail(409,"Rider has an active ride")
            if not data.approved and conn.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='delivery_jobs'").fetchone():
                if r["role"] in ("rider","merchant","business_manager","business_member"):
                    if conn.execute("SELECT 1 FROM delivery_jobs WHERE sender_id=? AND status IN ('requested','accepted','picked_up','in_transit')",(id,)).fetchone():
                        fail(409,"Sender has an active delivery")
                if r["role"]=="courier":
                    if conn.execute("SELECT 1 FROM delivery_jobs WHERE courier_id=? AND status IN ('accepted','picked_up','in_transit')",(id,)).fetchone():
                        fail(409,"Courier has an active delivery")
                    conn.execute("UPDATE courier_profiles SET online=0 WHERE user_id=?",(id,))
            if not data.approved and conn.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='food_orders'").fetchone():
                active_order="""(o.status IN ('placed','accepted','preparing') OR
                     (o.status='ready' AND (d.id IS NULL OR d.status IN ('requested','accepted','picked_up','in_transit'))))"""
                if r["role"]=="merchant":
                    if conn.execute("SELECT 1 FROM food_orders o JOIN merchant_stores s ON s.id=o.store_id LEFT JOIN delivery_jobs d ON d.id=o.delivery_id WHERE s.owner_id=? AND "+active_order,(id,)).fetchone():
                        fail(409,"Merchant has an active food order")
                if r["role"] in ("rider","business_manager","business_member"):
                    if conn.execute("SELECT 1 FROM food_orders o LEFT JOIN delivery_jobs d ON d.id=o.delivery_id WHERE o.consumer_id=? AND "+active_order,(id,)).fetchone():
                        fail(409,"Consumer has an active food order")
            if r["role"]=="driver" and not data.approved:
                if has_active_driver_ride(conn,id): fail(409,"Driver has an active ride")
                conn.execute("UPDATE drivers SET online=0 WHERE user_id=?",(id,))
            if r["role"]=="fleet_owner" and not data.approved:
                if conn.execute("SELECT r.id FROM rides r JOIN fleets f ON r.fleet_id=f.id WHERE f.owner_id=? AND r.status IN ('accepted','arrived','in_progress')",(id,)).fetchone():
                    fail(409,"Owner's fleet has active rides")
            conn.execute("UPDATE users SET approved=? WHERE id=?",(int(data.approved),id))
            if not data.approved:
                conn.execute("DELETE FROM sessions WHERE user_id=?",(id,))
            audit(conn,user["id"],"user.approved" if data.approved else "user.unapproved",id)
            if bool(r["approved"]) != data.approved: account_notification(conn,id,data.approved)
            return driver_profile(conn,id) if r["role"]=="driver" else public_user(one(conn,"SELECT * FROM users WHERE id=?",(id,)))
    @api.post("/admin/drivers/{id}/approve")
    def approve_driver(id:str,data:m.Approval,user=Depends(require_admin)): return approve(id,data,user,True)
    @api.post("/admin/users/{id}/approve")
    def approve_user(id:str,data:m.Approval,user=Depends(require_admin)): return approve(id,data,user)
    def validate_owner(conn,owner_id):
        if owner_id:
            owner=one(conn,"SELECT * FROM users WHERE id=? AND role='fleet_owner' AND approved=1",(owner_id,),"Approved fleet owner not found")
            return owner
        return None

    @api.get("/admin/fleets")
    def admin_fleets(user=Depends(require_admin)):
        with store.connect() as conn: return [fleet_view(conn,r) for r in all_rows(conn,"fleets",user)]
    @api.get("/fleet/fleets")
    def my_fleets(user=Depends(fleet_owner)):
        with store.connect() as conn: return [fleet_view(conn,r) for r in all_rows(conn,"fleets",user)]
    @api.post("/admin/fleets",status_code=201)
    def create_fleet(data:m.FleetCreate,user=Depends(require_admin)):
        with store.connect(write=True) as conn:
            owner=validate_owner(conn,data.owner_id)
            id=uid()
            conn.execute("INSERT INTO fleets(id,name,owner_name,contact_email,owner_id,status,created_at) VALUES(?,?,?,?,?,?,?)",
                (id,data.name,data.owner_name or (owner["name"] if owner else None),data.contact_email or (owner["email"] if owner else None),data.owner_id,data.status,now()))
            audit(conn,user["id"],"fleet.created",id)
            return fleet_view(conn,one(conn,"SELECT * FROM fleets WHERE id=?",(id,)))
    @api.patch("/admin/fleets/{id}")
    def update_fleet(id:str,data:m.FleetPatch,user=Depends(require_admin)):
        with store.connect(write=True) as conn:
            r=owned_fleet(conn,id,user)
            changes=data.model_dump(exclude_unset=True)
            for field in ("name","status"):
                if field in changes and changes[field] is None: fail(422,f"{field} cannot be null")
            if "owner_id" in changes: validate_owner(conn,changes["owner_id"])
            if (changes.get("status")=="suspended" or ("owner_id" in changes and changes["owner_id"]!=r["owner_id"])):
                if conn.execute("SELECT 1 FROM rides WHERE fleet_id=? AND status IN ('accepted','arrived','in_progress')",(id,)).fetchone():
                    fail(409,"Fleet has active rides")
            if "status" in changes and changes["status"]=="suspended":
                conn.execute("UPDATE drivers SET online=0 WHERE fleet_id=?",(id,))
            for field,val in changes.items():
                conn.execute(f"UPDATE fleets SET {field}=? WHERE id=?",(val,id))
            if changes: audit(conn,user["id"],"fleet.updated",id,",".join(sorted(changes)))
            return fleet_view(conn,one(conn,"SELECT * FROM fleets WHERE id=?",(id,)))

    @api.get("/admin/vehicles")
    def admin_vehicles(user=Depends(require_admin)):
        with store.connect() as conn: return [vehicle_view(conn,r) for r in all_rows(conn,"vehicles",user)]
    @api.get("/fleet/vehicles")
    def fleet_vehicles(user=Depends(fleet_owner)):
        with store.connect() as conn: return [vehicle_view(conn,r) for r in all_rows(conn,"vehicles",user)]
    def create_vehicle(data,user):
        with store.connect(write=True) as conn:
            f=owned_fleet(conn,data.fleet_id,user)
            if f["status"]!="active": fail(409,"Fleet suspended")
            id=uid()
            conn.execute("INSERT INTO vehicles(id,fleet_id,make,model,year,plate,color,vehicle_type,capacity,status,created_at) VALUES(?,?,?,?,?,?,?,?,?,?,?)",
                         (id,data.fleet_id,data.make,data.model,data.year,data.plate.upper(),data.color,data.vehicle_type,data.capacity,data.status,now()))
            audit(conn,user["id"],"vehicle.created",id)
            return vehicle_view(conn,one(conn,"SELECT * FROM vehicles WHERE id=?",(id,)))
    @api.post("/admin/vehicles",status_code=201)
    def admin_create_vehicle(data:m.VehicleCreate,user=Depends(require_admin)): return create_vehicle(data,user)
    @api.post("/fleet/vehicles",status_code=201)
    def fleet_create_vehicle(data:m.VehicleCreate,user=Depends(fleet_owner)): return create_vehicle(data,user)
    def update_vehicle(id,data,user):
        with store.connect(write=True) as conn:
            r=owned_vehicle(conn,id,user)
            changes=data.model_dump(exclude_unset=True)
            for field,val in changes.items():
                if val is None and field!="color": fail(422,f"{field} cannot be null")
            if changes.get("fleet_id",r["fleet_id"])!=r["fleet_id"]:
                dst=owned_fleet(conn,changes["fleet_id"],user)
                if dst["status"]!="active": fail(409,"Destination fleet inactive")
                if r["driver_id"]: fail(409,"Unassign driver before transferring vehicle")
            if r["driver_id"] and has_active_driver_ride(conn,r["driver_id"]) and changes:
                fail(409,"Cannot modify a vehicle on an active ride")
            if r["driver_id"] and changes.get("status") in ("inactive","maintenance"):
                conn.execute("UPDATE drivers SET online=0 WHERE user_id=?",(r["driver_id"],))
            for field,val in changes.items():
                conn.execute(f"UPDATE vehicles SET {field}=? WHERE id=?",(val.upper() if field=="plate" else val,id))
            if changes: audit(conn,user["id"],"vehicle.updated",id,",".join(sorted(changes)))
            return vehicle_view(conn,one(conn,"SELECT * FROM vehicles WHERE id=?",(id,)))
    @api.patch("/admin/vehicles/{id}")
    def admin_update_vehicle(id:str,data:m.VehiclePatch,user=Depends(require_admin)): return update_vehicle(id,data,user)
    @api.patch("/fleet/vehicles/{id}")
    def fleet_update_vehicle(id:str,data:m.VehiclePatch,user=Depends(fleet_owner)): return update_vehicle(id,data,user)
    def assign(id,data,user):
        with store.connect(write=True) as conn:
            v=owned_vehicle(conn,id,user); f=owned_fleet(conn,v["fleet_id"],user)
            old=v["driver_id"]
            if old==data.driver_id: return vehicle_view(conn,v)
            if old and has_active_driver_ride(conn,old): fail(409,"Current driver has an active ride")
            if old: conn.execute("UPDATE drivers SET online=0 WHERE user_id=?",(old,))
            if data.driver_id:
                if f["status"]!="active" or v["status"]!="active": fail(409,"Fleet and vehicle must be active")
                d=one(conn,"SELECT d.*,u.approved FROM drivers d JOIN users u ON d.user_id=u.id WHERE d.user_id=?",(data.driver_id,),"Driver not found")
                if not d["approved"]: fail(409,"Driver requires approval")
                if d["fleet_id"]!=v["fleet_id"]:
                    if user["role"]!="admin" or (d["fleet_id"] is not None and d["consent_fleet_id"]!=v["fleet_id"]):
                        fail(409,"Driver must enroll in this fleet before vehicle assignment")
                    conn.execute("UPDATE drivers SET fleet_id=?,online=0,consent_fleet_id=NULL WHERE user_id=?",(v["fleet_id"],data.driver_id))
                if has_active_driver_ride(conn,data.driver_id): fail(409,"New driver has an active ride")
                if conn.execute("SELECT 1 FROM vehicles WHERE driver_id=? AND id<>?",(data.driver_id,id)).fetchone():
                    fail(409,"Driver already assigned to another vehicle")
                conn.execute("UPDATE drivers SET online=0 WHERE user_id=?",(data.driver_id,))
            conn.execute("UPDATE vehicles SET driver_id=? WHERE id=?",(data.driver_id,id))
            audit(conn,user["id"],"vehicle.assigned",id,data.driver_id or "unassigned")
            vehicle_assignment_notification(conn,id,v["fleet_id"],old,data.driver_id)
            return vehicle_view(conn,one(conn,"SELECT * FROM vehicles WHERE id=?",(id,)))
    @api.post("/admin/vehicles/{id}/assign")
    def admin_assign(id:str,data:m.Assignment,user=Depends(require_admin)): return assign(id,data,user)
    @api.post("/fleet/vehicles/{id}/assign")
    def fleet_assign(id:str,data:m.Assignment,user=Depends(fleet_owner)): return assign(id,data,user)
    def enroll(driver_id,data,user):
        with store.connect(write=True) as conn:
            f=owned_fleet(conn,data.fleet_id,user)
            if f["status"]!="active": fail(409,"Fleet suspended")
            d=one(conn,"SELECT d.*,u.approved FROM drivers d JOIN users u ON d.user_id=u.id WHERE d.user_id=?",(driver_id,),"Driver not found")
            if not d["approved"]: fail(409,"Driver requires approval")
            if d["fleet_id"]==data.fleet_id: return driver_profile(conn,driver_id)
            if d["consent_fleet_id"]!=data.fleet_id: fail(409,"Driver consent required")
            if has_active_driver_ride(conn,driver_id): fail(409,"Driver has an active ride")
            conn.execute("UPDATE vehicles SET driver_id=NULL WHERE driver_id=?",(driver_id,))
            conn.execute("UPDATE drivers SET fleet_id=?,consent_fleet_id=NULL,online=0 WHERE user_id=?",(data.fleet_id,driver_id))
            audit(conn,user["id"],"fleet.driver_enrolled",data.fleet_id,driver_id)
            fleet_driver_notification(conn,driver_id,data.fleet_id)
            return driver_profile(conn,driver_id)
    @api.post("/fleet/drivers/{driver_id}/enroll")
    def fleet_enroll(driver_id:str,data:m.Enrollment,user=Depends(fleet_owner)): return enroll(driver_id,data,user)
    @api.post("/admin/drivers/{driver_id}/enroll")
    def admin_enroll(driver_id:str,data:m.Enrollment,user=Depends(require_admin)): return enroll(driver_id,data,user)
    @api.get("/admin/rides")
    def admin_rides(user=Depends(require_admin)):
        with store.connect() as conn: return [ride_view(conn,r) for r in all_rows(conn,"rides",user)]
    @api.get("/fleet/rides")
    def fleet_rides(user=Depends(fleet_owner)):
        with store.connect() as conn: return [ride_view(conn,r) for r in all_rows(conn,"rides",user)]
    @api.get("/admin/support")
    def admin_support(user=Depends(require_admin)):
        with store.connect() as conn: return [dict(r) for r in conn.execute("SELECT * FROM support ORDER BY CASE category WHEN 'safety' THEN 0 ELSE 1 END,created_at DESC LIMIT 500")]
    @api.patch("/admin/support/{id}")
    def edit_ticket(id:str,data:m.TicketUpdate,user=Depends(require_admin)):
        with store.connect(write=True) as conn:
            one(conn,"SELECT * FROM support WHERE id=?",(id,),"Ticket not found")
            conn.execute("UPDATE support SET status=?,response=?,updated_at=? WHERE id=?",(data.status,data.response,now(),id))
            audit(conn,user["id"],"support.updated",id,data.status)
            support_updated_notification(conn,dict(one(conn,"SELECT * FROM support WHERE id=?",(id,))))
            return dict(one(conn,"SELECT * FROM support WHERE id=?",(id,)))
    @api.get("/admin/audit")
    def audit_events(user=Depends(require_admin)):
        with store.connect() as conn:
            return [dict(r) for r in conn.execute("SELECT a.*,u.name AS actor_name FROM audit_events a JOIN users u ON a.actor_id=u.id ORDER BY a.created_at DESC,a.rowid DESC LIMIT 500")]
    @api.get("/admin/pricing")
    def get_pricing(user=Depends(require_admin)):
        with store.connect() as conn: return {**price(conn),"currency":currency}
    @api.patch("/admin/pricing")
    def update_pricing(data:m.PricingPatch,user=Depends(require_admin)):
        changes=data.model_dump(exclude_unset=True,exclude_none=True)
        with store.connect(write=True) as conn:
            for key,val in changes.items():
                conn.execute("INSERT INTO pricing(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value",(key,val))
            if changes: audit(conn,user["id"],"pricing.updated",None,",".join(sorted(changes)))
            return {**price(conn),"currency":currency}





