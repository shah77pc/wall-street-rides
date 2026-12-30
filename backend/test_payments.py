"""Payment service invariants; run: python -m unittest test_payments -v."""
import sqlite3
from contextlib import closing
import tempfile
import unittest
from pathlib import Path

from payments import PaymentError, PaymentService


class PaymentsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.db = str(Path(self.tmp.name) / "test.sqlite")
        with closing(sqlite3.connect(self.db)) as c, c:
            c.execute("CREATE TABLE rides(id TEXT PRIMARY KEY,rider_id TEXT,driver_id TEXT,fare_cents INTEGER,currency TEXT,status TEXT)")
            c.execute("INSERT INTO rides VALUES('ride-a','rider-a','driver-a',1250,'USD','requested')")
            c.execute("INSERT INTO rides VALUES('ride-b','rider-b','driver-b',3700,'USD','completed')")
        self.service = PaymentService(self.db)

    def tearDown(self):
        self.tmp.cleanup()

    def complete(self, ride):
        with closing(sqlite3.connect(self.db)) as c, c:
            c.execute("UPDATE rides SET status='completed' WHERE id=?", (ride,))

    def test_idempotent_authorize_and_capture(self):
        first = self.service.create_intent("ride-a", 1250, "USD", "same")
        again = self.service.create_intent("ride-a", 1250, "USD", "same")
        self.assertEqual(first, again)
        self.assertEqual(first["status"], "authorized")
        self.assertEqual(first["provider"], "test")
        self.assertEqual(first["id"], self.service.create_intent("ride-a",1250,"USD","new")["id"])
        with self.assertRaises(PaymentError):
            self.service.create_intent("ride-b",3700,"USD","same")
        with self.assertRaises(PaymentError):
            self.service.capture(first["id"],"capture")
        self.complete("ride-a")
        captured = self.service.capture(first["id"],"capture")
        self.assertEqual(captured["status"],"captured")
        self.assertEqual(captured,self.service.capture(first["id"],"capture"))
        self.assertEqual(captured,self.service.capture(first["id"],"new-capture"))
        self.assertEqual(self.service.receipt(first["id"])["net_cents"],1250)

    def test_refunds_idempotent_and_total_bounded(self):
        a=self.service.create_intent("ride-b",3700,"USD","authorize")
        self.service.capture(a["id"],"capture")
        r=self.service.refund(a["id"],1000,"refund-1")
        self.assertEqual(r,self.service.refund(a["id"],1000,"refund-1"))
        self.assertEqual(r["intent"]["status"],"partially_refunded")
        with self.assertRaises(PaymentError):
            self.service.refund(a["id"],500,"refund-1")
        with self.assertRaises(PaymentError):
            self.service.refund(a["id"],2701,"refund-over")
        r2=self.service.refund(a["id"],None,"refund-all")
        self.assertEqual(r2["intent"]["status"],"refunded")
        self.assertEqual(self.service.receipt(a["id"])["net_cents"],0)
        self.assertEqual(len(self.service.list_refunds(a["id"])),2)
        with self.assertRaises(PaymentError):
            self.service.refund(a["id"],1,"refund-again")

    def test_scope_and_authoritative_fare(self):
        with self.assertRaises(PaymentError):
            self.service.create_intent("ride-a",1,"USD","underpay")
        with self.assertRaises(PaymentError):
            self.service.create_intent("ride-a",1250,"EUR","currency")
        a=self.service.create_intent("ride-a",1250,"USD","a")
        b=self.service.create_intent("ride-b",3700,"USD","b")
        self.assertEqual([a["id"]],[p["id"] for p in self.service.list_intents("rider-a")])
        self.assertEqual([b["id"]],[p["id"] for p in self.service.list_intents("rider-b")])
        self.assertEqual(2,len(self.service.list_intents()))
        with self.assertRaises(PaymentError):
            self.service.receipt(a["id"])

    def test_concurrent_refund_replay_and_limit(self):
        from concurrent.futures import ThreadPoolExecutor
        intent=self.service.create_intent("ride-b",3700,"USD","concurrent-auth")
        self.service.capture(intent["id"],"concurrent-capture")
        # Repeated network requests with a single idempotency key perform one refund.
        with ThreadPoolExecutor(max_workers=4) as pool:
            results=list(pool.map(lambda _: self.service.refund(intent["id"],1000,"same-refund"),range(4)))
        self.assertTrue(all(r==results[0] for r in results))
        self.assertEqual(1000,self.service.get_intent(intent["id"])["refunded_cents"])
        # Concurrent different requests cannot both consume a balance that fits only one.
        def refund_one(key):
            try:
                return self.service.refund(intent["id"],2000,key)["intent"]["refunded_cents"]
            except PaymentError as exc:
                return exc.status_code
        with ThreadPoolExecutor(max_workers=2) as pool:
            race=list(pool.map(refund_one,["race-1","race-2"]))
        self.assertEqual(sorted(race),[422,3000])
        self.assertEqual(3000,self.service.get_intent(intent["id"])["refunded_cents"])


    def test_reconciliation_per_currency_and_exceptions(self):
        self.complete("ride-a")
        report=self.service.reconciliation()
        self.assertEqual(report["discrepancy_count"],2)
        self.assertFalse(report["settled"])
        self.assertEqual(report["currencies"][0]["missing_capture_cents"],4950)
        intent=self.service.create_intent("ride-a",1250,"USD","recon-1")
        self.service.capture(intent["id"],"recon-cap")
        self.service.refund(intent["id"],100,"recon-refund")
        report=self.service.reconciliation()
        total=report["currencies"][0]
        self.assertEqual(total["completed_fare_cents"],4950)
        self.assertEqual(total["captured_cents"],1250)
        self.assertEqual(total["net_captured_cents"],1150)
        self.assertEqual(total["missing_capture_cents"],3700)
        self.assertEqual(report["discrepancies"][0]["ride_id"],"ride-b")
        with closing(sqlite3.connect(self.db)) as c,c:
            c.execute("UPDATE payment_intents SET refunded_cents=0 WHERE id=?",(intent["id"],))
        report=self.service.reconciliation()
        self.assertEqual(report["discrepancies"][0]["code"],"refund_mismatch")


    def test_business_billing_is_not_consumer_capture(self):
        self.complete("ride-a")
        with closing(sqlite3.connect(self.db)) as db,db:
            db.execute("CREATE TABLE business_trip_billings(ride_id TEXT UNIQUE,fare_cents INTEGER,currency TEXT)")
            db.execute("INSERT INTO business_trip_billings VALUES('ride-a',1250,'USD')")
        with self.assertRaises(PaymentError):
            self.service.create_intent("ride-a",1250,"USD","business")
        report=self.service.reconciliation()
        total=report["currencies"][0]
        self.assertEqual(total["business_billed_count"],1)
        self.assertEqual(total["business_billed_cents"],1250)
        self.assertEqual(total["missing_capture_cents"],3700)
        self.assertEqual(report["discrepancy_count"],1)
        # A legacy consumer authorization must not be captured after business billing links it.
        b=self.service.create_intent("ride-b",3700,"USD","legacy")
        with closing(sqlite3.connect(self.db)) as db,db:
            db.execute("INSERT INTO business_trip_billings VALUES('ride-b',3700,'USD')")
        with self.assertRaises(PaymentError):
            self.service.capture(b["id"],"duplicate")
        report=self.service.reconciliation()
        self.assertEqual(report["currencies"][0]["missing_capture_cents"],0)
        self.assertEqual(report["currencies"][0]["business_billed_cents"],4950)
        self.assertEqual(report["discrepancies"][0]["code"],"business_consumer_intent")


    def test_cancelled_ride_and_persistence(self):
        with closing(sqlite3.connect(self.db)) as c, c:
            c.execute("UPDATE rides SET status='cancelled' WHERE id='ride-a'")
        with self.assertRaises(PaymentError):
            self.service.create_intent("ride-a",1250,"USD","cancel")
        a=self.service.create_intent("ride-b",3700,"USD","b")
        service2=PaymentService(self.db)
        self.assertEqual(service2.get_intent(a["id"]),a)


if __name__=="__main__":
    unittest.main()
