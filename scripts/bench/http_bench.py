"""Gorev 6: client1 icinde calisan ardisik HTTP olcumu. CSV satirlarini stdout'a yazar.

Her istek ayri bir curl sureciyle, yani yeni bir baglantiyla gonderilir. Bu yuzden
duration_ms (curl time_total) DNS + TCP + TLS + istek/yanit suresinin toplamidir.
Zaman asimi (--max-time) istegin tamamina uygulanir.
"""
import argparse
import csv
import re
import subprocess
import sys
import time
from datetime import datetime, timezone

FIELDS = ["experiment_id", "repeat", "profile", "timestamp", "status_code",
          "http_version", "success", "timeout", "duration_ms", "instance_id"]
CURL_TIMEOUT = 28


def request(url, ca, timeout):
    started = datetime.now(timezone.utc).isoformat(timespec="milliseconds")
    proc = subprocess.run(
        ["curl", "--silent", "--show-error", "--http1.1", "--cacert", ca,
         "--max-time", str(timeout),
         "--write-out", "\n%{http_code},%{http_version},%{time_total}", url],
        capture_output=True, text=True, check=False)
    body, _, tail = proc.stdout.rpartition("\n")
    status, version, total = tail.split(",")
    instance = re.search(r"instance=(app\d+)", body)
    ok = proc.returncode == 0 and status == "200"
    if proc.returncode:
        print(f"{started} curl={proc.returncode} {proc.stderr.strip()}", file=sys.stderr)
    return {
        "timestamp": started,
        "status_code": status,
        "http_version": version if status != "000" else "",
        "success": int(ok),
        "timeout": int(proc.returncode == CURL_TIMEOUT),
        "duration_ms": f"{float(total) * 1000:.3f}",
        "instance_id": instance.group(1) if instance else "",
    }


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--experiment-id", required=True)
    p.add_argument("--repeat", type=int, required=True)
    p.add_argument("--profile", choices=["P0", "P1", "P2"], required=True)
    p.add_argument("--url", default="https://portal.g12.test/")
    p.add_argument("--ca", default="/etc/kampus-certs/caddy-ca.crt")
    p.add_argument("--warmup", type=int, default=10)
    p.add_argument("--requests", type=int, default=100)
    p.add_argument("--interval", type=float, default=0.2)
    p.add_argument("--timeout", type=float, default=5)
    a = p.parse_args()

    for _ in range(a.warmup):  # isinma istekleri kaydedilmez
        request(a.url, a.ca, a.timeout)
        time.sleep(a.interval)

    out = csv.DictWriter(sys.stdout, FIELDS, lineterminator="\n")
    for i in range(a.requests):
        if i:
            time.sleep(a.interval)
        row = request(a.url, a.ca, a.timeout)
        out.writerow({"experiment_id": a.experiment_id, "repeat": a.repeat,
                      "profile": a.profile, **row})
        sys.stdout.flush()


if __name__ == "__main__":
    main()
