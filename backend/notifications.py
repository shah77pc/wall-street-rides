"""Durable, private in-app notification inbox.

Writes are made inside the same SQLite transaction as source events. This module
does not contact a push, SMS or email provider. Messages deliberately omit trip
addresses, coordinates, chat contents and sensitive eligibility information.
"""
from __future__ import annotations

import math
from fastapi import Depends, HTTPException, Query
from storage import uid, now

FIELDS="id,type,title,message,ride_id,support_id,created_at,read_at"

def notify(conn,user_id,kind,title,message,*,ride_id=None,support_id=None,event_key=None):
    if not user_id:
        return
    conn.execute("""
      INSERT INTO notifications(id,user_id,type,title,message,ride_id,support_id,created_at,read_at,event_key)
      VALUES(?,?,?,?,?,?,?,?,NULL,?)
      ON CONFLICT(user_id,event_key) DO NOTHING
    """,(uid(),user_id,kind,title,message,ride_id,support_id,now(),event_key or uid()))

def _distance(a,b,c,d):
    p1,p2=math.radians(a),math.radians(c)
    dp=p2-p1; dl=math.radians(d-b)
    x=math.sin(dp/2)**2+math.cos(p1)*math.cos(p2)*math.sin(dl/2)**2
    return 6371.0088*2*math.asin(math.sqrt(max(0,min(1,x))))

def _eligible_requests(conn,ride_id=None,driver_id=None):
    # Same local dispatch constraints as GET /driver/requests; declined rides excluded.
    conditions=["r.status='requested'","u.approved=1","d.online=1","v.status='active'","f.status='active'",
                "r.vehicle_type=v.vehicle_type",
                "NOT EXISTS(SELECT 1 FROM rides active WHERE active.driver_id=d.user_id AND active.status IN ('accepted','arrived','in_progress'))",
                "NOT EXISTS(SELECT 1 FROM ride_declines rd WHERE rd.ride_id=r.id AND rd.driver_id=d.user_id)"]
    args=[]
    if ride_id is not None: conditions.append("r.id=?");args.append(ride_id)
    if driver_id is not None: conditions.append("d.user_id=?");args.append(driver_id)
    query="""SELECT r.id AS ride_id,r.pickup_lat,r.pickup_lng,d.user_id,d.lat,d.lng
      FROM rides r JOIN vehicles v ON v.vehicle_type=r.vehicle_type
      JOIN drivers d ON d.user_id=v.driver_id JOIN users u ON u.id=d.user_id
      JOIN fleets f ON f.id=v.fleet_id WHERE """+" AND ".join(conditions)
    for row in conn.execute(query,args):
        if row["lat"] is None or _distance(row["lat"],row["lng"],row["pickup_lat"],row["pickup_lng"])<=50:
            yield row

def dispatch_notifications(conn,*,ride_id=None,driver_id=None):
    for row in _eligible_requests(conn,ride_id,driver_id):
        notify(conn,row["user_id"],"ride_requested","New ride request","A ride request was available in your dispatch area. Open the live queue to see its current availability.",
               ride_id=row["ride_id"],event_key=f"dispatch:{row['ride_id']}")

RIDE_EVENTS={
    "requested":("ride_requested","Ride requested","Your ride request has been submitted. Check the live ride to see its status."),
    "accepted":("ride_accepted","Ride accepted","A driver has accepted the ride."),
    "arrived":("ride_arrived","Driver arrived","The driver has marked arrival at the pickup."),
    "in_progress":("ride_started","Ride started","The ride is now in progress."),
    "completed":("ride_completed","Ride completed","The trip has been completed. View the trip for fare and payment details."),
    "cancelled":("ride_cancelled","Ride cancelled","This ride was cancelled. View the trip for its current record."),
}

def ride_status_notification(conn,ride_id,status):
    if status not in RIDE_EVENTS: return
    row=conn.execute("SELECT rider_id,driver_id,fleet_id FROM rides WHERE id=?",(ride_id,)).fetchone()
    if not row: return
    kind,title,message=RIDE_EVENTS[status]
    recipients={row["rider_id"],row["driver_id"]}
    if row["fleet_id"]:
        fleet=conn.execute("SELECT f.owner_id FROM fleets f JOIN users u ON u.id=f.owner_id WHERE f.id=? AND u.approved=1",(row["fleet_id"],)).fetchone()
        if fleet: recipients.add(fleet["owner_id"])
    for user_id in recipients:
        notify(conn,user_id,kind,title,message,ride_id=ride_id,event_key=f"ride:{ride_id}:{status}")
    if status=="requested":
        dispatch_notifications(conn,ride_id=ride_id)
        for operator in conn.execute("SELECT id FROM users WHERE role='dispatcher' AND approved=1"):
            notify(conn,operator["id"],"ride_requested","Dispatch queue updated","A new ride request awaits dispatch. Open the live operations queue.",
                   ride_id=ride_id,event_key=f"dispatch:staff:{ride_id}")
    elif status in ("completed","cancelled") and row["driver_id"]:
        dispatch_notifications(conn,driver_id=row["driver_id"])

def ride_message_notification(conn,ride_id,sender_id,message_id):
    row=conn.execute("SELECT rider_id,driver_id FROM rides WHERE id=?",(ride_id,)).fetchone()
    if not row: return
    for user_id in {row["rider_id"],row["driver_id"]}-{sender_id,None}:
        notify(conn,user_id,"ride_message","New trip message","A trip participant sent a message. Open the ride chat to read it.",
               ride_id=ride_id,event_key=f"message:{message_id}")

def support_received_notification(conn,ticket):
    support_id=ticket["id"]
    notify(conn,ticket["user_id"],"support_received","Support request received","Your support request has been recorded. This inbox is not an emergency response service.",
           support_id=support_id,ride_id=ticket["ride_id"],event_key=f"support:{support_id}:created")
    urgent=ticket["category"]=="safety"
    for u in conn.execute("SELECT id FROM users WHERE role IN ('admin','support_agent') AND approved=1"):
        notify(conn,u["id"],"support_received","Safety support request" if urgent else "New support request",
               "A support ticket awaits review. Open the support console; no emergency dispatch is implied.",
               support_id=support_id,ride_id=ticket["ride_id"],event_key=f"support:{support_id}:created")

def support_updated_notification(conn,ticket):
    notify(conn,ticket["user_id"],"support_updated","Support request updated","Your support ticket has a new status or response. Open support for details.",
        support_id=ticket["id"],ride_id=ticket["ride_id"],event_key=f"support:{ticket['id']}:{ticket['updated_at']}")

def account_notification(conn,user_id,approved):
    notify(conn,user_id,"account_approval","Account approval updated","Your account is approved." if approved else "Your account approval status has changed. Open your account profile for details.")

def vehicle_assignment_notification(conn,vehicle_id,fleet_id,old_driver,new_driver):
    notify(conn,old_driver,"fleet_vehicle_assignment","Vehicle assignment updated","Your previous vehicle assignment has been changed. Open your driver profile.")
    notify(conn,new_driver,"fleet_vehicle_assignment","Vehicle assigned","Your fleet assigned a vehicle. Open your driver profile.")
    owner=conn.execute("SELECT f.owner_id FROM fleets f JOIN users u ON u.id=f.owner_id WHERE f.id=? AND u.approved=1",(fleet_id,)).fetchone()
    if owner:
        notify(conn,owner["owner_id"],"fleet_vehicle_assignment","Fleet assignment updated","A vehicle assignment in your fleet has changed. Open the fleet console.")

def fleet_driver_notification(conn,driver_id,fleet_id):
    notify(conn,driver_id,"fleet_vehicle_assignment","Fleet enrollment updated","Your fleet enrollment has been updated. Open your driver profile.")
    owner=conn.execute("SELECT f.owner_id FROM fleets f JOIN users u ON u.id=f.owner_id WHERE f.id=? AND u.approved=1",(fleet_id,)).fetchone()
    if owner:
        notify(conn,owner["owner_id"],"fleet_vehicle_assignment","Fleet enrollment updated","An approved driver enrolled in your fleet. Open the fleet console.")

def register_notification_routes(api,store,current_user):
    def unread_count(conn,user_id):
        return conn.execute("SELECT COUNT(*) FROM notifications WHERE user_id=? AND read_at IS NULL",(user_id,)).fetchone()[0]
    def visible(conn,user_id,id):
        row=conn.execute(f"SELECT {FIELDS} FROM notifications WHERE user_id=? AND id=?",(user_id,id)).fetchone()
        if not row: raise HTTPException(404,"Notification not found")
        return row
    @api.get("/notifications")
    def inbox(unread_only:bool=False, limit:int=Query(100,ge=1,le=200),
              before_id:str|None=Query(None,max_length=64), user=Depends(current_user)):
        with store.connect() as conn:
            filters=["user_id=?"];args=[user["id"]]
            if unread_only: filters.append("read_at IS NULL")
            if before_id:
                cursor=visible(conn,user["id"],before_id)
                filters.append("(created_at<? OR (created_at=? AND id<?))")
                args.extend([cursor["created_at"],cursor["created_at"],cursor["id"]])
            rows=conn.execute(f"SELECT {FIELDS} FROM notifications WHERE "+" AND ".join(filters)+" ORDER BY created_at DESC,id DESC LIMIT ?",(*args,limit+1)).fetchall()
            items=[dict(row) for row in rows[:limit]]
            return {"items":items,"unread_count":unread_count(conn,user["id"]),
                    "next_before_id":items[-1]["id"] if len(rows)>limit else None}
    @api.get("/notifications/unread-count")
    def count(user=Depends(current_user)):
        with store.connect() as conn: return {"unread_count":unread_count(conn,user["id"])}
    @api.post("/notifications/read-all")
    def read_all(user=Depends(current_user)):
        with store.connect(write=True) as conn:
            result=conn.execute("UPDATE notifications SET read_at=? WHERE user_id=? AND read_at IS NULL",(now(),user["id"]))
            return {"updated_count":result.rowcount,"unread_count":0}
    @api.post("/notifications/{id}/read")
    def read_one(id:str,user=Depends(current_user)):
        with store.connect(write=True) as conn:
            visible(conn,user["id"],id)
            conn.execute("UPDATE notifications SET read_at=COALESCE(read_at,?) WHERE user_id=? AND id=?",(now(),user["id"],id))
            return dict(visible(conn,user["id"],id))



