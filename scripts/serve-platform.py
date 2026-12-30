"""Serve all built Flutter apps and one API on loopback until Ctrl+C."""
from __future__ import annotations
import argparse
import functools
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
import os
from pathlib import Path
import socket
import sys
import threading
import time
from urllib.request import urlopen
import uvicorn

ROOT=Path(__file__).resolve().parents[1]
CORE_PORTS={"rider":8101,"driver":8102,"admin":8103}
EXPANDED_PORTS={"fleet":8104,"finance":8105,"operations":8106,"courier":8107,"merchant":8109}
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--demo", action="store_true", help="Seed fictional local test accounts in demo.db only.")
    parser.add_argument("--database", type=Path)
    parser.add_argument("--expanded", action="store_true", help="Serve additional fleet/finance/operations/courier portals.")
    parser.add_argument("--mapbox-web",action="store_true",help="Serve explicitly built Mapbox web bundles for map apps.")
    parser.add_argument("--mapbox-test",action="store_true",help="Explicit synthetic demo with metered mapping; no real payments.")
    args=parser.parse_args()
    if args.mapbox_test and (not args.demo or not args.mapbox_web or not os.environ.get("RIDE_MAPBOX_PUBLIC_TOKEN","").startswith("pk.")):
        parser.error("Mapbox test requires demo, map-enabled bundles and public token")
    ports=dict(CORE_PORTS)
    if args.expanded:
        ports.update(EXPANDED_PORTS)
        if (ROOT/"apps"/"business"/"pubspec.yaml").exists(): ports["business"]=8108
    database=args.database.resolve() if args.database else ROOT/"backend"/"data"/("demo.db" if args.demo else "ride.db")
    os.environ.update(RIDE_DEMO="1" if args.demo else "0",RIDE_DB=str(database))
    if args.demo:
        os.environ["RIDE_ROUTING_URL"]=""
        if not args.mapbox_test: os.environ["RIDE_MAPBOX_PUBLIC_TOKEN"]=""
        os.environ.pop("RIDE_SERVICE_ZONES_JSON",None)
        os.environ.pop("RIDE_SERVICE_ZONES_FILE",None)
    sys.path.insert(0,str(ROOT/"backend"))
    runtime=ROOT/".runtime"
    runtime.mkdir(exist_ok=True)
    pid_file=runtime/"platform.pid"
    stop_file=runtime/"platform.stop"
    own_pid=str(os.getpid())
    # Reserve all app ports before starting; do not stop an unrelated process.
    servers=[]
    active_servers=[]
    api_thread=None
    api=None
    try:
        for name,port in ports.items():
            variant="web-mapbox" if args.mapbox_web and name in ("rider","driver","courier") else "web"
            assets=ROOT/"apps"/name/"build"/variant
            if not (assets/"index.html").is_file():
                raise FileNotFoundError(f"Build {name} first using scripts/build-web.ps1")
            handler=functools.partial(SimpleHTTPRequestHandler,directory=str(assets))
            servers.append(ThreadingHTTPServer(("127.0.0.1",port),handler))
        with socket.socket() as sock:
            sock.bind(("127.0.0.1",8000))
            sock.listen(128)
            api=uvicorn.Server(uvicorn.Config("main:app",host="127.0.0.1",port=8000,log_level="info"))
            api_thread=threading.Thread(target=api.run,kwargs={"sockets":[sock]},daemon=True)
            api_thread.start()
            try:
                for _ in range(80):
                    try:
                        with urlopen("http://127.0.0.1:8000/health",timeout=.5) as r:
                            if r.status==200: break
                    except OSError: time.sleep(.25)
                else: raise RuntimeError("API not healthy")
                for server in servers:
                    threading.Thread(target=server.serve_forever,daemon=True).start()
                    active_servers.append(server)
                mode=("DEMO: test accounts and test payments; live metered Mapbox mapping" if args.mapbox_test else "DEMO: test accounts and test payments only") if args.demo else "Local non-demo accounts (test payment adapter only)"
                print("\nRidePlatform:",mode,flush=True)
                print("Database:",database,flush=True)
                print("API: http://127.0.0.1:8000/docs",flush=True)
                for name,port in ports.items():
                    print(f"{name.capitalize()}: http://127.0.0.1:{port}/",flush=True)
                pid_file.write_text(own_pid,encoding="utf-8")
                print("Ctrl+C or scripts/stop-platform.ps1 to stop all local services.",flush=True)
                while api_thread.is_alive():
                    if stop_file.is_file() and stop_file.read_text(encoding="utf-8-sig").strip()==own_pid: break
                    time.sleep(.5)
            except KeyboardInterrupt:
                print("\nStopping local services...",flush=True)
            finally:
                for server in active_servers:
                    server.shutdown()
                api.should_exit=True
                api_thread.join(timeout=10)
    finally:
        for server in servers: server.server_close()
        if pid_file.is_file() and pid_file.read_text(encoding="utf-8-sig").strip()==own_pid: pid_file.unlink()
        if stop_file.is_file() and stop_file.read_text(encoding="utf-8-sig").strip()==own_pid: stop_file.unlink()

if __name__=="__main__":
    main()





