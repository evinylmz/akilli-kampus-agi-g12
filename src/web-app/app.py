import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class CampusApp(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/health":
            status, body = 200, "OK\n"
        elif self.path == "/":
            instance_id = os.getenv("INSTANCE_ID", "app-local")
            status, body = 200, f"Akilli Kampus Agi | instance={instance_id}\n"
        else:
            status, body = 404, "Not found\n"

        response = body.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(response)))
        self.end_headers()
        self.wfile.write(response)


if __name__ == "__main__":
    port = int(os.getenv("APP_PORT", "8000"))
    with ThreadingHTTPServer(("0.0.0.0", port), CampusApp) as server:
        server.serve_forever() 