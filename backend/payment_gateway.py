"""Contracts for a separately implemented, reviewed production payment gateway.

This module contains no network client, merchant credentials, card-data collection,
live provider implementation, or webhook HTTP route. Runtime PaymentService remains
test-only. The signed-event verifier is for the local simulator protocol only.
"""
from __future__ import annotations

from dataclasses import dataclass
from enum import StrEnum
from typing import Mapping, Protocol
from datetime import datetime, timezone
from contextlib import closing
import hashlib
import hmac
import json
import sqlite3
import time

class GatewayEnvironment(StrEnum):
    SANDBOX = "sandbox"
    LIVE = "live"

class GatewayOperation(StrEnum):
    AUTHORIZE = "authorize"
    CAPTURE = "capture"
    VOID = "void"
    REFUND = "refund"

@dataclass(frozen=True)
class GatewayRequest:
    """Amounts in minor units; payment_method_ref is an opaque provider token."""
    operation: GatewayOperation
    internal_intent_id: str
    amount_cents: int
    currency: str
    idempotency_key: str
    payment_method_ref: str | None = None
    provider_reference: str | None = None

@dataclass(frozen=True)
class GatewayResult:
    provider_reference: str
    status: str
    amount_cents: int
    currency: str
    requires_customer_action: bool = False
    # This is an opaque reference to a provider-hosted authorization flow.
    next_action_ref: str | None = None

@dataclass(frozen=True)
class VerifiedGatewayEvent:
    provider: str
    event_id: str
    event_type: str
    provider_reference: str
    created_at: str
    payload_sha256: str
    environment: GatewayEnvironment

@dataclass(frozen=True)
class SettlementEntry:
    """Provider reporting record, not a bank transfer instruction."""
    provider_reference: str
    settlement_reference: str
    amount_cents: int
    fee_cents: int
    currency: str
    status: str
    settled_at: str | None

class ProductionGatewayAdapter(Protocol):
    """Provider-specific adapter. Implement against current vendor documentation.

    Credentials come from a secure external secret store. Never log tokens,
    payment details, webhook secrets, or full webhook payloads. Adapter MUST
    send stable idempotency keys and never retry an uncertain operation without
    provider-side reconciliation.
    """
    provider_name: str
    environment: GatewayEnvironment
    def execute(self, request: GatewayRequest) -> GatewayResult: ...
    def retrieve(self, provider_reference: str) -> GatewayResult: ...
    def verify_webhook(self, raw_body: bytes, headers: Mapping[str,str]) -> VerifiedGatewayEvent: ...
    def list_settlements(self, since: str, cursor: str | None = None) -> tuple[list[SettlementEntry], str | None]: ...

class WebhookVerificationError(ValueError):
    pass

class SignedSimulatorEventVerifier:
    """Strict local-only HMAC envelope, NOT a production provider signature spec.

    Signature is HMAC-SHA256(secret, ASCII timestamp + b"." + raw request bytes).
    The caller must obtain the raw body before JSON parsing. Real adapters must
    implement their provider's documented signature algorithm instead.
    """
    def __init__(self, secret: bytes, max_age_seconds: int = 300):
        if len(secret) < 32:
            raise ValueError("Simulator signing secret must be at least 32 bytes.")
        if not 1 <= max_age_seconds <= 3600:
            raise ValueError("Simulator event time window must be between 1 and 3600 seconds.")
        self._secret = secret
        self.max_age_seconds = max_age_seconds

    def verify(self, raw_body: bytes, headers: Mapping[str,str], now: int | None = None) -> VerifiedGatewayEvent:
        lowered = {str(k).lower():str(v) for k,v in headers.items()}
        timestamp = lowered.get("x-test-timestamp","")
        signature = lowered.get("x-test-signature","")
        if len(raw_body) > 65_536 or not 1 <= len(timestamp) <= 12 or not timestamp.isascii() or not timestamp.isdigit():
            raise WebhookVerificationError("Invalid simulator event envelope.")
        current = int(time.time()) if now is None else now
        if abs(current - int(timestamp)) > self.max_age_seconds:
            raise WebhookVerificationError("Simulator event timestamp is outside the allowed window.")
        expected = hmac.new(self._secret,timestamp.encode("ascii")+b"."+raw_body,hashlib.sha256).hexdigest()
        if not hmac.compare_digest(expected,signature):
            raise WebhookVerificationError("Simulator event signature is invalid.")
        try:
            data=json.loads(raw_body)
            if not isinstance(data,dict):
                raise TypeError()
            event_id,event_type,ref=(data[k] for k in ("id","type","provider_reference"))
            if any(not isinstance(v,str) or not 1<=len(v)<=160 for v in (event_id,event_type,ref)):
                raise ValueError()
            if event_type not in {"authorization.created","payment.captured","payment.voided","refund.created","payment.failed"}:
                raise ValueError()
            if data.get("environment")!="sandbox":
                raise ValueError()
        except (ValueError,TypeError,KeyError) as exc:
            raise WebhookVerificationError("Invalid simulator event content.") from exc
        return VerifiedGatewayEvent("test",event_id,event_type,ref,
            datetime.fromtimestamp(int(timestamp),timezone.utc).isoformat(),
            hashlib.sha256(raw_body).hexdigest(),GatewayEnvironment.SANDBOX)

class VerifiedEventJournal:
    """Persist a deduplication receipt, not a full provider webhook payload.

    A matching verified re-delivery returns False. An event ID reused with a
    different signed body is rejected. This local journal does not mutate the
    payment ledger or claim that any webhook endpoint is enabled.
    """
    def __init__(self, db_path: str):
        self.db_path = str(db_path)
        with closing(sqlite3.connect(self.db_path)) as db, db:
            db.execute("""CREATE TABLE IF NOT EXISTS verified_gateway_events(
                provider TEXT NOT NULL, event_id TEXT NOT NULL, environment TEXT NOT NULL,
                event_type TEXT NOT NULL, provider_reference TEXT NOT NULL,
                created_at TEXT NOT NULL, payload_sha256 TEXT NOT NULL,
                PRIMARY KEY(provider,event_id,environment))""")

    def record_verified(self, event: VerifiedGatewayEvent) -> bool:
        if event.provider!="test" or event.environment!=GatewayEnvironment.SANDBOX:
            raise RuntimeError("Only signed local simulator events are accepted by this journal.")
        with closing(sqlite3.connect(self.db_path,timeout=30)) as db, db:
            db.execute("BEGIN IMMEDIATE")
            old=db.execute("SELECT payload_sha256 FROM verified_gateway_events WHERE provider=? AND event_id=? AND environment=?",
                (event.provider,event.event_id,event.environment.value)).fetchone()
            if old:
                if not hmac.compare_digest(old[0],event.payload_sha256):
                    raise WebhookVerificationError("Event ID conflicts with a previously verified event.")
                return False
            db.execute("INSERT INTO verified_gateway_events VALUES(?,?,?,?,?,?,?)",
                (event.provider,event.event_id,event.environment.value,event.event_type,event.provider_reference,event.created_at,event.payload_sha256))
            return True
