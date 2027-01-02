"""Gorev 5: Sentetik sensor. Saniyede bir JSON mesajini MQTT 5.0 + TLS ile yayimlar.

Sorumlu: meltem_can. scripts/mqtt_run.sh tarafindan calistirilir.
Senaryo ve deger dagilimlari: docs/senaryo.md
"""
import argparse
import json
import os
import random
import sys
import threading
import time
from datetime import datetime, timezone

import paho.mqtt.client as mqtt

INTERVAL_S = 1.0
ACK_WAIT_S = 15


def make_value(sensor_id, rng):
    if sensor_id == "sensor1":  # derslik sicakligi (C): normal dagilim
        return round(rng.gauss(24.0, 0.8), 2)
    if sensor_id == "sensor2":  # dolu kutuphane koltugu: binom dagilimi (120 koltuk)
        return rng.binomialvariate(120, 0.35)
    raise SystemExit(f"HATA: bilinmeyen sensor: {sensor_id}")


def utc_now():
    return datetime.now(timezone.utc).isoformat(timespec="microseconds")


def log(text):
    print(text + "\n", end="", file=sys.stderr, flush=True)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--experiment-id", required=True)
    p.add_argument("--qos", type=int, choices=[0, 1], default=1)
    p.add_argument("--count", type=int, default=120)
    p.add_argument("--host", default="broker")
    p.add_argument("--port", type=int, default=8883)
    p.add_argument("--ca", default="/etc/kampus-certs/mqtt-ca.crt")
    a = p.parse_args()

    sensor_id = os.environ["SENSOR_ID"]
    topic = f"campus/g12/{sensor_id}/{a.experiment_id}"
    # Sabit tohum: her kosuda ayni deger dizisi uretilir
    rng = random.Random(f"g12-{sensor_id}")

    connected = threading.Event()
    refused = []
    rejected = []

    def on_connect(client, userdata, flags, reason_code, properties):
        if reason_code.is_failure:
            refused.append(str(reason_code))
        connected.set()

    def on_publish(client, userdata, mid, reason_code, properties):
        if reason_code.is_failure:  # yalniz QoS 1'de broker yaniti vardir
            rejected.append(str(reason_code))

    client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2,
                         client_id=f"{sensor_id}-{a.experiment_id}", protocol=mqtt.MQTTv5)
    client.username_pw_set(sensor_id, os.environ["MQTT_PASS"])
    client.tls_set(ca_certs=a.ca)  # sertifika ve sunucu adi dogrulamasi acik kalir
    client.on_connect = on_connect
    client.on_publish = on_publish
    client.connect(a.host, a.port, keepalive=30)
    client.loop_start()
    if not connected.wait(15) or refused:
        raise SystemExit(f"HATA: {sensor_id} baglanamadi: {refused or 'zaman asimi'}")

    log(f"[{sensor_id}] basladi konu={topic} qos={a.qos} mesaj={a.count}")
    pending = []
    start = time.monotonic()
    for i in range(a.count):
        # Mutlak takvim: gecikmeler birikip araligi kaydirmaz
        time.sleep(max(0, start + i * INTERVAL_S - time.monotonic()))
        payload = json.dumps({"sensor_id": sensor_id, "seq": i + 1,
                              "sent_at": utc_now(), "value": make_value(sensor_id, rng)})
        pending.append(client.publish(topic, payload, qos=a.qos, retain=False))

    deadline = time.monotonic() + ACK_WAIT_S
    while time.monotonic() < deadline and any(
            m.rc == mqtt.MQTT_ERR_SUCCESS and not m.is_published() for m in pending):
        time.sleep(0.05)
    incomplete = sum(m.rc != mqtt.MQTT_ERR_SUCCESS or not m.is_published() for m in pending)
    client.disconnect()
    client.loop_stop()
    log(f"[{sensor_id}] bitti uretilen={a.count} tamamlanmayan={incomplete} reddedilen={len(rejected)}")
    if rejected:
        raise SystemExit(f"HATA: broker yayini reddetti: {rejected[0]}")


if __name__ == "__main__":
    main()
