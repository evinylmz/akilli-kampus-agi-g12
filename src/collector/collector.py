"""Gorev 5: Collector. Iki sensorun konusunu okur, her alimi CSV satiri olarak stdout'a yazar.

Sorumlu: meltem_can. scripts/mqtt_run.sh tarafindan calistirilir; SIGTERM ile biter.
Yinelenen mesajlar elenmez, analiz betigi sayar. Gunluk satirlari stderr'e gider.
"""
import argparse
import csv
import json
import os
import signal
import sys
from datetime import datetime, timezone
from pathlib import Path

import paho.mqtt.client as mqtt

SENSORS = ("sensor1", "sensor2")
PID_FILE = Path("/tmp/collector.pid")


def log(text):
    print(text, file=sys.stderr, flush=True)


def make_row(topic, payload, received_at, qos, a):
    """Sozlesmedeki sirayla bir CSV satiri. Bozuk veya sahte mesajda ValueError verir."""
    data = json.loads(payload)
    if not isinstance(data, dict) or set(data) != {"sensor_id", "seq", "sent_at", "value"}:
        raise ValueError("alanlar sozlesmeye uymuyor")
    # Konuyu ACL korur; govdedeki kimlik konuyla ayni olmali
    if data["sensor_id"] != topic.split("/")[2]:
        raise ValueError("sensor_id konuyla uyusmuyor")
    sent_at = datetime.fromisoformat(data["sent_at"])
    latency_ms = (received_at - sent_at).total_seconds() * 1000
    return [a.experiment_id, a.repeat, a.profile, qos, data["sensor_id"], int(data["seq"]),
            data["sent_at"], received_at.isoformat(timespec="microseconds"), f"{latency_ms:.3f}"]


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--experiment-id", required=True)
    p.add_argument("--repeat", type=int, default=1)
    p.add_argument("--profile", choices=["P0", "P1", "P2"], default="P0")
    p.add_argument("--host", default="broker")
    p.add_argument("--port", type=int, default=8883)
    p.add_argument("--ca", default="/etc/kampus-certs/mqtt-ca.crt")
    a = p.parse_args()

    out = csv.writer(sys.stdout, lineterminator="\n")
    errors = []

    def on_connect(client, userdata, flags, reason_code, properties):
        if reason_code.is_failure:
            errors.append(f"baglanti reddedildi: {reason_code}")
            client.disconnect()
            return
        # Yalniz bu deneyin konulari; onceki kosudan kalan mesaj karismaz.
        # Abonelik QoS 1 oldugu icin mesaj, yayimlandigi QoS (0 veya 1) ile gelir.
        client.subscribe([(f"campus/g12/{s}/{a.experiment_id}", 1) for s in SENSORS])

    def on_subscribe(client, userdata, mid, reason_codes, properties):
        if any(rc.is_failure for rc in reason_codes):
            errors.append(f"abonelik reddedildi: {[str(rc) for rc in reason_codes]}")
            client.disconnect()
            return
        log("[collector] HAZIR")

    def on_message(client, userdata, msg):
        received_at = datetime.now(timezone.utc)
        try:
            row = make_row(msg.topic, msg.payload, received_at, msg.qos, a)
        except (ValueError, TypeError) as e:
            log(f"[collector] gecersiz mesaj atlandi ({msg.topic}): {e}")
            return
        out.writerow(row)
        sys.stdout.flush()

    client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2,
                         client_id=f"collector-{a.experiment_id}", protocol=mqtt.MQTTv5)
    client.username_pw_set("collector", os.environ["MQTT_PASS"])
    client.tls_set(ca_certs=a.ca)  # sertifika ve sunucu adi dogrulamasi acik kalir
    client.on_connect = on_connect
    client.on_subscribe = on_subscribe
    client.on_message = on_message

    signal.signal(signal.SIGTERM, lambda *_: client.disconnect())
    PID_FILE.write_text(str(os.getpid()))
    try:
        client.connect(a.host, a.port, keepalive=30)
        client.loop_forever()
    finally:
        PID_FILE.unlink(missing_ok=True)
    if errors:
        raise SystemExit(f"HATA: collector {errors[0]}")
    log("[collector] bitti")


if __name__ == "__main__":
    main()
