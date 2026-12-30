"""Payment API end-to-end test against an isolated SQLite database."""
from fastapi.testclient import TestClient
from main import create_app

P="/api/v1"
PASSWORD="DemoPass123!"
TRIP={"pickup":{"address":"Downtown","lat":32.7157,"lng":-117.1611},
      "dropoff":{"address":"Balboa Park","lat":32.7341,"lng":-117.1447},
      "vehicle_type":"standard"}

def login(c,email):
    r=c.post(P+"/auth/login",json={"email":email,"password":PASSWORD})
    assert r.status_code==200,r.text
    return {"Authorization":"Bearer "+r.json()["access_token"]}

def request(c,method,path,h=None,data=None,key=None,expected=200):
    headers=dict(h or {})
    if key: headers["Idempotency-Key"]=key
    r=c.request(method,P+path,headers=headers,json=data)
    assert r.status_code==expected,(method,path,r.status_code,r.text)
    return r.json()

def test_payment_api_full_trip(tmp_path):
    app=create_app(tmp_path/"payment-http.db",demo=True)
    with TestClient(app) as c:
        rider=login(c,"rider@example.test")
        driver=login(c,"driver@example.test")
        admin=login(c,"admin@example.test")
        other_resp=c.post(P+"/auth/register",json={"email":"other-pay@example.test","name":"Other","password":PASSWORD,"role":"rider"})
        assert other_resp.status_code==201,other_resp.text
        other={"Authorization":"Bearer "+other_resp.json()["access_token"]}
        ride=request(c,"POST","/rides",rider,TRIP,expected=201)
        ride_id=ride["id"]
        request(c,"POST","/payments/intents",rider,{"ride_id":ride_id},expected=422)
        request(c,"POST","/payments/intents",other,{"ride_id":ride_id},key="unauthorized",expected=404)
        p=request(c,"POST","/payments/intents",rider,{"ride_id":ride_id},key="create",expected=201)
        assert p["amount_cents"]==ride["fare_cents"] and p["provider"]=="test"
        assert request(c,"POST","/payments/intents",rider,{"ride_id":ride_id},key="create",expected=201)==p
        pid=p["id"]
        request(c,"POST",f"/payments/intents/{pid}/capture",rider,key="capture",expected=409)
        request(c,"GET",f"/payments/intents/{pid}",other,expected=404)
        request(c,"POST","/driver/availability",driver,{"online":True})
        request(c,"POST","/driver/location",driver,{"lat":32.7157,"lng":-117.1611})
        for step in ["accept","arrive","start","complete"]:
            request(c,"POST",f"/rides/{ride_id}/{step}",driver)
        captured=request(c,"POST",f"/payments/intents/{pid}/capture",rider,key="capture")
        assert captured["status"]=="captured"
        request(c,"POST",f"/payments/intents/{pid}/refund",rider,{"amount_cents":100},key="forbidden",expected=403)
        receipt=request(c,"GET",f"/payments/intents/{pid}/receipt",rider)
        assert receipt["is_test"] and receipt["net_cents"]==p["amount_cents"]
        refunded=request(c,"POST",f"/payments/intents/{pid}/refund",admin,{"amount_cents":100},key="refund")
        assert refunded["intent"]["refunded_cents"]==100
        assert request(c,"POST",f"/payments/intents/{pid}/refund",admin,{"amount_cents":100},key="refund")==refunded
        assert request(c,"GET",f"/payments/intents/{pid}/receipt",rider)["net_cents"]==p["amount_cents"]-100
        assert len(request(c,"GET","/payments/intents",admin))==1
        assert request(c,"GET","/payments/intents",other)==[]
        request(c,"GET","/payments/reconciliation",rider,expected=403)
        reconciled=request(c,"GET","/payments/reconciliation",admin)
        assert reconciled["currencies"][0]["net_captured_cents"]==p["amount_cents"]-100
        assert reconciled["discrepancy_count"]==0
