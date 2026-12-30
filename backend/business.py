"""Role-scoped business mobility organizations and internal trip ledger.

No external billing or payment processor is used. Reservations are derived
from the existing ride's lifecycle and checked under SQLite's write lock.
"""
from __future__ import annotations

import re
from typing import Literal, Optional
from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel, ConfigDict, Field
from models import RideRequest
from storage import uid, now, hash_password

MAX_CENTS = 1_000_000_000
ACTIVE_RIDE_STATES = ('requested', 'accepted', 'arrived', 'in_progress')


class BusinessRequest(RideRequest):
    member_user_id: Optional[str] = Field(default=None, max_length=100)
    cost_center: str = Field(default='', max_length=100)
    purpose: str = Field(default='', max_length=300)


class OrganizationCreate(BaseModel):
    model_config = ConfigDict(extra='forbid')
    name: str = Field(min_length=1, max_length=140)
    monthly_budget_cents: int = Field(ge=0, le=MAX_CENTS, strict=True)


class OrganizationPatch(BaseModel):
    model_config = ConfigDict(extra='forbid')
    name: Optional[str] = Field(default=None, min_length=1, max_length=140)
    monthly_budget_cents: Optional[int] = Field(default=None, ge=0, le=MAX_CENTS, strict=True)
    active: Optional[bool] = None


class MemberAssign(BaseModel):
    model_config = ConfigDict(extra='forbid')
    user_id: str = Field(min_length=1, max_length=100)
    role: Literal['manager','member']
    monthly_limit_cents: Optional[int] = Field(default=None, ge=0, le=MAX_CENTS, strict=True)


class MemberProvision(BaseModel):
    model_config = ConfigDict(extra='forbid')
    name: str = Field(min_length=1,max_length=140)
    email: str = Field(min_length=3,max_length=254)
    password: str = Field(min_length=14,max_length=128)
    phone: Optional[str] = Field(default=None,max_length=50)
    role: Literal['manager','member'] = 'member'
    monthly_limit_cents: Optional[int] = Field(default=None,ge=0,le=MAX_CENTS,strict=True)


class MemberPatch(BaseModel):
    model_config = ConfigDict(extra='forbid')
    monthly_limit_cents: Optional[int] = Field(default=None, ge=0, le=MAX_CENTS, strict=True)
    active: Optional[bool] = None


class BusinessCancel(BaseModel):
    model_config = ConfigDict(extra='forbid')
    reason: str = Field(default='', max_length=300)


def initialize_business_schema(store, currency, demo=False):
    with store.connect(write=True) as conn:
        conn.execute("""CREATE TABLE IF NOT EXISTS business_organizations(
            id TEXT PRIMARY KEY, name TEXT NOT NULL, currency TEXT NOT NULL,
            monthly_budget_cents INTEGER NOT NULL CHECK(monthly_budget_cents >= 0),
            active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1)),
            created_at TEXT NOT NULL, updated_at TEXT NOT NULL
        )""")
        conn.execute("""CREATE TABLE IF NOT EXISTS business_memberships(
            user_id TEXT PRIMARY KEY REFERENCES users(id),
            organization_id TEXT NOT NULL REFERENCES business_organizations(id),
            member_role TEXT NOT NULL CHECK(member_role IN('manager','member')),
            monthly_limit_cents INTEGER CHECK(monthly_limit_cents IS NULL OR monthly_limit_cents >= 0),
            active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1)),
            created_at TEXT NOT NULL, updated_at TEXT NOT NULL
        )""")
        conn.execute("""CREATE INDEX IF NOT EXISTS business_members_org
            ON business_memberships(organization_id, active)""")
        conn.execute("""CREATE TABLE IF NOT EXISTS business_trip_billings(
            id TEXT PRIMARY KEY, organization_id TEXT NOT NULL REFERENCES business_organizations(id),
            member_user_id TEXT NOT NULL REFERENCES users(id),
            booked_by_user_id TEXT NOT NULL REFERENCES users(id),
            ride_id TEXT NOT NULL UNIQUE REFERENCES rides(id),
            fare_cents INTEGER NOT NULL CHECK(fare_cents >= 0), currency TEXT NOT NULL,
            cost_center TEXT NOT NULL DEFAULT '', purpose TEXT NOT NULL DEFAULT '',
            created_at TEXT NOT NULL
        )""")
        conn.execute("""CREATE INDEX IF NOT EXISTS business_billings_org_period
            ON business_trip_billings(organization_id,created_at,id)""")
        conn.execute("""CREATE INDEX IF NOT EXISTS business_billings_member_period
            ON business_trip_billings(member_user_id,created_at,id)""")
        # Demo data are created only when the operator explicitly enables demo.
        if demo:
            manager=conn.execute("SELECT id FROM users WHERE email=? AND role='business_manager'",('business@example.test',)).fetchone()
            employee=conn.execute("SELECT id FROM users WHERE email=? AND role='business_member'",('employee@example.test',)).fetchone()
            if manager and employee:
                org='demo-business-organization'
                ts=now()
                conn.execute("""INSERT OR IGNORE INTO business_organizations
                    (id,name,currency,monthly_budget_cents,active,created_at,updated_at)
                    VALUES(?,?,?,?,1,?,?)""",(org,'Wall Street Demo Business',currency,500000,ts,ts))
                for user,role,cap in ((manager,'manager',250000),(employee,'member',100000)):
                    conn.execute("""INSERT OR IGNORE INTO business_memberships
                        (user_id,organization_id,member_role,monthly_limit_cents,active,created_at,updated_at)
                        VALUES(?,?,?,?,1,?,?)""",(user['id'],org,role,cap,ts,ts))


def register_business_routes(api: APIRouter, store, current_user, require_admin, currency, route_metrics, demo=False):
    from main import estimate, ride_view, event, fail, one, audit
    initialize_business_schema(store,currency,demo)

    def period():
        return now()[:7]

    def org_view(row, include_budget=True):
        result={'id':row['id'],'name':row['name'],'currency':row['currency'],
                'active':bool(row['active']),'created_at':row['created_at'],'updated_at':row['updated_at']}
        if include_budget: result['monthly_budget_cents']=row['monthly_budget_cents']
        return result

    def scope(conn,user,manager=False,booking=False):
        if user['role'] not in ('business_manager','business_member') or not user['approved']:
            fail(403,'An approved business membership is required')
        m=conn.execute("""SELECT m.*,u.name,u.email,u.role AS user_role,u.approved
            FROM business_memberships m JOIN users u ON u.id=m.user_id WHERE m.user_id=?""",(user['id'],)).fetchone()
        if not m or not m['active'] or not m['approved']:
            fail(403,'No active business membership')
        expected='business_manager' if m['member_role']=='manager' else 'business_member'
        if user['role']!=expected or m['user_role']!=expected:
            fail(403,'Business role does not match organization membership')
        if manager and m['member_role']!='manager':
            fail(403,'Organization manager access is required')
        org=one(conn,'SELECT * FROM business_organizations WHERE id=?',(m['organization_id'],),'Organization not found')
        if booking and not org['active']: fail(403,'Organization is not accepting bookings')
        if booking and org['currency']!=currency: fail(409,'Organization currency requires administrator review')
        return m,org

    def usage(conn,org_id,member_id=None):
        query="""SELECT
            COALESCE(SUM(CASE WHEN r.status='completed' THEN b.fare_cents ELSE 0 END),0) AS posted,
            COALESCE(SUM(CASE WHEN r.status IN('requested','accepted','arrived','in_progress') THEN b.fare_cents ELSE 0 END),0) AS reserved,
            COALESCE(SUM(CASE WHEN r.status='cancelled' THEN b.fare_cents ELSE 0 END),0) AS voided
            FROM business_trip_billings b JOIN rides r ON r.id=b.ride_id
            WHERE b.organization_id=? AND substr(b.created_at,1,7)=?"""
        args=[org_id,period()]
        if member_id is not None:
            query+=' AND b.member_user_id=?'
            args.append(member_id)
        row=conn.execute(query,args).fetchone()
        return {'posted_cents':row['posted'],'reserved_cents':row['reserved'],
                'voided_cents':row['voided'],'used_cents':row['posted']+row['reserved']}

    def availability(conn,org,member):
        organization_usage=usage(conn,org['id'])
        individual_usage=usage(conn,org['id'],member['user_id'])
        organization_remaining=max(0,org['monthly_budget_cents']-organization_usage['used_cents'])
        cap=member['monthly_limit_cents']
        member_remaining=None if cap is None else max(0,cap-individual_usage['used_cents'])
        available=organization_remaining if member_remaining is None else min(organization_remaining,member_remaining)
        return organization_usage,individual_usage,organization_remaining,member_remaining,available

    def member_view(conn,row):
        usage_values=usage(conn,row['organization_id'],row['user_id'])
        cap=row['monthly_limit_cents']
        return {'user_id':row['user_id'],'organization_id':row['organization_id'],
                'name':row['name'],'email':row['email'],'member_role':row['member_role'],
                'active':bool(row['active']),'monthly_limit_cents':cap,
                'period':period(),**usage_values,
                'remaining_cents':None if cap is None else max(0,cap-usage_values['used_cents'])}

    def target_member(conn,own,org,requested_id):
        target=requested_id or own['user_id']
        if own['member_role']!='manager' and target!=own['user_id']:
            fail(403,'Members can only book their own trips')
        m=one(conn,"""SELECT m.*,u.name,u.email,u.role AS user_role,u.approved
            FROM business_memberships m JOIN users u ON u.id=m.user_id
            WHERE m.organization_id=? AND m.user_id=?""",(org['id'],target),'Organization member not found')
        expected='business_manager' if m['member_role']=='manager' else 'business_member'
        if not m['active'] or not m['approved'] or m['user_role']!=expected:
            fail(403,'Member cannot book business trips')
        return m

    def billing_view(conn,row):
        ride=one(conn,'SELECT * FROM rides WHERE id=?',(row['ride_id'],),'Ride not found')
        status='posted' if ride['status']=='completed' else 'void' if ride['status']=='cancelled' else 'reserved'
        member=one(conn,'SELECT name FROM users WHERE id=?',(row['member_user_id'],),'Member not found')
        return {'id':row['id'],'organization_id':row['organization_id'],'ride_id':row['ride_id'],
                'member_user_id':row['member_user_id'],'member_name':member['name'],
                'booked_by_user_id':row['booked_by_user_id'],'fare_cents':row['fare_cents'],
                'currency':row['currency'],'billing_status':status,'billing_mode':'internal_test_ledger',
                'cost_center':row['cost_center'],'purpose':row['purpose'],'created_at':row['created_at'],
                'ride':ride_view(conn,ride)}

    def billing_scope(conn,user,record_id):
        own,org=scope(conn,user)
        args=[org['id'],record_id]
        sql='SELECT * FROM business_trip_billings WHERE organization_id=? AND id=?'
        if own['member_role']!='manager':
            sql+=' AND member_user_id=?';args.append(own['user_id'])
        return own,org,one(conn,sql,args,'Business trip not found')

    @api.get('/business/organization')
    def business_organization(user=Depends(current_user)):
        with store.connect() as conn:
            m,org=scope(conn,user)
            manager=m['member_role']=='manager'
            org_used,member_used,org_remaining,member_remaining,available=availability(conn,org,m)
            spend={'period':period(),'member_monthly_limit_cents':m['monthly_limit_cents'],
                   **{'member_'+key:val for key,val in member_used.items()},
                   'member_remaining_cents':member_remaining,'bookable_remaining_cents':available}
            if manager:
                spend.update({'organization_monthly_budget_cents':org['monthly_budget_cents'],
                   **{'organization_'+key:val for key,val in org_used.items()},
                   'organization_remaining_cents':org_remaining})
            return {'organization':org_view(org,manager),'membership':member_view(conn,m),
                    'is_manager':manager,'spend':spend}

    @api.get('/business/spend')
    def business_spend(user=Depends(current_user)):
        return business_organization(user)['spend']

    @api.get('/business/members')
    def business_members(user=Depends(current_user)):
        with store.connect() as conn:
            m,org=scope(conn,user)
            sql="""SELECT m.*,u.name,u.email FROM business_memberships m JOIN users u ON u.id=m.user_id
                   WHERE m.organization_id=?"""
            args=[org['id']]
            if m['member_role']!='manager': sql+=' AND m.user_id=?';args.append(m['user_id'])
            sql+=' ORDER BY u.name,m.user_id'
            return [member_view(conn,row) for row in conn.execute(sql,args)]

    @api.patch('/business/members/{member_user_id}')
    def update_business_member(member_user_id:str,data:MemberPatch,user=Depends(current_user)):
        with store.connect(write=True) as conn:
            own,org=scope(conn,user,manager=True)
            member=one(conn,"""SELECT m.*,u.name,u.email FROM business_memberships m JOIN users u
                ON u.id=m.user_id WHERE m.organization_id=? AND m.user_id=?""",
                (org['id'],member_user_id),'Organization member not found')
            # Managers may set employee limits and suspend employees, but cannot alter
            # another manager's authority or deactivate themselves.
            if member['member_role']=='manager' and member['user_id']!=own['user_id']:
                fail(403,'Cannot modify another manager')
            cap=data.monthly_limit_cents if 'monthly_limit_cents' in data.model_fields_set else member['monthly_limit_cents']
            active=bool(member['active']) if data.active is None else data.active
            if not active and member['member_role']=='manager': fail(403,'Only an administrator may deactivate managers')
            if cap is not None and cap>org['monthly_budget_cents']: fail(422,'Member limit exceeds organization budget')
            if not active and conn.execute("""SELECT 1 FROM rides WHERE rider_id=?
                AND status IN('requested','accepted','arrived','in_progress')""",(member_user_id,)).fetchone():
                fail(409,'Member has an active trip')
            conn.execute('UPDATE business_memberships SET monthly_limit_cents=?,active=?,updated_at=? WHERE user_id=? AND organization_id=?',
                         (cap,int(active),now(),member_user_id,org['id']))
            audit(conn,user['id'],'business.member_updated',member_user_id,'membership limit or access changed')
            row=one(conn,"""SELECT m.*,u.name,u.email FROM business_memberships m JOIN users u
                ON u.id=m.user_id WHERE m.user_id=?""",(member_user_id,))
            return member_view(conn,row)

    @api.post('/business/rides/estimate')
    def business_estimate(data:BusinessRequest,user=Depends(current_user)):
        with store.connect() as conn:
            own,org=scope(conn,user,booking=True)
            target=target_member(conn,own,org,data.member_user_id)
        metrics=route_metrics(data)
        with store.connect() as conn:
            own,org=scope(conn,user,booking=True)
            target=target_member(conn,own,org,data.member_user_id)
            quote=estimate(data,conn,currency,metrics)
            *_,available=availability(conn,org,target)
            return {**quote,'member_user_id':target['user_id'],
                    'bookable_remaining_cents':available,'eligible':quote['fare_cents']<=available,
                    'billing_mode':'internal_test_ledger'}

    @api.post('/business/rides',status_code=201)
    def book_business_ride(data:BusinessRequest,user=Depends(current_user)):
        with store.connect() as conn:
            own,org=scope(conn,user,booking=True)
            target_member(conn,own,org,data.member_user_id)
        metrics=route_metrics(data)
        with store.connect(write=True) as conn:
            # The write transaction serializes the active-trip check and both
            # monthly caps with ride + ledger insertion (no double spending).
            own,org=scope(conn,user,booking=True)
            target=target_member(conn,own,org,data.member_user_id)
            fare=estimate(data,conn,currency,metrics)
            *_,available=availability(conn,org,target)
            if fare['fare_cents']>available: fail(409,'Organization or member spending limit reached')
            if conn.execute("""SELECT 1 FROM rides WHERE rider_id=?
                AND status IN('requested','accepted','arrived','in_progress')""",(target['user_id'],)).fetchone():
                fail(409,'Member already has an active ride')
            ride_id,billing_id,ts=uid(),uid(),now()
            conn.execute("""INSERT INTO rides(id,rider_id,status,pickup_address,pickup_lat,pickup_lng,
                dropoff_address,dropoff_lat,dropoff_lng,vehicle_type,distance_km,duration_min,fare_cents,currency,
                created_at,updated_at) VALUES(?,?,'requested',?,?,?,?,?,?,?,?,?,?,?,?,?)""",
                (ride_id,target['user_id'],data.pickup.address,data.pickup.lat,data.pickup.lng,
                 data.dropoff.address,data.dropoff.lat,data.dropoff.lng,data.vehicle_type,
                 fare['distance_km'],fare['duration_min'],fare['fare_cents'],currency,ts,ts))
            conn.execute("""INSERT INTO business_trip_billings(id,organization_id,member_user_id,
                booked_by_user_id,ride_id,fare_cents,currency,cost_center,purpose,created_at)
                VALUES(?,?,?,?,?,?,?,?,?,?)""",(billing_id,org['id'],target['user_id'],own['user_id'],
                ride_id,fare['fare_cents'],currency,data.cost_center.strip(),data.purpose.strip(),ts))
            event(conn,ride_id,own['user_id'],'requested')
            audit(conn,user['id'],'business.trip_booked',billing_id,'internal test ledger reserved')
            return billing_view(conn,one(conn,'SELECT * FROM business_trip_billings WHERE id=?',(billing_id,)))

    @api.get('/business/rides')
    def business_rides(limit:int=Query(default=100,ge=1,le=200),before_id:Optional[str]=None,user=Depends(current_user)):
        with store.connect() as conn:
            own,org=scope(conn,user)
            query='SELECT * FROM business_trip_billings WHERE organization_id=?'
            args=[org['id']]
            if own['member_role']!='manager':
                query+=' AND member_user_id=?';args.append(own['user_id'])
            if before_id:
                _,_,cursor=billing_scope(conn,user,before_id)
                query+=' AND (created_at<? OR (created_at=? AND id<?))'
                args.extend([cursor['created_at'],cursor['created_at'],cursor['id']])
            query+=' ORDER BY created_at DESC,id DESC LIMIT ?';args.append(limit+1)
            rows=conn.execute(query,args).fetchall()
            return {'items':[billing_view(conn,row) for row in rows[:limit]],
                    'next_before_id':rows[limit-1]['id'] if len(rows)>limit else None}

    @api.get('/business/rides/by-ride/{ride_id}')
    def business_ride_by_ride(ride_id:str,user=Depends(current_user)):
        with store.connect() as conn:
            own,org=scope(conn,user)
            sql='SELECT * FROM business_trip_billings WHERE organization_id=? AND ride_id=?'
            args=[org['id'],ride_id]
            if own['member_role']!='manager':
                sql+=' AND member_user_id=?';args.append(own['user_id'])
            return billing_view(conn,one(conn,sql,args,'Business trip not found'))

    @api.get('/business/rides/{record_id}')
    def business_ride(record_id:str,user=Depends(current_user)):
        with store.connect() as conn:
            _,_,record=billing_scope(conn,user,record_id)
            return billing_view(conn,record)

    @api.post('/business/rides/{record_id}/cancel')
    def cancel_business_ride(record_id:str,data:BusinessCancel,user=Depends(current_user)):
        with store.connect(write=True) as conn:
            own,org,record=billing_scope(conn,user,record_id)
            ride=one(conn,'SELECT * FROM rides WHERE id=?',(record['ride_id'],),'Ride not found')
            if ride['status']=='cancelled': return billing_view(conn,record)
            if ride['status'] not in ('requested','accepted','arrived'):
                fail(409,'Only a ride before pickup may be cancelled')
            conn.execute("UPDATE rides SET status='cancelled',cancel_reason=?,cancelled_by=?,updated_at=? WHERE id=?",
                         (data.reason.strip(),user['id'],now(),ride['id']))
            event(conn,ride['id'],user['id'],'cancelled')
            audit(conn,user['id'],'business.trip_cancelled',record_id,'internal test reservation released')
            return billing_view(conn,record)

    def provision_member(conn,org,data,allow_manager,actor_id):
        if not org['active']:fail(403,'Organization is not accepting new memberships')
        if data.role=='manager' and not allow_manager:fail(403,'Only an administrator may provision managers')
        name=data.name.strip()
        email=data.email.strip().lower()
        if not name or not re.fullmatch(r'[^@\s]+@[^@\s]+\.[^@\s]+',email):
            fail(422,'Valid name and email are required')
        if data.monthly_limit_cents is not None and data.monthly_limit_cents>org['monthly_budget_cents']:
            fail(422,'Member limit exceeds organization budget')
        if conn.execute('SELECT 1 FROM users WHERE lower(email)=?',(email,)).fetchone():
            fail(409,'Email already has an account')
        user_id,ts=uid(),now()
        role='business_manager' if data.role=='manager' else 'business_member'
        conn.execute("""INSERT INTO users(id,name,email,phone,role,password_hash,approved,created_at)
            VALUES(?,?,?,?,?,?,1,?)""",(user_id,name,email,data.phone,role,hash_password(data.password),ts))
        conn.execute("""INSERT INTO business_memberships(user_id,organization_id,member_role,monthly_limit_cents,
            active,created_at,updated_at) VALUES(?,?,?,?,1,?,?)""",(user_id,org['id'],data.role,data.monthly_limit_cents,ts,ts))
        audit(conn,actor_id,'business.account_provisioned',user_id,'approved scoped account and membership created')
        row=one(conn,"""SELECT m.*,u.name,u.email FROM business_memberships m JOIN users u ON u.id=m.user_id
            WHERE m.user_id=?""",(user_id,))
        return member_view(conn,row)

    @api.post('/business/members/provision',status_code=201)
    def manager_provision_member(data:MemberProvision,user=Depends(current_user)):
        with store.connect(write=True) as conn:
            _,org=scope(conn,user,manager=True,booking=True)
            return provision_member(conn,org,data,allow_manager=False,actor_id=user['id'])

    @api.post('/business/admin/organizations/{org_id}/provision',status_code=201)
    def admin_provision_member(org_id:str,data:MemberProvision,_user=Depends(require_admin)):
        with store.connect(write=True) as conn:
            org=one(conn,'SELECT * FROM business_organizations WHERE id=?',(org_id,),'Organization not found')
            return provision_member(conn,org,data,allow_manager=True,actor_id=_user['id'])

    @api.get('/business/admin/organizations')
    def admin_business_organizations(_user=Depends(require_admin)):
        with store.connect() as conn:
            result=[]
            for org in conn.execute('SELECT * FROM business_organizations ORDER BY name,id'):
                count=conn.execute('SELECT COUNT(*) n FROM business_memberships WHERE organization_id=? AND active=1',(org['id'],)).fetchone()['n']
                spending=usage(conn,org['id'])
                result.append({**org_view(org),'period':period(),'active_member_count':count,**spending,
                               'remaining_cents':max(0,org['monthly_budget_cents']-spending['used_cents'])})
            return result

    @api.post('/business/admin/organizations',status_code=201)
    def create_business_organization(data:OrganizationCreate,_user=Depends(require_admin)):
        name=data.name.strip()
        if not name:fail(422,'Organization name is required')
        org,ts=uid(),now()
        with store.connect(write=True) as conn:
            conn.execute("""INSERT INTO business_organizations
                (id,name,currency,monthly_budget_cents,active,created_at,updated_at) VALUES(?,?,?,?,1,?,?)""",
                (org,name,currency,data.monthly_budget_cents,ts,ts))
            audit(conn,_user['id'],'business.organization_created',org,'organization created')
            return org_view(one(conn,'SELECT * FROM business_organizations WHERE id=?',(org,)))

    @api.patch('/business/admin/organizations/{org_id}')
    def admin_update_business_organization(org_id:str,data:OrganizationPatch,_user=Depends(require_admin)):
        with store.connect(write=True) as conn:
            org=one(conn,'SELECT * FROM business_organizations WHERE id=?',(org_id,),'Organization not found')
            name=org['name'] if data.name is None else data.name.strip()
            if not name:fail(422,'Organization name is required')
            budget=org['monthly_budget_cents'] if data.monthly_budget_cents is None else data.monthly_budget_cents
            active=bool(org['active']) if data.active is None else data.active
            conn.execute('UPDATE business_organizations SET name=?,monthly_budget_cents=?,active=?,updated_at=? WHERE id=?',
                         (name,budget,int(active),now(),org_id))
            audit(conn,_user['id'],'business.organization_updated',org_id,'organization settings changed')
            return org_view(one(conn,'SELECT * FROM business_organizations WHERE id=?',(org_id,)))

    @api.get('/business/admin/organizations/{org_id}/members')
    def admin_business_members(org_id:str,_user=Depends(require_admin)):
        with store.connect() as conn:
            one(conn,'SELECT * FROM business_organizations WHERE id=?',(org_id,),'Organization not found')
            return [member_view(conn,row) for row in conn.execute("""SELECT m.*,u.name,u.email FROM business_memberships m
                JOIN users u ON u.id=m.user_id WHERE m.organization_id=? ORDER BY u.name""",(org_id,))]

    @api.post('/business/admin/organizations/{org_id}/members',status_code=201)
    def admin_assign_business_member(org_id:str,data:MemberAssign,_user=Depends(require_admin)):
        with store.connect(write=True) as conn:
            org=one(conn,'SELECT * FROM business_organizations WHERE id=?',(org_id,),'Organization not found')
            target=one(conn,'SELECT * FROM users WHERE id=?',(data.user_id,),'User not found')
            expected='business_manager' if data.role=='manager' else 'business_member'
            if target['role']!=expected or not target['approved']:
                fail(422,'User must have the matching approved business role')
            if data.monthly_limit_cents is not None and data.monthly_limit_cents>org['monthly_budget_cents']:
                fail(422,'Member limit exceeds organization budget')
            membership=conn.execute('SELECT * FROM business_memberships WHERE user_id=?',(data.user_id,)).fetchone()
            if membership and membership['organization_id']!=org_id: fail(409,'User already belongs to an organization')
            ts=now()
            conn.execute("""INSERT INTO business_memberships(user_id,organization_id,member_role,monthly_limit_cents,active,created_at,updated_at)
                VALUES(?,?,?,?,1,?,?) ON CONFLICT(user_id) DO UPDATE SET member_role=excluded.member_role,
                monthly_limit_cents=excluded.monthly_limit_cents,active=1,updated_at=excluded.updated_at""",
                (data.user_id,org_id,data.role,data.monthly_limit_cents,ts,ts))
            audit(conn,_user['id'],'business.member_assigned',data.user_id,'organization membership assigned')
            row=one(conn,"""SELECT m.*,u.name,u.email FROM business_memberships m JOIN users u
                ON u.id=m.user_id WHERE m.user_id=?""",(data.user_id,))
            return member_view(conn,row)


    @api.patch('/business/admin/organizations/{org_id}/members/{member_user_id}')
    def admin_update_member(org_id:str,member_user_id:str,data:MemberPatch,_user=Depends(require_admin)):
        with store.connect(write=True) as conn:
            org=one(conn,'SELECT * FROM business_organizations WHERE id=?',(org_id,),'Organization not found')
            member=one(conn,"""SELECT m.*,u.name,u.email FROM business_memberships m JOIN users u ON u.id=m.user_id
                WHERE m.organization_id=? AND m.user_id=?""",(org_id,member_user_id),'Organization member not found')
            cap=data.monthly_limit_cents if 'monthly_limit_cents' in data.model_fields_set else member['monthly_limit_cents']
            active=bool(member['active']) if data.active is None else data.active
            if cap is not None and cap>org['monthly_budget_cents']:fail(422,'Member limit exceeds organization budget')
            if not active and conn.execute("""SELECT 1 FROM rides WHERE rider_id=?
                AND status IN('requested','accepted','arrived','in_progress')""",(member_user_id,)).fetchone():
                fail(409,'Member has an active trip')
            if active:
                u=one(conn,'SELECT * FROM users WHERE id=?',(member_user_id,))
                expected='business_manager' if member['member_role']=='manager' else 'business_member'
                if u['role']!=expected or not u['approved']:fail(422,'User is not an approved business member')
            conn.execute('UPDATE business_memberships SET monthly_limit_cents=?,active=?,updated_at=? WHERE user_id=? AND organization_id=?',
                         (cap,int(active),now(),member_user_id,org_id))
            audit(conn,_user['id'],'business.member_updated',member_user_id,'membership limit or access changed')
            row=one(conn,"""SELECT m.*,u.name,u.email FROM business_memberships m JOIN users u ON u.id=m.user_id
                WHERE m.user_id=?""",(member_user_id,))
            return member_view(conn,row)
