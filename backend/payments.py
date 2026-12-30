"""Local, auditable ride payments.

The demo provider never accesses a payment network, handles card data, or moves money.
A production provider requires a separately reviewed, token-based implementation.
All monetary values are integer minor units.
"""
from __future__ import annotations

import hashlib
import json
import sqlite3
import uuid
from contextlib import contextmanager
from datetime import datetime, timezone
from typing import Protocol

class PaymentError(Exception):
    def __init__(self, message: str, status_code: int = 409):
        super().__init__(message)
        self.status_code = status_code


class PaymentProvider(Protocol):
    """Implement idempotently; provider keys remain stable across a retry."""
    name: str
    def authorize(self, intent_id: str, amount_cents: int, currency: str, key: str) -> str: ...
    def capture(self, reference: str, amount_cents: int, currency: str, key: str) -> str: ...
    def refund(self, reference: str, amount_cents: int, currency: str, key: str) -> str: ...


class DemoPaymentProvider:
    name = "test"
    @staticmethod
    def _reference(kind: str, key: str) -> str:
        return "test_" + kind + "_" + hashlib.sha256(key.encode()).hexdigest()[:24]
    def authorize(self, intent_id: str, amount_cents: int, currency: str, key: str) -> str:
        return self._reference("auth", key)
    def capture(self, reference: str, amount_cents: int, currency: str, key: str) -> str:
        return self._reference("capture", key)
    def refund(self, reference: str, amount_cents: int, currency: str, key: str) -> str:
        return self._reference("refund", key)


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _new_id() -> str:
    return str(uuid.uuid4())


def _key(key: str) -> str:
    if not isinstance(key, str) or not 1 <= len(key.strip()) <= 250:
        raise PaymentError("A unique Idempotency-Key is required.", 400)
    return key.strip()


def _money(cents: int) -> int:
    if isinstance(cents, bool) or not isinstance(cents, int) or not 1 <= cents <= 100_000_000:
        raise PaymentError("Amount must be a positive integer in minor currency units.", 422)
    return cents


class PaymentService:
    def __init__(self, db_path: str, provider: PaymentProvider | None = None):
        self.db_path = str(db_path)
        self.provider = provider or DemoPaymentProvider()
        if self.provider.name != "test":
            raise RuntimeError("Production gateway adapters are not enabled in this local ledger.")
        with self._transaction() as db:
            db.executescript("""
                CREATE TABLE IF NOT EXISTS payment_intents (
                  id TEXT PRIMARY KEY, ride_id TEXT NOT NULL UNIQUE,
                  amount_cents INTEGER NOT NULL CHECK(amount_cents > 0),
                  currency TEXT NOT NULL, status TEXT NOT NULL,
                  refunded_cents INTEGER NOT NULL DEFAULT 0 CHECK(refunded_cents >= 0),
                  provider TEXT NOT NULL, provider_reference TEXT NOT NULL,
                  capture_reference TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS payment_refunds (
                  id TEXT PRIMARY KEY, intent_id TEXT NOT NULL REFERENCES payment_intents(id),
                  amount_cents INTEGER NOT NULL CHECK(amount_cents > 0),
                  provider_reference TEXT NOT NULL, created_at TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS payment_idempotency (
                  operation TEXT NOT NULL, idempotency_key TEXT NOT NULL,
                  fingerprint TEXT NOT NULL, result TEXT NOT NULL,
                  PRIMARY KEY(operation, idempotency_key)
                );
            """)

    @contextmanager
    def _transaction(self):
        db = sqlite3.connect(self.db_path, timeout=30)
        db.row_factory = sqlite3.Row
        db.execute("PRAGMA foreign_keys = ON")
        db.execute("BEGIN IMMEDIATE")
        try:
            yield db
            db.commit()
        except Exception:
            db.rollback()
            raise
        finally:
            db.close()

    @staticmethod
    def _fingerprint(value: dict) -> str:
        return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":")).encode()).hexdigest()

    def _previous(self, db, operation: str, key: str, value: dict):
        row = db.execute("SELECT fingerprint,result FROM payment_idempotency WHERE operation=? AND idempotency_key=?", (operation, key)).fetchone()
        if row is None:
            return None
        if row["fingerprint"] != self._fingerprint(value):
            raise PaymentError("Idempotency-Key was used with a different request.")
        return json.loads(row["result"])

    def _save(self, db, operation: str, key: str, value: dict, result: dict):
        db.execute("INSERT INTO payment_idempotency VALUES (?,?,?,?)", (operation, key, self._fingerprint(value), json.dumps(result)))
        return result

    @staticmethod
    def _get(db, intent_id: str) -> dict:
        row = db.execute("SELECT * FROM payment_intents WHERE id=?", (intent_id,)).fetchone()
        if row is None:
            raise PaymentError("Payment intent not found.", 404)
        return dict(row)

    @staticmethod
    def _get_ride(db, ride_id: str) -> dict:
        row = db.execute("SELECT id,rider_id,driver_id,fare_cents,currency,status FROM rides WHERE id=?", (ride_id,)).fetchone()
        if row is None:
            raise PaymentError("Ride not found.", 404)
        return dict(row)

    @staticmethod
    def _business_billing(db, ride_id: str):
        exists=db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='business_trip_billings'").fetchone()
        if not exists:
            return None
        return db.execute("SELECT ride_id,fare_cents,currency FROM business_trip_billings WHERE ride_id=?",(ride_id,)).fetchone()


    def get_ride(self, ride_id: str) -> dict:
        with self._transaction() as db:
            return self._get_ride(db, ride_id)

    def create_intent(self, ride_id: str, amount_cents: int, currency: str, idempotency_key: str) -> dict:
        amount_cents = _money(amount_cents)
        if not isinstance(currency, str) or len(currency) != 3 or not currency.isascii() or not currency.isalpha():
            raise PaymentError("Currency must be a three-letter code.", 422)
        currency = currency.upper()
        key = _key(idempotency_key)
        args = {"ride_id": ride_id, "amount_cents": amount_cents, "currency": currency}
        with self._transaction() as db:
            previous = self._previous(db, "create", key, args)
            if previous is not None:
                return previous
            ride = self._get_ride(db, ride_id)
            if self._business_billing(db, ride_id):
                raise PaymentError("Business rides use the organization internal ledger, not a consumer payment intent.")
            if ride["status"] == "cancelled":
                raise PaymentError("Cannot authorize a cancelled ride.")
            if ride["fare_cents"] != amount_cents or ride["currency"].upper() != currency:
                raise PaymentError("Ride fare or currency changed; use the authoritative fare.")
            existing = db.execute("SELECT * FROM payment_intents WHERE ride_id=?", (ride_id,)).fetchone()
            if existing is not None:
                if existing["amount_cents"] != amount_cents or existing["currency"] != currency:
                    raise PaymentError("A payment already exists for this ride with a different fare.")
                return self._save(db, "create", key, args, dict(existing))
            intent_id = _new_id()
            reference = self.provider.authorize(intent_id, amount_cents, currency, "authorize:" + key)
            now = _now()
            db.execute("""INSERT INTO payment_intents
              (id,ride_id,amount_cents,currency,status,provider,provider_reference,created_at,updated_at)
              VALUES (?,?,?,?,?,?,?,?,?)""",
              (intent_id, ride_id, amount_cents, currency, "authorized", self.provider.name, reference, now, now))
            return self._save(db, "create", key, args, self._get(db, intent_id))

    def capture(self, intent_id: str, idempotency_key: str) -> dict:
        key = _key(idempotency_key)
        args = {"intent_id": intent_id}
        with self._transaction() as db:
            previous = self._previous(db, "capture", key, args)
            if previous is not None:
                return previous
            intent = self._get(db, intent_id)
            if intent["status"] in ("captured", "partially_refunded", "refunded"):
                return self._save(db, "capture", key, args, intent)
            ride = self._get_ride(db, intent["ride_id"])
            if self._business_billing(db, intent["ride_id"]):
                raise PaymentError("Business rides use the organization internal ledger, not consumer capture.")
            if ride["status"] != "completed":
                raise PaymentError("Payment can only be captured for a completed ride.")
            if ride["fare_cents"] != intent["amount_cents"] or ride["currency"].upper() != intent["currency"]:
                raise PaymentError("Final ride fare differs from the authorized fare.")
            if intent["status"] != "authorized" or intent["provider"] != self.provider.name:
                raise PaymentError("Payment is not authorized with the configured provider.")
            reference = self.provider.capture(intent["provider_reference"], intent["amount_cents"], intent["currency"], "capture:" + key)
            db.execute("UPDATE payment_intents SET status='captured',capture_reference=?,updated_at=? WHERE id=?", (reference, _now(), intent_id))
            return self._save(db, "capture", key, args, self._get(db, intent_id))

    def refund(self, intent_id: str, amount_cents: int | None, idempotency_key: str) -> dict:
        key = _key(idempotency_key)
        if amount_cents is not None:
            _money(amount_cents)
        args = {"intent_id": intent_id, "amount_cents": amount_cents}
        with self._transaction() as db:
            previous = self._previous(db, "refund", key, args)
            if previous is not None:
                return previous
            intent = self._get(db, intent_id)
            if intent["status"] not in ("captured", "partially_refunded") or intent["provider"] != self.provider.name:
                raise PaymentError("Only a captured payment may be refunded.")
            remaining = intent["amount_cents"] - intent["refunded_cents"]
            amount = _money(remaining if amount_cents is None else amount_cents)
            if amount > remaining:
                raise PaymentError("Refund exceeds the remaining captured amount.", 422)
            reference = self.provider.refund(intent["capture_reference"], amount, intent["currency"], "refund:" + key)
            refund_id = _new_id()
            now = _now()
            total = intent["refunded_cents"] + amount
            status = "refunded" if total == intent["amount_cents"] else "partially_refunded"
            db.execute("INSERT INTO payment_refunds VALUES(?,?,?,?,?)", (refund_id,intent_id,amount,reference,now))
            db.execute("UPDATE payment_intents SET status=?,refunded_cents=?,updated_at=? WHERE id=?", (status,total,now,intent_id))
            row = db.execute("SELECT * FROM payment_refunds WHERE id=?", (refund_id,)).fetchone()
            return self._save(db, "refund", key, args, {"refund":dict(row),"intent":self._get(db,intent_id)})

    def get_intent(self, intent_id: str) -> dict:
        with self._transaction() as db:
            return self._get(db, intent_id)

    def list_intents(self, rider_id: str | None = None) -> list[dict]:
        with self._transaction() as db:
            if rider_id is None:
                rows = db.execute("SELECT * FROM payment_intents ORDER BY created_at DESC")
            else:
                rows = db.execute("SELECT p.* FROM payment_intents p JOIN rides r ON r.id=p.ride_id WHERE r.rider_id=? ORDER BY p.created_at DESC", (rider_id,))
            return [dict(row) for row in rows]

    def list_refunds(self, intent_id: str) -> list[dict]:
        with self._transaction() as db:
            self._get(db, intent_id)
            return [dict(row) for row in db.execute("SELECT * FROM payment_refunds WHERE intent_id=? ORDER BY created_at", (intent_id,))]

    def reconciliation(self) -> dict:
        """Read a consistent snapshot of SQLite ride and simulated payment accounting.

        No external gateway, bank or settlement data is consulted. Exceptions flag
        differences for an administrator to review, without auto-correcting anything.
        """
        with self._transaction() as db:
            rides = [dict(row) for row in db.execute("SELECT id,fare_cents,currency,status FROM rides")]
            intents = [dict(row) for row in db.execute("SELECT * FROM payment_intents")]
            refund_totals = {row["intent_id"]: row["amount"] for row in db.execute(
                "SELECT intent_id,COALESCE(SUM(amount_cents),0) AS amount FROM payment_refunds GROUP BY intent_id")}
            business_exists=db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='business_trip_billings'").fetchone()
            business_billings={row["ride_id"]:dict(row) for row in db.execute(
                "SELECT ride_id,fare_cents,currency FROM business_trip_billings")} if business_exists else {}

            ride_by_id = {row["id"]: row for row in rides}
            intent_by_ride = {row["ride_id"]: row for row in intents}
            totals = {}
            issues = []
            captured_states = {"captured", "partially_refunded", "refunded"}

            def bucket(currency):
                return totals.setdefault(currency, {"currency":currency,"completed_ride_count":0,
                    "completed_fare_cents":0,"authorized_cents":0,"captured_cents":0,
                    "refunded_cents":0,"net_captured_cents":0,"missing_capture_cents":0,"business_billed_cents":0,"business_billed_count":0})

            def issue(code, severity, ride, intent, explanation):
                issues.append({"code":code,"severity":severity,"ride_id":ride["id"] if ride else intent["ride_id"],
                    "intent_id":intent["id"] if intent else None,
                    "ride_status":ride["status"] if ride else "missing",
                    "payment_status":intent["status"] if intent else "missing",
                    "fare_cents":ride["fare_cents"] if ride else None,
                    "payment_cents":intent["amount_cents"] if intent else None,
                    "currency":ride["currency"] if ride else intent["currency"],
                    "explanation":explanation})

            for ride in rides:
                total = bucket(ride["currency"])
                intent = intent_by_ride.get(ride["id"])
                if ride["status"] == "completed":
                    total["completed_ride_count"] += 1
                    total["completed_fare_cents"] += ride["fare_cents"]
                    business=business_billings.get(ride["id"])
                    if business:
                        bucket(business["currency"])["business_billed_count"] += 1
                        bucket(business["currency"])["business_billed_cents"] += business["fare_cents"]
                        if business["fare_cents"] != ride["fare_cents"] or business["currency"] != ride["currency"]:
                            issue("business_fare_mismatch","critical",ride,intent,
                                  "Business internal billing differs from the completed ride fare/currency.")
                    elif intent is None or intent["status"] not in captured_states:
                        total["missing_capture_cents"] += ride["fare_cents"]
                        issue("completed_without_capture","warning",ride,intent,
                              "Completed consumer ride has no captured payment. Review payment status.")

                if ride["status"] == "cancelled" and intent and intent["status"] == "authorized":
                    issue("cancelled_with_authorization","info",ride,intent,
                          "Cancelled ride retains a test authorization; no funds moved.")

            for intent in intents:
                total = bucket(intent["currency"])
                ride = ride_by_id.get(intent["ride_id"])
                status = intent["status"]
                refunded = refund_totals.get(intent["id"],0)
                total["refunded_cents"] += refunded
                if status == "authorized":
                    total["authorized_cents"] += intent["amount_cents"]
                if status in captured_states:
                    total["captured_cents"] += intent["amount_cents"]
                    if not intent["capture_reference"]:
                        issue("missing_capture_reference","critical",ride,intent,"Captured intent lacks a reference.")
                    if ride and ride["status"] != "completed":
                        issue("capture_before_completion","critical",ride,intent,"Captured payment belongs to an incomplete ride.")
                if intent["ride_id"] in business_billings:
                    issue("business_consumer_intent","critical",ride,intent,"Business ride has a consumer payment intent; review for duplicate accounting.")
                if ride is None:
                    issue("orphan_intent","critical",ride,intent,"Payment intent has no matching ride record.")
                elif intent["amount_cents"] != ride["fare_cents"] or intent["currency"] != ride["currency"]:
                    issue("fare_mismatch","critical",ride,intent,"Ride fare/currency differs from authorization.")
                if refunded != intent["refunded_cents"] or refunded > intent["amount_cents"]:
                    issue("refund_mismatch","critical",ride,intent,"Refund ledger total does not match payment intent accounting.")
                if status not in captured_states and refunded:
                    issue("refund_without_capture","critical",ride,intent,"Refund exists for an uncaptured intent.")
                if status == "refunded" and refunded != intent["amount_cents"]:
                    issue("incomplete_full_refund","critical",ride,intent,"Full refund status has an inconsistent balance.")
                if status == "partially_refunded" and not 0 < refunded < intent["amount_cents"]:
                    issue("invalid_partial_refund","critical",ride,intent,"Partial refund status has an inconsistent balance.")

            for total in totals.values():
                total["net_captured_cents"] = total["captured_cents"] - total["refunded_cents"]
            order = {"critical":0,"warning":1,"info":2}
            issues.sort(key=lambda r: (order[r["severity"]], r["ride_id"], r["code"]))
            return {"generated_at":_now(),"provider_mode":"test",
                    "settled":False,"ride_count":len(rides),"intent_count":len(intents),
                    "currencies":[totals[key] for key in sorted(totals)],
                    "discrepancy_count":len(issues),"discrepancies":issues[:1000],
                    "truncated":len(issues)>1000}


    def receipt(self, intent_id: str) -> dict:
        with self._transaction() as db:
            intent = self._get(db, intent_id)
            if intent["status"] == "authorized":
                raise PaymentError("A receipt is available after capture.")
            rows = db.execute("SELECT * FROM payment_refunds WHERE intent_id=? ORDER BY created_at", (intent_id,))
            return {"receipt_id": "receipt-" + intent_id, "intent_id": intent_id,
                    "ride_id": intent["ride_id"], "currency": intent["currency"],
                    "charged_cents": intent["amount_cents"], "refunded_cents":intent["refunded_cents"],
                    "net_cents": intent["amount_cents"]-intent["refunded_cents"],
                    "status":intent["status"], "provider":intent["provider"],
                    "is_test": intent["provider"] == "test",
                    "created_at":intent["created_at"], "updated_at":intent["updated_at"],
                    "refunds":[dict(row) for row in rows]}


def register_routes(app, service: PaymentService, current_user, require_admin):
    """Register authenticated routes on a FastAPI application."""
    from fastapi import Depends, Header, HTTPException
    from pydantic import BaseModel, StrictInt

    # Resolve Pydantic/FastAPI annotations from local model classes explicitly.
    class IntentBody(BaseModel):
        ride_id: str

    class RefundBody(BaseModel):
        amount_cents: StrictInt | None = None

    def convert(exc: PaymentError):
        return HTTPException(status_code=exc.status_code, detail=str(exc))

    def check_account(user):
        if user["role"] not in ("admin", "rider") or not user.get("approved", False):
            raise HTTPException(status_code=403, detail="Approved rider or administrator required.")

    def can_access(ride: dict, user) -> None:
        check_account(user)
        if user["role"] != "admin" and user["id"] != ride["rider_id"]:
            raise HTTPException(status_code=404, detail="Payment not found.")

    def permit(intent_id: str, user):
        intent = service.get_intent(intent_id)
        can_access(service.get_ride(intent["ride_id"]), user)
        return intent

    def scoped_key(user, key):
        return user["id"] + ":" + _key(key)

    prefix = "/api/v1/payments"

    # Assign annotations explicitly because these classes are local to the registration function.
    def create(data, user=Depends(current_user), idempotency_key=Header(..., alias="Idempotency-Key")):
        try:
            ride = service.get_ride(data.ride_id)
            can_access(ride, user)
            return service.create_intent(ride["id"],ride["fare_cents"],ride["currency"],scoped_key(user,idempotency_key))
        except PaymentError as exc:
            raise convert(exc) from exc
    create.__annotations__["data"] = IntentBody
    app.post(prefix + "/intents", status_code=201)(create)

    @app.get(prefix + "/intents")
    def list_payments(user=Depends(current_user)):
        check_account(user)
        return service.list_intents(None if user["role"]=="admin" else user["id"])

    @app.get(prefix + "/reconciliation")
    def reconciliation(user=Depends(require_admin)):
        return service.reconciliation()


    @app.get(prefix + "/intents/{intent_id}")
    def get_payment(intent_id: str, user=Depends(current_user)):
        try:
            return permit(intent_id,user)
        except PaymentError as exc:
            raise convert(exc) from exc

    @app.post(prefix + "/intents/{intent_id}/capture")
    def capture_payment(intent_id: str, user=Depends(current_user), idempotency_key=Header(...,alias="Idempotency-Key")):
        try:
            permit(intent_id,user)
            return service.capture(intent_id,scoped_key(user,idempotency_key))
        except PaymentError as exc:
            raise convert(exc) from exc

    def refund_payment(intent_id: str, data, user=Depends(require_admin), idempotency_key=Header(...,alias="Idempotency-Key")):
        try:
            return service.refund(intent_id,data.amount_cents,scoped_key(user,idempotency_key))
        except PaymentError as exc:
            raise convert(exc) from exc
    refund_payment.__annotations__["data"] = RefundBody
    app.post(prefix + "/intents/{intent_id}/refund")(refund_payment)

    @app.get(prefix + "/intents/{intent_id}/receipt")
    def get_receipt(intent_id: str,user=Depends(current_user)):
        try:
            permit(intent_id,user)
            return service.receipt(intent_id)
        except PaymentError as exc:
            raise convert(exc) from exc
