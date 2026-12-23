"""Baslangic web servisi iskeleti (Gorev 1-3) - Elif Ozdemir (Gorev 4) tarafindan genisletilecektir."""
import json
import os
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

INSTANCE_ID = os.getenv("INSTANCE_ID", "app-unknown")
PORT = int(os.getenv("APP_PORT", "8000"))
TEAM_OWNER = "elif_ozdemir"


class CampusHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def _send_json(self, status_code: int, payload: dict) -> None:
        body = (json.dumps(payload) + "\n").encode("utf-8")
        self.send_response(status_code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:
        now = datetime.now(timezone.utc).isoformat()
        if self.path == "/health":
            self._send_json(200, {"status": "ok", "instance_id": INSTANCE_ID, "timestamp": now})
        else:
            self._send_json(
                200,
                {
                    "service": "akilli-kampus-portal",
                    "group": "g12",
                    "instance_id": INSTANCE_ID,
                    "path": self.path,
                    "timestamp": now,
                },
            )


if __name__ == "__main__":
    server = ThreadingHTTPServer(("0.0.0.0", PORT), CampusHandler)
    print(f"[{INSTANCE_ID}] listening on 0.0.0.0:{PORT}", flush=True)
    server.serve_forever()
