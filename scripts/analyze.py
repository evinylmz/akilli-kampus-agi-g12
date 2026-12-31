"""Gorev 6-7: ham CSV dosyalarindan ozet tablolari ve grafikleri uretir.

Kullanim (depo kokunden): ./scripts/analyze.sh [--http KLASOR] [--mqtt KLASOR]
                                               [--failover KLASOR] [--out KLASOR]
Klasor verilmezse results/raw altindaki en yeni http-*, mqtt-* ve failover-* kullanilir.
"""
import argparse
import csv
import math
import statistics
from collections import defaultdict
from datetime import datetime
from pathlib import Path

PROFILES = ["P0", "P1", "P2"]
PROFILE_LABELS = ["P0\nek bozulma yok", "P1\n50 ms", "P2\n50 ms + %1 kayıp"]
SENSORS = ["sensor1", "sensor2"]


# --- Hesaplama -------------------------------------------------------------

def p95(values):
    """Sirali n olcumde ceil(0,95 * n) sirasindaki deger (1'den baslayan sira)."""
    return sorted(values)[math.ceil(0.95 * len(values)) - 1] if values else None


def median(values):
    return statistics.median(values) if values else None


def http_summary(rows):
    """Her (profil, tekrar) icin bir satir. Gecikmeye yalniz basarili istekler girer."""
    groups = defaultdict(list)
    for r in rows:
        groups[r["profile"], int(r["repeat"])].append(r)
    result = []
    for (profile, repeat), g in sorted(groups.items()):
        ok = [float(r["duration_ms"]) for r in g if r["success"] == "1"]
        timeouts = sum(r["timeout"] == "1" for r in g)
        result.append({
            "profile": profile, "repeat": repeat, "requests": len(g),
            "successful": len(ok), "timeouts": timeouts,
            "other_failures": len(g) - len(ok) - timeouts,
            "success_pct": 100 * len(ok) / len(g),
            "median_ms": median(ok), "p95_ms": p95(ok),
        })
    return result


def mqtt_summary(rows, per_sensor):
    """Her (profil, QoS, tekrar) icin bir satir; tekrarlanan mesajin ilk alimi sayilir."""
    groups = defaultdict(list)
    for r in rows:
        groups[r["profile"], int(r["qos"]), int(r["repeat"])].append(r)
    produced = per_sensor * len(SENSORS)
    result = []
    for (profile, qos, repeat), g in sorted(groups.items()):
        first = {}
        for r in sorted(g, key=lambda r: r["received_at"]):
            first.setdefault((r["experiment_id"], r["sensor_id"], int(r["seq"])), r)
        latency = [float(r["latency_ms"]) for r in first.values()]
        result.append({
            "profile": profile, "qos": qos, "repeat": repeat, "produced": produced,
            "unique": len(first), "duplicates": len(g) - len(first),
            "delivery_pct": 100 * len(first) / produced,
            "median_ms": median(latency), "p95_ms": p95(latency),
        })
    return result


def aggregate(summary, keys, metrics):
    """Tekrarlarin ortalamasi ve min-maks araligi."""
    groups = defaultdict(list)
    for r in summary:
        groups[tuple(r[k] for k in keys)].append(r)
    result = []
    for key, g in sorted(groups.items()):
        row = dict(zip(keys, key), repeats=len(g))
        for m in metrics:
            values = [r[m] for r in g if r[m] is not None]
            row[f"{m}_mean"] = statistics.fmean(values) if values else None
            row[f"{m}_min"] = min(values, default=None)
            row[f"{m}_max"] = max(values, default=None)
        result.append(row)
    return result


def parse_time(text):
    return datetime.fromisoformat(text.replace("Z", "+00:00")).timestamp()


def recovery_seconds(requests, stop_requested_s, stop_completed_s):
    """app1 durduktan sonraki ilk bes ardisik basarinin baslangicina kadar gecen sure.

    Durdurma komutundan sonra basarisiz istek yoksa None doner (kesinti gozlenmedi).
    Komut verilince app1 kapanmaya baslar; bu yuzden hatalar komut anindan, sure ise
    durdurmanin tamamlandigi andan itibaren sayilir.
    Deney baslangici dosyada yok; planlanan saniyesine en yakin gonderilen
    istekten tahmin edilir (istekler plandan once gonderilmez).
    """
    start = min(parse_time(r["timestamp"]) - int(r["second"]) for r in requests)
    sent = [(parse_time(r["timestamp"]) - start, r["success"] == "1") for r in requests]
    if all(ok for t, ok in sent if t >= stop_requested_s):
        return None
    after = [x for x in sent if x[0] >= stop_completed_s]
    for i in range(len(after) - 4):
        if all(ok for _, ok in after[i:i + 5]):
            return after[i][0] - stop_completed_s
    return math.inf


# --- Dosya okuma / yazma ---------------------------------------------------

def read_csv(path):
    with open(path, encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def write_csv(path, rows):
    with open(path, "w", encoding="utf-8", newline="") as f:
        out = csv.DictWriter(f, rows[0].keys(), lineterminator="\n")
        out.writeheader()
        for r in rows:
            out.writerow({k: "" if v is None else f"{v:.3f}" if isinstance(v, float) else v
                          for k, v in r.items()})
    print(f"yazildi: {path}")


def read_events(path):
    """failover.sh olaylari: 'elapsed_ms_and_action' sutunu '32705:stop' bicimindedir."""
    events = {}
    for r in read_csv(path):
        ms, action = r["elapsed_ms_and_action"].split(":")
        events[action, r["state"]] = int(ms) / 1000
    return events


def newest(prefix):
    found = sorted(p for p in Path("results/raw").glob(f"{prefix}-*") if p.is_dir())
    return found[-1] if found else None


# --- Grafikler -------------------------------------------------------------

INK, MUTED, GRID, AXIS = "#191919", "#666666", "#e7e7e7", "#c2c2c2"
BLUE, ORANGE, BAD = "#257de0", "#f47230", "#dc3c3d"


def pyplot():
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    plt.rcParams.update({
        "font.size": 10, "text.color": INK, "axes.labelcolor": MUTED,
        "xtick.color": MUTED, "ytick.color": MUTED, "axes.edgecolor": AXIS,
        "axes.spines.top": False, "axes.spines.right": False,
        "axes.grid": True, "axes.grid.axis": "y", "grid.color": GRID,
        "axes.axisbelow": True, "axes.titlesize": 11, "axes.titlelocation": "left",
        "legend.frameon": False, "savefig.dpi": 200,
    })
    return plt


def number(value):
    return f"{value:.1f}".replace(".", ",")


def draw_repeats(ax, x, values, color, label=None, marker="o"):
    """Tekrarlar nokta, ortalama yatay cizgi ve sayi olarak gosterilir."""
    values = [v for v in values if v is not None]
    if not values:
        return
    mean = statistics.fmean(values)
    offsets = [(i - (len(values) - 1) / 2) * 0.07 for i in range(len(values))]
    ax.hlines(mean, x - 0.15, x + 0.15, color=color, lw=2, zorder=2)
    ax.scatter([x + o for o in offsets], values, s=45, color=color, marker=marker,
               edgecolor="white", linewidth=1, zorder=3, label=label)
    ax.annotate(f"ort. {number(mean)}", (x, max(values)), xytext=(0, 8),
                textcoords="offset points", ha="center", color=INK)


def percent_axis(ax, lowest):
    """Yuzde ekseni; farklar gorunsun diye alt sinir veriye gore secilir."""
    low = max(0, math.floor((lowest - 1) / 5) * 5)
    ax.set_ylim(low, 100 + (100 - low) * 0.12)
    ax.set_yticks([low + (100 - low) * i / 5 for i in range(6)])
    if low:
        ax.set_xlabel(f"Dikey eksen %{low}'den başlar", fontsize=8)


def save(plt, fig, path):
    fig.savefig(path, bbox_inches="tight")
    plt.close(fig)
    print(f"yazildi: {path}")


def plot_http(plt, summary, path, note):
    fig, axes = plt.subplots(1, 2, figsize=(9, 4), layout="constrained")
    for ax, metric in zip(axes, ["p95_ms", "success_pct"]):
        for x, profile in enumerate(PROFILES):
            draw_repeats(ax, x, [r[metric] for r in summary if r["profile"] == profile], BLUE)
        ax.set_xticks(range(3), PROFILE_LABELS)
        ax.set_xlim(-0.5, 2.5)
    axes[0].set_title("HTTP p95 süresi (ms)")
    axes[0].set_ylim(0, axes[0].get_ylim()[1] * 1.12)
    axes[1].set_title("HTTP başarı oranı (%)")
    percent_axis(axes[1], min(r["success_pct"] for r in summary))
    fig.supxlabel(f"Nokta: tekrar, çizgi ve sayı: ortalama. {note}", fontsize=8, color=MUTED)
    save(plt, fig, path)


def plot_mqtt(plt, summary, path, note):
    fig, axes = plt.subplots(1, 2, figsize=(9, 4), layout="constrained")
    for ax, metric in zip(axes, ["delivery_pct", "p95_ms"]):
        for qos, color, marker, shift in [(0, BLUE, "o", -0.2), (1, ORANGE, "s", 0.2)]:
            for x, profile in enumerate(PROFILES):
                draw_repeats(ax, x + shift, [r[metric] for r in summary
                                             if r["profile"] == profile and r["qos"] == qos],
                             color, f"QoS {qos}" if x == 0 else None, marker)
        ax.set_xticks(range(3), PROFILE_LABELS)
        ax.set_xlim(-0.5, 2.5)
    axes[0].set_title("MQTT benzersiz teslim oranı (%)")
    percent_axis(axes[0], min(r["delivery_pct"] for r in summary))
    axes[1].set_title("MQTT p95 gecikme (ms)")
    axes[1].set_ylim(0, axes[1].get_ylim()[1] * 1.12)
    fig.legend(*axes[0].get_legend_handles_labels(), loc="outside upper right", ncols=2)
    fig.supxlabel(f"Nokta: tekrar, çizgi ve sayı: ortalama. {note}", fontsize=8, color=MUTED)
    save(plt, fig, path)


def plot_failover(plt, repeats, path, note):
    fig, axes = plt.subplots(len(repeats), 1, figsize=(9, 1.5 * len(repeats) + 1),
                             sharex=True, layout="constrained", squeeze=False)
    styles = [("app1", BLUE, "o", "app1 yanıtladı"), ("app2", ORANGE, "s", "app2 yanıtladı"),
              (None, BAD, "X", "başarısız istek")]
    handles = {}
    for ax, (repeat, requests, events) in zip(axes[:, 0], repeats):
        ax.axvspan(events["stop", "completed"], events["start", "requested"],
                   color=GRID, lw=0, zorder=0)
        for instance, color, marker, label in styles:
            xs = [int(r["second"]) for r in requests
                  if (r["success"] == "1" and r["instance_id"] == instance)
                  or (r["success"] == "0" and instance is None)]
            handles[label] = ax.scatter(xs, [int(instance is not None)] * len(xs), s=28,
                                        color=color, marker=marker, zorder=3)
        ax.set_yticks([0, 1], ["başarısız", "başarılı"])
        ax.set_ylim(-0.5, 1.5)
        ax.set_xlim(-1, 90)
        ax.set_title(f"Tekrar {repeat}", fontsize=10)
    axes[-1, 0].set_xlabel("Deney saniyesi (gri alan: app1 kapalı)")
    fig.legend(handles.values(), handles.keys(), loc="outside upper right", ncols=3)
    fig.supxlabel(note, fontsize=8, color=MUTED)
    save(plt, fig, path)


# --- Ana akis --------------------------------------------------------------

def warn_missing(summary, keys, expected):
    seen = {tuple(r[k] for k in keys) for r in summary}
    for combo in expected:
        if combo not in seen:
            print(f"UYARI: eksik kosu {dict(zip(keys, combo))}")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--http", type=Path, default=newest("http"))
    p.add_argument("--mqtt", type=Path, default=newest("mqtt"))
    p.add_argument("--failover", type=Path, default=newest("failover"))
    p.add_argument("--mqtt-per-sensor", type=int, default=120)
    p.add_argument("--out", type=Path, default=Path("results"))
    a = p.parse_args()
    figures, tables = a.out / "figures", a.out / "summary"
    figures.mkdir(parents=True, exist_ok=True)
    tables.mkdir(parents=True, exist_ok=True)
    plt = pyplot()

    if a.http:
        s = http_summary(read_csv(a.http / "requests.csv"))
        warn_missing(s, ["profile", "repeat"], [(q, r) for q in PROFILES for r in (1, 2, 3)])
        write_csv(tables / "http_tekrarlar.csv", s)
        write_csv(tables / "http_ozet.csv",
                  aggregate(s, ["profile"], ["success_pct", "median_ms", "p95_ms"]))
        plot_http(plt, s, figures / "http_p95_basari.png", f"Veri: {a.http.name}")
    else:
        print("atlandi: HTTP verisi yok")

    if a.mqtt:
        s = mqtt_summary(read_csv(a.mqtt / "messages.csv"), a.mqtt_per_sensor)
        warn_missing(s, ["profile", "qos", "repeat"],
                     [(q, k, r) for q in PROFILES for k in (0, 1) for r in (1, 2, 3)])
        write_csv(tables / "mqtt_tekrarlar.csv", s)
        write_csv(tables / "mqtt_ozet.csv", aggregate(
            s, ["profile", "qos"], ["delivery_pct", "duplicates", "median_ms", "p95_ms"]))
        plot_mqtt(plt, s, figures / "mqtt_qos.png", f"Veri: {a.mqtt.name}")
    else:
        print("atlandi: MQTT verisi yok")

    if a.failover:
        repeats, rows = [], []
        for path in sorted(a.failover.glob("requests-*.csv")):
            repeat = int(path.stem.split("-")[1])
            requests = read_csv(path)
            events = read_events(a.failover / f"events-{repeat}.csv")
            repeats.append((repeat, requests, events))
            recovery = recovery_seconds(requests, events["stop", "requested"],
                                        events["stop", "completed"])
            rows.append({
                "repeat": repeat, "requests": len(requests),
                "failed": sum(r["success"] == "0" for r in requests),
                "recovery_s": "kesinti gozlenmedi" if recovery is None else recovery,
            })
        write_csv(tables / "kesinti_ozet.csv", rows)
        plot_failover(plt, repeats, figures / "kesinti_zaman.png", f"Veri: {a.failover.name}")
    else:
        print("atlandi: kesinti verisi yok")


if __name__ == "__main__":
    main()
