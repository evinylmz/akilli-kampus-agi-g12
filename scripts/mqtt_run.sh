#!/usr/bin/env bash
# Gorev 5: Tek bir MQTT kosusu. Iki sensor es zamanli yayin yapar, collector CSV'ye yazar.
# Kullanim: ./scripts/mqtt_run.sh
#               Gorev 5 kaniti: P0, QoS 1, 65 mesaj (en az 60 sn) -> evidence/task5_mqtt_data.csv
#           ./scripts/mqtt_run.sh <P0|P1|P2> <qos: 0|1> <tekrar> <mesaj> <csv>
#               Gorev 6 icin: satirlari verilen CSV'ye ekler
# Profil yalnizca etikettir; kurali once scripts/netem/netem.sh ile uygulayin.
# On kosul: ./scripts/up.sh    Sorumlu: meltem_can
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

EVIDENCE="evidence/task5_mqtt_data.csv"
HEADER="experiment_id,repeat,profile,qos,sensor_id,seq,sent_at,received_at,latency_ms"
DRAIN_S=15   # son mesajdan sonra geciken teslimler icin bekleme

case $# in
    0) set -- P0 1 1 65 "$EVIDENCE"; rm -f "$EVIDENCE" ;;
    5) ;;
    *) sed -n '3,6p' "${BASH_SOURCE[0]}" >&2; exit 2 ;;
esac
profile="$1" qos="$2" repeat="$3" count="$4" csv="$5"
[[ "$profile" =~ ^P[012]$ && "$qos" =~ ^[01]$ && "$repeat" =~ ^[1-9][0-9]*$ && "$count" =~ ^[1-9][0-9]*$ ]] \
    || { echo "HATA: gecersiz parametre" >&2; exit 2; }

env_value() { sed -n "s/^$1=//p" .env | tail -n 1 | tr -d '\r'; }

# Parola komut satirinda ve compose ciktisinda gorunmesin diye ortamdan aktarilir.
run_in() {
    local svc="$1"; shift
    MQTT_PASS="$(env_value "MQTT_${svc^^}_PASS")" \
        docker exec -i -e MQTT_PASS "g12-$svc" python -u "/app/$@" </dev/null
}

stop_collector() {
    docker exec g12-collector sh -c \
        'test ! -f /tmp/collector.pid || kill -TERM "$(cat /tmp/collector.pid)"' 2>/dev/null || true
}

experiment_id="mqtt-$(date -u +%Y%m%dT%H%M%SZ)-$profile-q$qos-r$repeat"
mkdir -p "$(dirname "$csv")"
[[ -s "$csv" ]] || echo "$HEADER" > "$csv"
tmp="$(mktemp -d)"
trap 'stop_collector; rm -rf "$tmp"' EXIT

run_in collector collector.py --experiment-id "$experiment_id" --repeat "$repeat" --profile "$profile" \
    > "$tmp/rows.csv" 2> "$tmp/collector.log" &
collector_job=$!
for _ in {1..30}; do
    grep -q HAZIR "$tmp/collector.log" && break
    kill -0 "$collector_job" 2>/dev/null || break
    sleep 0.5
done
grep -q HAZIR "$tmp/collector.log" \
    || { cat "$tmp/collector.log" >&2; echo "HATA: collector hazir degil" >&2; exit 1; }

echo "[mqtt_run] $experiment_id: sensor basina $count mesaj, yaklasik $((count + DRAIN_S)) sn"
sensor_args=(--experiment-id "$experiment_id" --qos "$qos" --count "$count")
run_in sensor1 sensor.py "${sensor_args[@]}" & job1=$!
run_in sensor2 sensor.py "${sensor_args[@]}" & job2=$!
rc=0
wait "$job1" || rc=1
wait "$job2" || rc=1

sleep "$DRAIN_S"
stop_collector
wait "$collector_job" || rc=1
cat "$tmp/collector.log" >&2
cat "$tmp/rows.csv" >> "$csv"

for sensor in sensor1 sensor2; do
    awk -F, -v s="$sensor" -v n="$count" '
        $5 == s { rows++; if (!($6 in seen)) { seen[$6] = 1; uniq++ } }
        END { printf "[mqtt_run] %s: uretilen=%d benzersiz=%d yinelenen=%d\n", s, n, uniq, rows - uniq }
    ' "$tmp/rows.csv"
done
[[ -s "$tmp/rows.csv" ]] || rc=1
[[ $rc -eq 0 ]] || { echo "HATA: kosu tamamlanamadi, yukaridaki iletilere bakin" >&2; exit 1; }
echo "[mqtt_run] Tamam: $csv"
