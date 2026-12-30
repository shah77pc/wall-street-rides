"""SQLite persistence and password primitives for the local RidePlatform service."""
from __future__ import annotations

import contextlib
import hashlib
import hmac
import os
import secrets
import sqlite3
import uuid
from datetime import datetime, timezone
from pathlib import Path

SCHEMA = """
CREATE TABLE IF NOT EXISTS users (
 id TEXT PRIMARY KEY, name TEXT NOT NULL, email TEXT NOT NULL COLLATE NOCASE UNIQUE,
 phone TEXT, role TEXT NOT NULL CHECK(role IN ('rider','driver','admin','fleet_owner','dispatcher','support_agent','financial_operator','courier','merchant','business_manager','business_member')),
 password_hash TEXT NOT NULL, approved INTEGER NOT NULL DEFAULT 0 CHECK(approved IN (0,1)),
 created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS sessions (
 token_hash TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 expires_at INTEGER NOT NULL, created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS sessions_user_idx ON sessions(user_id);
CREATE TABLE IF NOT EXISTS login_failures (
 key TEXT PRIMARY KEY, failures INTEGER NOT NULL, window_start INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS fleets (
 id TEXT PRIMARY KEY, name TEXT NOT NULL, owner_name TEXT, contact_email TEXT,
 owner_id TEXT REFERENCES users(id), status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','suspended')),
 created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS fleet_owner_idx ON fleets(owner_id);
CREATE TABLE IF NOT EXISTS drivers (
 user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
 online INTEGER NOT NULL DEFAULT 0 CHECK(online IN (0,1)), lat REAL, lng REAL,
 location_at TEXT, fleet_id TEXT REFERENCES fleets(id),
 consent_fleet_id TEXT REFERENCES fleets(id)
);
CREATE TABLE IF NOT EXISTS vehicles (
 id TEXT PRIMARY KEY, fleet_id TEXT NOT NULL REFERENCES fleets(id),
 make TEXT NOT NULL, model TEXT NOT NULL, year INTEGER NOT NULL,
 plate TEXT NOT NULL COLLATE NOCASE UNIQUE,
 color TEXT,
 vehicle_type TEXT NOT NULL CHECK(vehicle_type IN ('standard','xl','premium')),
 capacity INTEGER NOT NULL CHECK(capacity BETWEEN 1 AND 12),
 status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','maintenance','inactive')),
 driver_id TEXT UNIQUE REFERENCES drivers(user_id), created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS vehicle_fleet_idx ON vehicles(fleet_id);
CREATE TABLE IF NOT EXISTS rides (
 id TEXT PRIMARY KEY, rider_id TEXT NOT NULL REFERENCES users(id),
 driver_id TEXT REFERENCES drivers(user_id), fleet_id TEXT REFERENCES fleets(id),
 vehicle_id TEXT REFERENCES vehicles(id),
 status TEXT NOT NULL CHECK(status IN ('requested','accepted','arrived','in_progress','completed','cancelled')),
 pickup_address TEXT NOT NULL, pickup_lat REAL NOT NULL, pickup_lng REAL NOT NULL,
 dropoff_address TEXT NOT NULL, dropoff_lat REAL NOT NULL, dropoff_lng REAL NOT NULL,
 vehicle_type TEXT NOT NULL CHECK(vehicle_type IN ('standard','xl','premium')),
 distance_km REAL NOT NULL, duration_min INTEGER NOT NULL, fare_cents INTEGER NOT NULL CHECK(fare_cents>=0),
 currency TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
 accepted_at TEXT, arrived_at TEXT, started_at TEXT, completed_at TEXT,
 cancel_reason TEXT, cancelled_by TEXT REFERENCES users(id)
);
CREATE INDEX IF NOT EXISTS rides_rider_idx ON rides(rider_id,created_at);
CREATE INDEX IF NOT EXISTS rides_driver_idx ON rides(driver_id,created_at);
CREATE INDEX IF NOT EXISTS rides_fleet_idx ON rides(fleet_id,created_at);
CREATE INDEX IF NOT EXISTS rides_requests_idx ON rides(status,vehicle_type,created_at);
CREATE UNIQUE INDEX IF NOT EXISTS rides_one_active_rider ON rides(rider_id)
 WHERE status IN ('requested','accepted','arrived','in_progress');
CREATE UNIQUE INDEX IF NOT EXISTS rides_one_active_driver ON rides(driver_id)
 WHERE driver_id IS NOT NULL AND status IN ('accepted','arrived','in_progress');
CREATE TABLE IF NOT EXISTS ride_declines (
 ride_id TEXT NOT NULL REFERENCES rides(id) ON DELETE CASCADE,
 driver_id TEXT NOT NULL REFERENCES drivers(user_id) ON DELETE CASCADE,
 created_at TEXT NOT NULL,
 PRIMARY KEY(ride_id,driver_id)
);
CREATE INDEX IF NOT EXISTS ride_declines_driver_idx ON ride_declines(driver_id,ride_id);
CREATE TABLE IF NOT EXISTS ride_events (
 id TEXT PRIMARY KEY, ride_id TEXT NOT NULL REFERENCES rides(id),
 actor_id TEXT NOT NULL REFERENCES users(id), status TEXT NOT NULL, created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS events_ride_idx ON ride_events(ride_id,created_at);
CREATE TABLE IF NOT EXISTS ride_messages (
 id TEXT PRIMARY KEY, ride_id TEXT NOT NULL REFERENCES rides(id),
 sender_id TEXT NOT NULL REFERENCES users(id), text TEXT NOT NULL, created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS messages_ride_idx ON ride_messages(ride_id,created_at);
CREATE TABLE IF NOT EXISTS ratings (
 id TEXT PRIMARY KEY, ride_id TEXT NOT NULL REFERENCES rides(id),
 user_id TEXT NOT NULL REFERENCES users(id), target_id TEXT NOT NULL REFERENCES users(id),
 stars INTEGER NOT NULL CHECK(stars BETWEEN 1 AND 5), comment TEXT, created_at TEXT NOT NULL,
 UNIQUE(ride_id,user_id)
);
CREATE TABLE IF NOT EXISTS places (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id),
 label TEXT NOT NULL, address TEXT NOT NULL, lat REAL NOT NULL, lng REAL NOT NULL,
 created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS support (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id),
 ride_id TEXT REFERENCES rides(id), subject TEXT NOT NULL, message TEXT NOT NULL,
 category TEXT NOT NULL CHECK(category IN ('general','safety','payment','trip')),
 status TEXT NOT NULL DEFAULT 'open' CHECK(status IN ('open','resolved')),
 response TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS support_user_idx ON support(user_id,created_at);
CREATE TABLE IF NOT EXISTS notifications (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 type TEXT NOT NULL, title TEXT NOT NULL, message TEXT NOT NULL,
 ride_id TEXT REFERENCES rides(id), support_id TEXT REFERENCES support(id),
 created_at TEXT NOT NULL, read_at TEXT, event_key TEXT NOT NULL,
 UNIQUE(user_id,event_key)
);
CREATE INDEX IF NOT EXISTS notifications_user_order_idx ON notifications(user_id,created_at DESC,id DESC);
CREATE INDEX IF NOT EXISTS notifications_unread_idx ON notifications(user_id,created_at DESC) WHERE read_at IS NULL;
"""

def now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")

def uid() -> str:
    return str(uuid.uuid4())

def hash_password(password: str) -> str:
    salt = secrets.token_hex(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode(), bytes.fromhex(salt), 600_000).hex()
    return f"pbkdf2_sha256$600000${salt}${digest}"

def verify_password(password: str, stored: str) -> bool:
    try:
        algorithm, iterations, salt, digest = stored.split("$")
        if algorithm != "pbkdf2_sha256" or int(iterations) < 100_000:
            return False
        candidate = hashlib.pbkdf2_hmac("sha256", password.encode(), bytes.fromhex(salt), int(iterations)).hex()
        return hmac.compare_digest(candidate, digest)
    except (ValueError, TypeError):
        return False

def token_digest(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()

class Store:
    def __init__(self, path: str | Path):
        self.path = Path(path).resolve()
        self.path.parent.mkdir(parents=True, exist_ok=True)
        with self.connect() as conn:
            conn.execute("PRAGMA journal_mode = WAL")
            conn.executescript(SCHEMA)
        self._upgrade_user_roles()
        # Additive local migration for existing project databases. Lock during
        # introspection/ALTER to avoid concurrent local initialization races.
        with self.connect(write=True) as conn:
            if "color" not in {r["name"] for r in conn.execute("PRAGMA table_info(vehicles)")}:
                conn.execute("ALTER TABLE vehicles ADD COLUMN color TEXT")

    def _upgrade_user_roles(self):
        """Transactional local migration from the original users-role CHECK.

        Rebuild only this table while FK checks are temporarily disabled on
        this dedicated connection; all dependent rows survive. Validate FKs
        before commit. Never use this ad hoc migration pattern on scaled DBs.
        """
        required=("dispatcher","support_agent","financial_operator","courier","merchant","business_manager","business_member")
        with self.connect() as conn:
            sql=conn.execute("SELECT sql FROM sqlite_master WHERE type='table' AND name='users'").fetchone()["sql"]
            if all(f"'{role}'" in sql for role in required): return
            conn.execute("PRAGMA foreign_keys=OFF")
            conn.execute("BEGIN IMMEDIATE")
            try:
                sql=conn.execute("SELECT sql FROM sqlite_master WHERE type='table' AND name='users'").fetchone()["sql"]
                if not all(f"'{role}'" in sql for role in required):
                    conn.execute("""CREATE TABLE users_phase3_new (
                        id TEXT PRIMARY KEY, name TEXT NOT NULL, email TEXT NOT NULL COLLATE NOCASE UNIQUE,
                        phone TEXT, role TEXT NOT NULL CHECK(role IN ('rider','driver','admin','fleet_owner','dispatcher','support_agent','financial_operator','courier','merchant','business_manager','business_member')),
                        password_hash TEXT NOT NULL, approved INTEGER NOT NULL DEFAULT 0 CHECK(approved IN (0,1)),
                        created_at TEXT NOT NULL
                    )""")
                    conn.execute("INSERT INTO users_phase3_new(id,name,email,phone,role,password_hash,approved,created_at) SELECT id,name,email,phone,role,password_hash,approved,created_at FROM users")
                    conn.execute("DROP TABLE users")
                    conn.execute("ALTER TABLE users_phase3_new RENAME TO users")
                    if conn.execute("PRAGMA foreign_key_check").fetchone() is not None:
                        raise RuntimeError("User-role migration would violate a foreign-key constraint")
                conn.commit()
            except BaseException:
                if conn.in_transaction: conn.rollback()
                raise
            finally:
                conn.execute("PRAGMA foreign_keys=ON")
    @contextlib.contextmanager
    def connect(self, *, write: bool = False):
        conn = sqlite3.connect(str(self.path), timeout=15, isolation_level=None)
        conn.row_factory = sqlite3.Row
        try:
            conn.execute("PRAGMA foreign_keys = ON")
            conn.execute("PRAGMA busy_timeout = 15000")
            if write:
                conn.execute("BEGIN IMMEDIATE")
            yield conn
            if write:
                conn.commit()
        except BaseException:
            if conn.in_transaction:
                conn.rollback()
            raise
        finally:
            conn.close()

    def seed_demo(self):
        # Demo seed is deliberately opt-in, idempotent, and never mutates real users.
        password = os.environ.get("RIDE_DEMO_PASSWORD", "")
        if len(password) < 12:
            raise RuntimeError("Set RIDE_DEMO_PASSWORD to a private local demo password of at least 12 characters before enabling demo mode")
        password_hash = hash_password(password)
        with self.connect(write=True) as conn:
            ids = {}
            for role, label, email in (
                ("rider", "Demo Rider", "rider@example.test"),
                ("driver", "Demo Driver", "driver@example.test"),
                ("admin", "Demo Admin", "admin@example.test"),
                ("fleet_owner", "Demo Fleet Owner", "fleet@example.test"),
                ("dispatcher", "Demo Dispatcher", "dispatcher@example.test"),
                ("support_agent", "Demo Support Agent", "support@example.test"),
                ("financial_operator", "Demo Financial Operator", "finance@example.test"),
                ("courier", "Demo Courier", "courier@example.test"),
                ("merchant", "Demo Merchant", "merchant@example.test"),
                ("business_manager", "Demo Business Manager", "business@example.test"),
                ("business_member", "Demo Business Member", "employee@example.test"),
            ):
                found = conn.execute("SELECT id,role FROM users WHERE email=?", (email,)).fetchone()
                if found:
                    if found["role"] != role:
                        raise RuntimeError("Demo seed conflicts with an existing account")
                    ids[role] = found["id"]
                else:
                    ids[role] = uid()
                    conn.execute("INSERT INTO users(id,name,email,role,password_hash,approved,created_at) VALUES(?,?,?,?,?,1,?)",
                        (ids[role], label, email, role, password_hash, now()))
            found = conn.execute("SELECT id FROM fleets WHERE owner_id=? AND name='Demo Fleet'", (ids["fleet_owner"],)).fetchone()
            fleet = found["id"] if found else uid()
            if not found:
                conn.execute("INSERT INTO fleets(id,name,owner_name,contact_email,owner_id,created_at) VALUES(?,?,?,?,?,?)",
                    (fleet, "Demo Fleet", "Demo Fleet Owner", "fleet@example.test", ids["fleet_owner"], now()))
            conn.execute("INSERT OR IGNORE INTO drivers(user_id,fleet_id) VALUES(?,?)", (ids["driver"],fleet))
            conn.execute("INSERT OR IGNORE INTO vehicles(id,fleet_id,make,model,year,plate,color,vehicle_type,capacity,driver_id,created_at) VALUES(?,?,?,?,?,?,?,?,?,?,?)",
                (uid(), fleet, "Toyota", "Prius", 2023, "DEMO001", "Silver", "standard", 4, ids["driver"], now()))





