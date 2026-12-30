"""Optional server-side road routing.

No provider is configured by default. Operators may select an authorized OSRM
endpoint or Mapbox Directions v5 with a public-token env var; the provider receives
precise trip coordinates only when explicitly configured. The module never logs
request URLs or token values.
"""
from __future__ import annotations

import json
import math
import urllib.error
import urllib.parse
import urllib.request

class RoutingUnavailable(RuntimeError):
    pass

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,*args,**kwargs):
        return None

class RoutingService:
    def __init__(self,base_url: str | None,mapbox_public_token:str|None=None):
        self.base_url=base_url.strip().rstrip("/") if base_url else None
        self._mapbox_token=mapbox_public_token.strip() if mapbox_public_token else None
        if self.base_url and self._mapbox_token:
            raise ValueError("Configure either OSRM or Mapbox, not both")
        if self._mapbox_token:
            if not self._mapbox_token.startswith("pk.") or not 5<=len(self._mapbox_token)<=1024:
                raise ValueError("RIDE_MAPBOX_PUBLIC_TOKEN must be a public token; secret credentials are not accepted")
        if self.base_url:
            parsed=urllib.parse.urlsplit(self.base_url)
            if not parsed.hostname or parsed.username or parsed.password or parsed.query or parsed.fragment:
                raise ValueError("RIDE_ROUTING_URL must be an explicit provider URL without embedded credentials/query")
            if parsed.scheme!="https" and not (parsed.scheme=="http" and parsed.hostname in ("localhost","127.0.0.1","::1")):
                raise ValueError("Routing URL requires HTTPS outside loopback")
        self.opener=urllib.request.build_opener(NoRedirect())
    @property
    def provider(self):
        return "mapbox" if self._mapbox_token else "osrm" if self.base_url else "none"
    @property
    def configured(self):
        return self.provider!="none"
    def route(self,pickup_lat:float,pickup_lng:float,dropoff_lat:float,dropoff_lng:float)->tuple[float,int]|None:
        if not self.configured: return None
        coords=f"{pickup_lng:.6f},{pickup_lat:.6f};{dropoff_lng:.6f},{dropoff_lat:.6f}"
        params={"overview":"false","steps":"false","alternatives":"false"}
        if self.provider=="mapbox":
            path=f"https://api.mapbox.com/directions/v5/mapbox/driving/{coords}"
            params["access_token"]=self._mapbox_token
        else:
            path=f"{self.base_url}/route/v1/driving/{coords}"
        url=f"{path}?{urllib.parse.urlencode(params)}"
        try:
            request=urllib.request.Request(url,headers={"Accept":"application/json","User-Agent":"RidePlatform-Local/1.0"})
            with self.opener.open(request,timeout=5) as resp:
                raw=resp.read(1_000_001)
                if len(raw)>1_000_000: raise RoutingUnavailable("Routing response too large")
                data=json.loads(raw)
            if data.get("code")!="Ok" or not data.get("routes"): raise RoutingUnavailable("No route available")
            result=data["routes"][0]
            km=float(result["distance"])/1000
            seconds=float(result["duration"])
            if not math.isfinite(km) or not math.isfinite(seconds) or not 0<=km<=1000 or not 0<=seconds<=172800:
                raise RoutingUnavailable("Invalid route metrics")
            return round(max(.1,km),2),max(1,math.ceil(seconds/60))
        except (urllib.error.URLError,ValueError,KeyError,TypeError,AttributeError,IndexError,TimeoutError):
            # Suppress provider exception chaining because HTTP/URL errors can
            # contain the full request URL, including its query credentials.
            raise RoutingUnavailable("Configured routing provider unavailable") from None

