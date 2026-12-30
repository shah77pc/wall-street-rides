"""Optional authoritative pickup/drop-off service coverage policy.

The client may display this policy, but the server validates estimates and ride
creation. Unset configuration is disabled and preserves default local behavior.
"""
from __future__ import annotations

import json
import math
import os
from pathlib import Path

def _number(v,lo,hi):
    if isinstance(v,bool) or not isinstance(v,(int,float)) or not math.isfinite(v) or not lo<=v<=hi:
        raise ValueError("Invalid service-zone coordinate or radius")
    return float(v)

def _point(obj):
    if not isinstance(obj,dict) or "latitude" not in obj or "longitude" not in obj:
        raise ValueError("Service-zone point must have latitude and longitude")
    return {"latitude":_number(obj["latitude"],-90,90),"longitude":_number(obj["longitude"],-180,180)}

def _distance_m(p,lat,lng):
    a=math.radians(p["latitude"]); b=math.radians(lat)
    dp=b-a; dl=math.radians(lng-p["longitude"])
    v=math.sin(dp/2)**2+math.cos(a)*math.cos(b)*math.sin(dl/2)**2
    return 6371008.8*2*math.asin(math.sqrt(max(0,min(1,v))))

def _polygon_contains(vertices,lat,lng):
    inside=False
    for i,v in enumerate(vertices):
        w=vertices[(i+1)%len(vertices)]
        x1,y1=v["longitude"],v["latitude"];x2,y2=w["longitude"],w["latitude"]
        cross=(lng-x1)*(y2-y1)-(lat-y1)*(x2-x1)
        if abs(cross)<=1e-9 and min(x1,x2)-1e-9<=lng<=max(x1,x2)+1e-9 and min(y1,y2)-1e-9<=lat<=max(y1,y2)+1e-9:
            return True
        if (y1>lat)!=(y2>lat):
            intersect=x1+(lat-y1)*(x2-x1)/(y2-y1)
            if lng<intersect: inside=not inside
    return inside

class ServiceZones:
    def __init__(self,policy=None):
        policy={"enabled":False,"areas":[]} if policy is None else policy
        if not isinstance(policy,dict) or not isinstance(policy.get("enabled"),bool) or not isinstance(policy.get("areas"),list):
            raise ValueError("Service zones need enabled (boolean) and areas (array)")
        if len(policy["areas"])>200: raise ValueError("Too many service zones")
        areas=[]; seen=set()
        for area in policy["areas"]:
            if not isinstance(area,dict): raise ValueError("Invalid service zone")
            ident=area.get("id");name=area.get("name");kind=area.get("type")
            if not isinstance(ident,str) or not 1<=len(ident.strip())<=120 or ident in seen or not isinstance(name,str) or not 1<=len(name.strip())<=200:
                raise ValueError("Each service zone needs a unique ID and name")
            seen.add(ident)
            d={"id":ident,"name":name,"type":kind}
            if kind=="circle":
                d["center"]=_point(area.get("center"))
                d["radiusMeters"]=_number(area.get("radiusMeters"),1,20_000_000)
            elif kind=="polygon":
                verts=area.get("vertices")
                if not isinstance(verts,list) or not 3<=len(verts)<=256:
                    raise ValueError("Service zone polygons require 3–256 vertices")
                points=[_point(v) for v in verts]
                longitudes=[p["longitude"] for p in points]
                if max(longitudes)-min(longitudes)>180:
                    raise ValueError("Service-zone polygons crossing the antimeridian are not supported")
                signed_area=sum(p["longitude"]*points[(i+1)%len(points)]["latitude"]-points[(i+1)%len(points)]["longitude"]*p["latitude"] for i,p in enumerate(points))
                if abs(signed_area)<1e-12:
                    raise ValueError("Service-zone polygon has no area")
                d["vertices"]=points
            else: raise ValueError("Unknown service-zone type")
            areas.append(d)
        self.policy={"enabled":policy["enabled"],"areas":areas}
    @property
    def enabled(self): return self.policy["enabled"]
    @classmethod
    def from_env(cls):
        raw=os.environ.get("RIDE_SERVICE_ZONES_JSON")
        file=os.environ.get("RIDE_SERVICE_ZONES_FILE")
        if raw and file: raise ValueError("Specify either service-zone JSON or file, not both")
        try:
            if file:
                with Path(file).open("r",encoding="utf-8-sig") as source:
                    raw=source.read(1_000_001)
            if raw is None: return cls()
            if len(raw)>1_000_000: raise ValueError("Service-zone configuration is too large")
            return cls(json.loads(raw))
        except (OSError,json.JSONDecodeError):
            raise ValueError("Service-zone configuration is invalid or unreadable") from None
    def contains(self,lat,lng):
        if not self.enabled:return True
        for area in self.policy["areas"]:
            if area["type"]=="circle":
                if _distance_m(area["center"],lat,lng)<=area["radiusMeters"]+1e-6:return True
            elif _polygon_contains(area["vertices"],lat,lng):return True
        return False

