"""Test opt-in routing without contacting an external service."""
import io
import json
import pytest

from routing import RoutingService, RoutingUnavailable

class FakeOpener:
    def __init__(self,data): self.data=data; self.url=None
    def open(self,request,timeout):
        self.url=request.full_url
        assert timeout==5
        return io.BytesIO(json.dumps(self.data).encode())

def test_offline_default_and_valid_route():
    assert RoutingService(None).route(32,-117,33,-116) is None
    service=RoutingService("http://127.0.0.1:5000")
    fake=FakeOpener({"code":"Ok","routes":[{"distance":5230,"duration":610}]})
    service.opener=fake
    assert service.route(32,-117,33,-116)==(5.23,11)
    assert "/route/v1/driving/-117.000000,32.000000;-116.000000,33.000000?" in fake.url

def test_invalid_provider_and_response():
    with pytest.raises(ValueError): RoutingService("http://example.test")
    with pytest.raises(ValueError): RoutingService("https://user:pass@example.test")
    service=RoutingService("https://routing.example.test")
    service.opener=FakeOpener({"code":"NoRoute","routes":[]})
    with pytest.raises(RoutingUnavailable): service.route(32,-117,33,-116)



def test_mapbox_public_token_request_and_redacted_failure():
    import urllib.error
    service=RoutingService(None,"pk.mock-public")
    fake=FakeOpener({"code":"Ok","routes":[{"distance":4300,"duration":645}]})
    service.opener=fake
    assert service.provider=="mapbox"
    assert service.route(32,-117,33,-116)==(4.3,11)
    assert fake.url.startswith("https://api.mapbox.com/directions/v5/mapbox/driving/")
    assert "access_token=pk.mock-public" in fake.url
    class FailOpener:
        def open(self,request,timeout):
            raise urllib.error.URLError("private error " + request.full_url)
    service.opener=FailOpener()
    with pytest.raises(RoutingUnavailable) as err: service.route(32,-117,33,-116)
    assert "pk.mock-public" not in str(err.value) and err.value.__suppress_context__
    with pytest.raises(ValueError) as err: RoutingService(None,"sk.mock-secret")
    assert "sk.mock-secret" not in str(err.value)
    with pytest.raises(ValueError): RoutingService("http://127.0.0.1:5000","pk.mock-public")

def test_mapbox_server_authoritative_fare(tmp_path,monkeypatch):
    from main import create_app,DEFAULT_PRICING
    from fastapi.testclient import TestClient
    from test_core import P,REQUEST,login,post
    monkeypatch.delenv("RIDE_ROUTING_URL",raising=False)
    monkeypatch.setenv("RIDE_MAPBOX_PUBLIC_TOKEN","pk.mock-public")
    fake=FakeOpener({"code":"Ok","routes":[{"distance":12000,"duration":1200}]})
    monkeypatch.setattr("urllib.request.build_opener",lambda *args:fake)
    app=create_app(tmp_path/"mapbox.db",demo=True)
    with TestClient(app) as c:
        rider,_=login(c,"rider@example.test")
        quote=post(c,"/rides/estimate",rider,REQUEST)
        assert quote["distance_km"]==12 and quote["duration_min"]==20
        assert quote["route_source"]=="road_provider" and quote["routing_provider"]=="mapbox"
        expected=DEFAULT_PRICING["base_cents"]+12*DEFAULT_PRICING["per_km_cents"]+20*DEFAULT_PRICING["per_min_cents"]
        assert quote["fare_cents"]==expected
        ride=post(c,"/rides",rider,REQUEST,201)
        assert ride["distance_km"]==12 and ride["fare_cents"]==expected
        assert c.get("/health").json()["routing_provider"]=="mapbox"
        fake.data={"code":"NoRoute","routes":[]}
        failed=c.post(P+"/rides/estimate",headers=rider,json=REQUEST)
        assert failed.status_code==503 and "pk.mock-public" not in failed.text

