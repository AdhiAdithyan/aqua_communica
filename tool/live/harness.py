"""Harness for integration_test/live_app_test.dart on a device: the device cannot run host
processes, so it calls these endpoints. Local seeded database only; see README.md.

LIVE_BACKEND=<backend dir> [LIVE_PY=<python>] python harness.py   (serves 0.0.0.0:9000)
"""
import json, os, re, subprocess, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
PY = os.environ.get("LIVE_PY", sys.executable)  # python with the backend requirements
BACKEND = os.environ["LIVE_BACKEND"]  # the Django backend source (not in this repo)
ENV = dict(os.environ, LIVE_DB=os.path.join(HERE, "live.sqlite3"), PYTHONPATH=f"{BACKEND}:{HERE}")
OPS = {"raise_alerts", "complete_latest", "clear_sessions", "fresh_record", "stale_record"}

class H(BaseHTTPRequestHandler):
    def _send(self, code, body):
        data = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/otp":
            log = open(os.path.join(HERE, "server.log"), encoding="utf-8", errors="replace").read()
            found = re.findall(r"verification code is (\d{4})", log)
            return self._send(200 if found else 404, found[-1] if found else "")
        self._send(404, "")

    def do_POST(self):
        if self.path.startswith("/op/") and self.path[4:] in OPS:
            r = subprocess.run([PY, os.path.join(HERE, "server_ops.py"), self.path[4:]],
                               env=ENV, cwd=BACKEND, capture_output=True, text=True)
            return self._send(200 if r.returncode == 0 else 500, r.stdout + r.stderr)
        self._send(404, "")

    def log_message(self, *a):
        pass

ThreadingHTTPServer(("0.0.0.0", 9000), H).serve_forever()
