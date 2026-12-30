"""Local operator commands (no browser, no secret arguments, no hardcoded admin credentials)."""
from __future__ import annotations
import argparse
import getpass
import os
import re
import sqlite3
from pathlib import Path
from storage import Store, hash_password, uid, now

def main():
    parser=argparse.ArgumentParser(description="RidePlatform database administration")
    parser.add_argument("command",choices=["create-admin","backup"])
    parser.add_argument("--db",default=os.environ.get("RIDE_DB") or Path(__file__).parent/"data"/"ride.db")
    parser.add_argument("--email",help="Admin email (not a secret)")
    parser.add_argument("--name",help="Display name")
    parser.add_argument("--output",help="New SQLite backup file, must not already exist")
    args=parser.parse_args()
    store=Store(args.db)
    if args.command=="backup":
        if not args.output: parser.error("--output required for backup")
        out=Path(args.output).resolve()
        if out.exists(): parser.error("Backup target already exists")
        out.parent.mkdir(parents=True,exist_ok=True)
        with store.connect() as source:
            destination=sqlite3.connect(out)
            try: source.backup(destination)
            finally: destination.close()
        print(f"Backup written: {out}")
        return
    email=(args.email or input("Admin email: ")).strip().lower()
    name=(args.name or input("Admin name: ")).strip()
    if not re.fullmatch(r"[^\s@]+@[^\s@]+\.[^\s@]+",email) or len(email)>254 or not name or len(name)>120:
        parser.error("Valid admin email and name are required")
    if email.endswith("@example.test"): parser.error("Do not use demo addresses for real admin users")
    password=getpass.getpass("New admin password (at least 14 characters): ")
    if len(password)<14 or len(password)>128: parser.error("Password length must be 14–128 characters")
    if password!=getpass.getpass("Repeat password: "): parser.error("Passwords did not match")
    hashed=hash_password(password)
    with store.connect(write=True) as conn:
        if conn.execute("SELECT id FROM users WHERE email=?",(email,)).fetchone():
            parser.error("Account already exists; existing accounts are not silently promoted")
        conn.execute("INSERT INTO users(id,name,email,role,password_hash,approved,created_at) VALUES(?,?,?,?,?,1,?)",
                     (uid(),name,email,"admin",hashed,now()))
    print("Admin account created.")
if __name__=="__main__":
    main()

