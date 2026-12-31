#!/usr/bin/env bash
# Gorev 5: Broker TLS, kimlik dogrulama ve ACL testleri (pozitif + negatif)
# On kosul: ./scripts/up.sh
# Sorumlu: meltem_can
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
mkdir -p evidence

OUT="evidence/task5_mqtt_security.txt"
RUN_ID="t$(date -u +%Y%m%dT%H%M%SZ)"
LISTENER="g12-mqtt-test-listener"
BROKER_IMAGE="$(docker inspect -f '{{.Config.Image}}' g12-broker)"
trap 'docker rm -f "$LISTENER" >/dev/null 2>&1 || true' EXIT

env_value() {
    sed -n "s/^$1=//p" .env | tail -n 1 | tr -d '\r'
}
SENSOR1_PASS="$(env_value MQTT_SENSOR1_PASS)"
SENSOR2_PASS="$(env_value MQTT_SENSOR2_PASS)"
COLLECTOR_PASS="$(env_value MQTT_COLLECTOR_PASS)"

# publish <ag> <sunucu> <port> <kullanici|-> <parola> <konu> <mesaj>
# Parola komut satirinda gorunmesin diye ortam degiskeniyle aktarilir.
publish() {
    MQTT_PASS="$5" timeout 20 docker run --rm --network "$1" --entrypoint sh \
        -e MQTT_PASS -v "$ROOT_DIR/config/certs:/certs:ro" "$BROKER_IMAGE" -c '
            if [ "$3" = "-" ]; then set -- "$1" "$2" "" "$4" "$5"; fi
            exec mosquitto_pub -V mqttv5 -q 1 -h "$1" -p "$2" --cafile /certs/mqtt-ca.crt \
                ${3:+-u "$3" -P "$MQTT_PASS"} -t "$4" -m "$5"
        ' sh "$2" "$3" "$4" "$6" "$7" 2>&1
}

failures=0
# check <aciklama> <beklenen: ok | hata metni (regex)> <publish argumanlari...>
check() {
    local title="$1" expected="$2" output rc=0
    shift 2
    output="$(publish "$@")" || rc=$?
    echo "--- $title"
    echo "  cikis kodu: $rc; cikti: ${output:-<bos>}"
    if [[ "$expected" == "ok" ]]; then
        if [[ $rc -eq 0 && -z "$output" ]]; then echo "  [BASARILI]"; return; fi
    elif grep -Eqi "$expected" <<< "$output"; then
        echo "  [BASARILI - ENGELLENDI]"; return
    fi
    echo "  [HATA] beklenen sonuc: $expected"
    failures=$((failures + 1))
}

run_tests() {
    echo "=== Grup 12 - Gorev 5 MQTT TLS, Kimlik ve ACL Testleri ==="
    echo "Kayit zamani (UTC): $(date -u +"%Y-%m-%dT%H:%M:%SZ")"
    echo "Kosu kimligi: $RUN_ID"
    echo

    # Dinleyici tum testler boyunca acik kalir; reddedilen mesajlarin iletilmedigini de gosterir.
    MQTT_PASS="$COLLECTOR_PASS" docker run -d --name "$LISTENER" --network g12_backend \
        --entrypoint sh -e MQTT_PASS -v "$ROOT_DIR/config/certs:/certs:ro" "$BROKER_IMAGE" -c '
            exec mosquitto_sub -d -v -V mqttv5 -q 1 -h broker -p 8883 --cafile /certs/mqtt-ca.crt \
                -u collector -P "$MQTT_PASS" -t "campus/g12/#"' >/dev/null
    local ready=0 logs
    for _ in {1..15}; do
        logs="$(docker logs "$LISTENER" 2>&1)"
        if grep -q "Subscribed" <<< "$logs"; then ready=1; break; fi
        sleep 1
    done
    if [[ $ready -ne 1 ]]; then
        docker logs "$LISTENER" 2>&1
        echo "[HATA] collector broker'a baglanip abone olamadi."
        exit 1
    fi

    local s1="campus/g12/sensor1/test" s2="campus/g12/sensor2/test"
    check "Pozitif: sensor1 kendi konusuna yazar" ok \
        g12_devices broker 8883 sensor1 "$SENSOR1_PASS" "$s1" "$RUN_ID-izinli-1"
    check "Pozitif: sensor2 kendi konusuna yazar" ok \
        g12_devices broker 8883 sensor2 "$SENSOR2_PASS" "$s2" "$RUN_ID-izinli-2"
    check "Negatif: yanlis parola" "not authori[sz]ed|bad user" \
        g12_devices broker 8883 sensor1 "yanlis-parola" "$s1" "$RUN_ID-yasak-parola"
    check "Negatif: anonim baglanti" "not authori[sz]ed" \
        g12_devices broker 8883 - "" "$s1" "$RUN_ID-yasak-anonim"
    check "Negatif: sensor1, sensor2 konusuna yazar" "not authori[sz]ed" \
        g12_devices broker 8883 sensor1 "$SENSOR1_PASS" "$s2" "$RUN_ID-yasak-konu"
    check "Negatif: collector yayin yapar" "not authori[sz]ed" \
        g12_backend broker 8883 collector "$COLLECTOR_PASS" "$s1" "$RUN_ID-yasak-collector"
    check "Negatif: sertifikada olmayan adla (IP) baglanti" "certificate|tls|ssl" \
        g12_devices 10.77.20.10 8883 sensor1 "$SENSOR1_PASS" "$s1" "$RUN_ID-yasak-ad"
    check "Negatif: sifresiz 1883 portu kapali" "refused" \
        g12_devices broker 1883 sensor1 "$SENSOR1_PASS" "$s1" "$RUN_ID-yasak-1883"

    sleep 1
    local received
    received="$(docker logs "$LISTENER" 2>&1 | grep "^campus/g12/.*$RUN_ID" || true)"
    echo "--- Collector'a ulasan test mesajlari"
    echo "${received:-<yok>}"
    if [[ "$(grep -c izinli <<< "$received")" -eq 2 ]] && ! grep -q yasak <<< "$received"; then
        echo "  [BASARILI] Yalnizca izinli iki mesaj iletildi."
    else
        echo "  [HATA] Iletilen mesajlar beklenenden farkli."
        failures=$((failures + 1))
    fi

    echo
    echo "SONUC: basarisiz kontrol sayisi = $failures"
    [[ $failures -eq 0 ]]
}

run_tests | tee "$OUT"
echo "[test_mqtt_security] Kanit kaydedildi: $OUT"
