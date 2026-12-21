"""Baslangic sensor iskeleti (Gorev 1) - Meltem Can (Gorev 5 & 9) tarafindan MQTT 5.0 + TLS ile tamamlanacaktir."""
import os
import time

SENSOR_ID = os.getenv("SENSOR_ID", "sensor1")
TEAM_OWNER = "meltem_can"

if __name__ == "__main__":
    print(f"[{SENSOR_ID}] bootstrap container ready", flush=True)
    while True:
        time.sleep(30)
