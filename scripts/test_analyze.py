"""analyze.py hesaplarini elle dogrulanabilir sahte veriyle sinar.

Calistirma: python3 -m unittest discover -s scripts -p 'test_*.py'
"""
import unittest

import analyze


def http_row(duration, success=1, timeout=0):
    return {"profile": "P1", "repeat": "1", "duration_ms": str(duration),
            "success": str(success), "timeout": str(timeout)}


def mqtt_row(sensor, seq, received, latency, qos=1):
    return {"experiment_id": "x", "profile": "P2", "qos": str(qos), "repeat": "1",
            "sensor_id": sensor, "seq": str(seq), "latency_ms": str(latency),
            "received_at": f"2026-01-01T00:00:{received:02d}.000+00:00"}


def second_row(second, success=1):
    return {"second": str(second), "success": str(success),
            "timestamp": f"2026-01-01T00:00:{second:02d}.000Z"}


class AnalyzeTest(unittest.TestCase):
    def test_p95_uses_ceil_rank(self):
        self.assertEqual(analyze.p95(range(1, 101)), 95)
        self.assertEqual(analyze.p95(range(1, 11)), 10)
        self.assertIsNone(analyze.p95([]))

    def test_http_failures_counted_but_not_in_latency(self):
        rows = [http_row(10), http_row(20), http_row(5000, 0, 1), http_row(7, 0)]
        s = analyze.http_summary(rows)[0]
        self.assertEqual((s["success_pct"], s["timeouts"], s["other_failures"]), (50, 1, 1))
        self.assertEqual((s["median_ms"], s["p95_ms"]), (15, 20))

    def test_mqtt_duplicates_and_loss(self):
        rows = [mqtt_row("sensor1", 1, 1, 50), mqtt_row("sensor1", 1, 9, 8000),
                mqtt_row("sensor2", 1, 2, 60)]
        s = analyze.mqtt_summary(rows, per_sensor=2)[0]
        self.assertEqual((s["unique"], s["duplicates"], s["delivery_pct"]), (2, 1, 50))
        self.assertEqual(s["p95_ms"], 60)  # gec gelen kopya gecikmeyi etkilemez

    def test_aggregate_mean_and_range(self):
        rows = [{"profile": "P0", "p95_ms": v} for v in (10, 20, 60)]
        s = analyze.aggregate(rows, ["profile"], ["p95_ms"])[0]
        self.assertEqual((s["p95_ms_mean"], s["p95_ms_min"], s["p95_ms_max"]), (30, 10, 60))

    def test_recovery(self):
        rows = [second_row(i, int(i not in (11, 13))) for i in range(30)]
        self.assertAlmostEqual(analyze.recovery_seconds(rows, 10.2, 10.5), 3.5)

    def test_recovery_failure_while_stopping(self):
        rows = [second_row(i, int(i != 12)) for i in range(30)]
        self.assertAlmostEqual(analyze.recovery_seconds(rows, 10.2, 12.6), 0.4)

    def test_recovery_no_outage(self):
        rows = [second_row(i) for i in range(30)]
        self.assertIsNone(analyze.recovery_seconds(rows, 10.2, 10.5))


if __name__ == "__main__":
    unittest.main()
