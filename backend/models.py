"""Validated API request models."""
from __future__ import annotations

import re
from typing import Annotated, Literal
from pydantic import BaseModel, ConfigDict, Field, StringConstraints, field_validator

Name = Annotated[str, Field(min_length=1, max_length=120)]
Address = Annotated[str, Field(min_length=1, max_length=500)]
Email = Annotated[str, Field(min_length=3, max_length=254)]
Phone = Annotated[str, Field(max_length=32)]
Password = Annotated[str, StringConstraints(strip_whitespace=False,min_length=8,max_length=128)]
Id = Annotated[str, Field(min_length=1, max_length=64)]
Lat = Annotated[float, Field(ge=-90, le=90, allow_inf_nan=False)]
Lng = Annotated[float, Field(ge=-180, le=180, allow_inf_nan=False)]
VehicleType = Literal["standard", "xl", "premium"]
FleetStatus = Literal["active", "suspended"]
VehicleStatus = Literal["active", "maintenance", "inactive"]
Category = Literal["general", "safety", "payment", "trip"]
Text = Annotated[str, Field(min_length=1, max_length=3000)]

class Input(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

class Login(Input):
    email: Email
    password: Annotated[str, StringConstraints(strip_whitespace=False,min_length=1,max_length=128)]

    @field_validator("email")
    @classmethod
    def valid_email(cls, value: str) -> str:
        if not re.fullmatch(r"[^\s@]+@[^\s@]+\.[^\s@]+", value):
            raise ValueError("Invalid email")
        return value.lower()

class Register(Login):
    name: Name
    password: Password
    role: Literal["rider", "driver", "fleet_owner", "courier", "merchant"] = "rider"
    phone: Phone | None = None

class ProfilePatch(Input):
    name: Name | None = None
    phone: Phone | None = None

class PasswordChange(Input):
    current_password: Annotated[str, StringConstraints(strip_whitespace=False,min_length=1,max_length=128)]
    new_password: Password

class Position(Input):
    lat: Lat
    lng: Lng

class Location(Position):
    address: Address

class RideRequest(Input):
    pickup: Location
    dropoff: Location
    vehicle_type: VehicleType = "standard"

class Cancel(Input):
    reason: Annotated[str, Field(max_length=500)] | None = None

class Rating(Input):
    stars: Annotated[int, Field(ge=1, le=5)]
    comment: Annotated[str, Field(max_length=1000)] | None = None

class Online(Input):
    online: bool

class Approval(Input):
    approved: bool

class Message(Input):
    text: Annotated[str, Field(min_length=1, max_length=1000)]

class Place(Location):
    label: Name

class Ticket(Input):
    subject: Name
    message: Text
    ride_id: Id | None = None
    category: Category = "general"

class TicketUpdate(Input):
    status: Literal["open","resolved"]
    response: Annotated[str, Field(max_length=3000)] | None = None

class Safety(Input):
    message: Text
    lat: Lat | None = None
    lng: Lng | None = None

class FleetCreate(Input):
    name: Name
    owner_name: Name | None = None
    contact_email: Email | None = None
    owner_id: Id | None = None
    status: FleetStatus = "active"

class FleetPatch(Input):
    name: Name | None = None
    owner_name: Name | None = None
    contact_email: Email | None = None
    owner_id: Id | None = None
    status: FleetStatus | None = None

class VehicleCreate(Input):
    fleet_id: Id
    make: Name
    model: Name
    year: Annotated[int, Field(ge=1990,le=2100)]
    plate: Annotated[str, Field(min_length=1,max_length=24)]
    color: Name | None = None
    vehicle_type: VehicleType = "standard"
    capacity: Annotated[int, Field(ge=1,le=12)] = 4
    status: VehicleStatus = "active"

class VehiclePatch(Input):
    fleet_id: Id | None = None
    make: Name | None = None
    model: Name | None = None
    year: Annotated[int, Field(ge=1990,le=2100)] | None = None
    plate: Annotated[str, Field(min_length=1,max_length=24)] | None = None
    color: Name | None = None
    vehicle_type: VehicleType | None = None
    capacity: Annotated[int, Field(ge=1,le=12)] | None = None
    status: VehicleStatus | None = None

class Assignment(Input):
    driver_id: Id | None = None

class Enrollment(Input):
    fleet_id: Id

class PricingPatch(Input):
    base_cents: Annotated[int, Field(ge=0,le=10000)] | None = None
    per_km_cents: Annotated[int, Field(ge=0,le=10000)] | None = None
    per_min_cents: Annotated[int, Field(ge=0,le=10000)] | None = None
    minimum_cents: Annotated[int, Field(ge=100,le=100000)] | None = None
    xl_multiplier: Annotated[float, Field(ge=1,le=5,allow_inf_nan=False)] | None = None
    premium_multiplier: Annotated[float, Field(ge=1,le=5,allow_inf_nan=False)] | None = None





