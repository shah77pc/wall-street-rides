from dataclasses import replace
import hashlib
import hmac
import json
import pytest
from payment_gateway import (GatewayEnvironment,SignedSimulatorEventVerifier,
    VerifiedEventJournal,WebhookVerificationError)
from payments import PaymentService

SECRET=b"local-simulator-test-secret-32-bytes!"
NOW=1780000000

def signed(body,timestamp=NOW):
    return {"X-Test-Timestamp":str(timestamp),"X-Test-Signature":hmac.new(SECRET,
        str(timestamp).encode()+b"."+body,hashlib.sha256).hexdigest()}

def test_verified_event_journal(tmp_path):
    body=json.dumps({"id":"local-event-1","type":"payment.captured",
        "provider_reference":"test-reference","environment":"sandbox"}).encode()
    verifier=SignedSimulatorEventVerifier(SECRET)
    event=verifier.verify(body,signed(body),NOW)
    assert event.environment==GatewayEnvironment.SANDBOX
    journal=VerifiedEventJournal(tmp_path/"journal.db")
    assert journal.record_verified(event) is True
    assert journal.record_verified(event) is False
    with pytest.raises(WebhookVerificationError):
        verifier.verify(body+b" ",signed(body),NOW)
    with pytest.raises(WebhookVerificationError):
        verifier.verify(body,signed(body,NOW-301),NOW)
    conflicting=body.replace(b"payment.captured",b"payment.voided")
    with pytest.raises(WebhookVerificationError):
        journal.record_verified(verifier.verify(conflicting,signed(conflicting),NOW))
    with pytest.raises(RuntimeError):
        journal.record_verified(replace(event,environment=GatewayEnvironment.LIVE))

def test_live_provider_blocked(tmp_path):
    class LiveProvider:
        name="external"
    with pytest.raises(RuntimeError):
        PaymentService(tmp_path/"no-live.db",provider=LiveProvider())
