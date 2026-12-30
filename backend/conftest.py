"""Isolated synthetic fixtures, for backend tests only."""
import os
import tempfile
from pathlib import Path

os.environ["RIDE_DEMO_PASSWORD"] = "DemoPass123!"
os.environ["RIDE_DEMO"] = "0"
os.environ["RIDE_ROUTING_URL"] = ""
os.environ["RIDE_MAPBOX_PUBLIC_TOKEN"] = ""
os.environ.pop("RIDE_SERVICE_ZONES_JSON", None)
os.environ.pop("RIDE_SERVICE_ZONES_FILE", None)
_test_dir = tempfile.TemporaryDirectory(prefix="wallstreet-rides-tests-")
os.environ["RIDE_DB"] = str(Path(_test_dir.name) / "import-only.db")

def pytest_sessionfinish(session, exitstatus):
    _test_dir.cleanup()