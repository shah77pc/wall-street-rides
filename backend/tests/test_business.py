"""Isolated business mobility authorization and budget tests."""
from fastapi.testclient import TestClient
from main import create_app

BASE='/api/v1'
RIDE={
    'pickup':{'address':'Pickup','lat':32.7157,'lng':-117.1611},
    'dropoff':{'address':'Destination','lat':32.739,'lng':-117.154},
    'vehicle_type':'standard',
}

def auth(client,email,password='DemoPass123!'):
    response=client.post(BASE+'/auth/login',json={'email':email,'password':password})
    assert response.status_code==200,response.text
    body=response.json()
    return {'Authorization':'Bearer '+body['access_token']},body['user']


def test_business_internal_ledger_and_member_scope(tmp_path):
    with TestClient(create_app(str(tmp_path/'business.db'),demo=True)) as c:
        manager,manager_user=auth(c,'business@example.test')
        employee,employee_user=auth(c,'employee@example.test')
        rider,_=auth(c,'rider@example.test')
        overview=c.get(BASE+'/business/organization',headers=manager)
        assert overview.status_code==200,overview.text
        assert overview.json()['is_manager'] is True
        assert overview.json()['organization']['currency']
        own=c.get(BASE+'/business/organization',headers=employee).json()
        assert own['is_manager'] is False
        assert 'monthly_budget_cents' not in own['organization']
        assert 'organization_used_cents' not in own['spend']
        assert c.get(BASE+'/business/organization',headers=rider).status_code==403
        assert len(c.get(BASE+'/business/members',headers=manager).json())==2
        assert len(c.get(BASE+'/business/members',headers=employee).json())==1

        forbidden=c.post(BASE+'/business/rides',headers=employee,json={**RIDE,'member_user_id':manager_user['id']})
        assert forbidden.status_code==403,forbidden.text
        quote=c.post(BASE+'/business/rides/estimate',headers=manager,
                     json={**RIDE,'member_user_id':employee_user['id'],'cost_center':'Sales'})
        assert quote.status_code==200,quote.text
        assert quote.json()['eligible'] is True
        booked=c.post(BASE+'/business/rides',headers=manager,
                      json={**RIDE,'member_user_id':employee_user['id'],'cost_center':'Sales','purpose':'Site visit'})
        assert booked.status_code==201,booked.text
        record=booked.json()
        assert record['member_user_id']==employee_user['id']
        assert record['booked_by_user_id']==manager_user['id']
        assert record['billing_status']=='reserved'
        assert record['billing_mode']=='internal_test_ledger'
        assert record['ride']['rider_id']==employee_user['id']
        assert record['ride']['status']=='requested'
        fare=record['fare_cents']
        assert fare>0

        employee_list=c.get(BASE+'/business/rides',headers=employee).json()
        assert [x['id'] for x in employee_list['items']]==[record['id']]
        assert c.get(BASE+'/business/rides/by-ride/'+record['ride_id'],headers=manager).status_code==200
        assert c.get(BASE+'/business/rides/by-ride/'+record['ride_id'],headers=employee).status_code==200
        assert c.get(BASE+'/business/spend',headers=employee).json()['member_reserved_cents']==fare
        assert c.get(BASE+'/business/spend',headers=manager).json()['organization_reserved_cents']==fare
        duplicate=c.post(BASE+'/business/rides',headers=manager,json={**RIDE,'member_user_id':employee_user['id']})
        assert duplicate.status_code==409
        assert c.patch(BASE+'/business/members/'+employee_user['id'],headers=employee,json={'monthly_limit_cents':100}).status_code==403

        # Manager cancellation of a scoped employee ride releases both caps.
        cancelled=c.post(BASE+'/business/rides/'+record['id']+'/cancel',headers=manager,json={'reason':'Meeting cancelled'})
        assert cancelled.status_code==200,cancelled.text
        assert cancelled.json()['billing_status']=='void'
        assert c.get(BASE+'/business/spend',headers=manager).json()['organization_reserved_cents']==0
        assert c.get(BASE+'/business/spend',headers=employee).json()['member_reserved_cents']==0
        assert c.get(BASE+'/business/spend',headers=employee).json()['member_voided_cents']==fare
        assert c.post(BASE+'/business/rides/'+record['id']+'/cancel',headers=manager,json={}).status_code==200


def test_business_limits_no_consumer_bypass_and_private_history(tmp_path):
    with TestClient(create_app(str(tmp_path/'caps.db'),demo=True)) as c:
        manager,manager_user=auth(c,'business@example.test')
        employee,employee_user=auth(c,'employee@example.test')
        blocked=c.patch(BASE+'/business/members/'+employee_user['id'],headers=manager,json={'monthly_limit_cents':1})
        assert blocked.status_code==200,blocked.text
        quote=c.post(BASE+'/business/rides/estimate',headers=employee,json=RIDE)
        assert quote.status_code==200,quote.text
        assert quote.json()['bookable_remaining_cents']==1
        assert quote.json()['eligible'] is False
        blocked_booking=c.post(BASE+'/business/rides',headers=employee,json=RIDE)
        assert blocked_booking.status_code==409,blocked_booking.text
        assert c.get(BASE+'/business/rides',headers=employee).json()['items']==[]

        own=c.post(BASE+'/business/rides',headers=manager,json=RIDE)
        assert own.status_code==201,own.text
        own_id=own.json()['id']
        assert c.get(BASE+'/business/rides/'+own_id,headers=employee).status_code==404
        assert c.get(BASE+'/business/rides/by-ride/'+own.json()['ride_id'],headers=employee).status_code==404
        assert c.post(BASE+'/business/rides/'+own_id+'/cancel',headers=employee,json={}).status_code==404
        assert c.get(BASE+'/business/rides',headers=employee).json()['items']==[]
        assert c.get(BASE+'/business/rides',headers=manager).json()['items'][0]['id']==own_id
        assert c.get(BASE+'/business/admin/organizations',headers=manager).status_code==403

        assert c.post(BASE+'/business/rides/'+own_id+'/cancel',headers=manager,json={}).status_code==200
        second=c.post(BASE+'/business/rides',headers=manager,json=RIDE)
        assert second.status_code==201,second.text
        first_page=c.get(BASE+'/business/rides?limit=1',headers=manager).json()
        assert len(first_page['items'])==1 and first_page['next_before_id']
        next_page=c.get(BASE+'/business/rides',headers=manager,params={'limit':1,'before_id':first_page['next_before_id']}).json()
        assert next_page['items'][0]['id']!=first_page['items'][0]['id']
        assert next_page['next_before_id'] is None

def test_business_admin_provision_and_cross_org_isolation(tmp_path):
    with TestClient(create_app(str(tmp_path/'orgs.db'),demo=True)) as c:
        admin,_=auth(c,'admin@example.test')
        manager,_=auth(c,'business@example.test')
        employee,_=auth(c,'employee@example.test')
        org=c.post(BASE+'/business/admin/organizations',headers=admin,
                   json={'name':'Other Company','monthly_budget_cents':50000})
        assert org.status_code==201,org.text
        org_id=org.json()['id']
        password='DistinctTestPass123!'
        payload={'name':'New Manager','email':'manager-two@example.test','password':password,
                 'role':'manager','monthly_limit_cents':30000}
        created=c.post(BASE+'/business/admin/organizations/'+org_id+'/provision',headers=admin,json=payload)
        assert created.status_code==201,created.text
        assert 'password' not in created.json() and 'password_hash' not in created.json()
        other,other_user=auth(c,payload['email'],password)
        assert c.get(BASE+'/business/organization',headers=other).json()['organization']['id']==org_id
        assert c.get(BASE+'/business/organization',headers=manager).json()['organization']['id']!=org_id
        # Scoped manager cannot access another org or create a manager.
        assert c.post(BASE+'/business/rides',headers=manager,
                      json={**RIDE,'member_user_id':other_user['id']}).status_code==404
        denied=c.post(BASE+'/business/members/provision',headers=manager,
                      json={'name':'Illicit','email':'illicit@example.test','password':password,'role':'manager'})
        assert denied.status_code==403,denied.text
        assert c.post(BASE+'/business/members/provision',headers=employee,
                      json={'name':'No','email':'no@example.test','password':password,'role':'member'}).status_code==403
        child=c.post(BASE+'/business/members/provision',headers=other,
                      json={'name':'Employee Two','email':'employee-two@example.test','password':password,
                            'role':'member','monthly_limit_cents':10000})
        assert child.status_code==201,child.text
        assert child.json()['organization_id']==org_id
        new_member,_=auth(c,'employee-two@example.test',password)
        assert c.get(BASE+'/business/organization',headers=new_member).json()['is_manager'] is False
        assert all(m['organization_id']==org_id for m in c.get(BASE+'/business/members',headers=other).json())
        assert c.patch(BASE+'/business/members/'+child.json()['user_id'],headers=manager,
                       json={'monthly_limit_cents':1}).status_code==404
        # Unauthenticated public registration may not create internal roles.
        response=c.post(BASE+'/auth/register',json={'name':'No','email':'publicbiz@example.test',
                        'password':password,'role':'business_member'})
        assert response.status_code in (400,403,422)


def test_org_aggregate_cap_and_cancel_release(tmp_path):
    with TestClient(create_app(str(tmp_path/'aggregate.db'),demo=True)) as c:
        manager,manager_user=auth(c,'business@example.test')
        employee,employee_user=auth(c,'employee@example.test')
        admin,_=auth(c,'admin@example.test')
        overview=c.get(BASE+'/business/organization',headers=manager).json()
        org_id=overview['organization']['id']
        quote=c.post(BASE+'/business/rides/estimate',headers=employee,json=RIDE).json()
        fare=quote['fare_cents']
        assert c.patch(BASE+'/business/admin/organizations/'+org_id,headers=admin,
                       json={'monthly_budget_cents':fare}).status_code==200
        first=c.post(BASE+'/business/rides',headers=employee,json=RIDE)
        assert first.status_code==201,first.text
        second=c.post(BASE+'/business/rides',headers=manager,json=RIDE)
        assert second.status_code==409,second.text
        assert c.get(BASE+'/business/spend',headers=manager).json()['organization_remaining_cents']==0
        assert c.post(BASE+'/business/rides/'+first.json()['id']+'/cancel',headers=manager,json={}).status_code==200
        successful=c.post(BASE+'/business/rides',headers=manager,json=RIDE)
        assert successful.status_code==201,successful.text
        # Business members cannot bypass the organization ledger with a normal consumer booking.
        assert c.post(BASE+'/rides',headers=employee,json=RIDE).status_code in (400,403,409)
