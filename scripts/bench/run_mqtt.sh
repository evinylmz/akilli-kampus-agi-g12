#!/usr/bin/env bash
# Gorev 6-7: MQTT olcumu. 3 profil x 3 tekrar x 2 QoS = 18 kosu, sensor basina 120 mesaj.
# Kullanim: ./scripts/bench/run_mqtt.sh          gercek olcum (yaklasik 45 dk) -> results/raw/
#           ./scripts/bench/run_mqtt.sh --trial  kisa deneme  (yaklasik 3 dk)  -> results/trial/ (git disi)
# Her kosuyu scripts/mqtt_run.sh yapar; bu betik ag kuralini uygular ve kosulari siralar.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

sensors=(sensor1 sensor2)
messages=120
repeats=3
base=results/raw
prefix=mqtt
case "${1:-}" in
    "")
        if ! git cat-file -e HEAD:docs/hipotezler.md 2>/dev/null; then
            echo "HATA: Once iki hipotez docs/hipotezler.md dosyasina yazilip commit edilmeli." >&2
            echo "Denemek icin: $0 --trial" >&2
            exit 1
        fi
        ;;
    --trial) messages=5; repeats=1; base=results/trial; prefix=trial-mqtt ;;
    *) sed -n '3,4p' "${BASH_SOURCE[0]}" >&2; exit 2 ;;
esac

# Ayni netem islemini iki sensorde de yapar: each <islem> [profil]
each() {
    local s rc=0
    for s in "${sensors[@]}"; do ./scripts/netem/netem.sh "$@" "$s" || rc=1; done
    return "$rc"
}

each clear
trap 'each clear >/dev/null || echo "UYARI: netem kurali temizlenemedi" >&2' EXIT

batch="$prefix-$(date -u +%Y%m%dT%H%M%SZ)"
out="$base/$batch"
mkdir -p "$out"
{
    echo "olcum=$batch"
    echo "git_commit=$(git rev-parse HEAD)"
    echo "git_uncommitted_files=$(git status --porcelain --untracked-files=no | wc -l)"
    echo "kernel=$(uname -r)"
    echo "docker=$(docker version --format '{{.Server.Version}}')"
    echo "broker=$(docker inspect -f '{{.Config.Image}}' g12-broker)"
    echo "paho_mqtt=$(docker compose exec -T sensor1 python -c \
        'from importlib.metadata import version; print(version("paho-mqtt"))' </dev/null)"
    echo "netem=yalnizca sensorlerin cikis yonu (sensor -> broker)"
    echo "mesaj_sensor_basina=$messages aralik_s=1 bekleme_s=15 tekrar=$repeats retain=kapali"
} > "$out/ortam.txt"

csv="$out/messages.csv"
total=$(( 3 * 2 * repeats ))
n=0
for profile in P0 P1 P2; do
    log="$out/netem-$profile.txt"
    {
        each clear
        echo "--- ping: kural uygulanmadan once"; each ping
        echo "--- uygulanan kural"; each apply "$profile"
        echo "--- ping: kural uygulandiktan sonra"; each ping
    } > "$log"
    for (( repeat = 1; repeat <= repeats; repeat++ )); do
        # QoS kosulari sirayla degisir; zamanla olusan bir degisim tek QoS'a yigilmaz.
        for qos in 0 1; do
            n=$(( n + 1 ))
            echo "[$n/$total] $profile QoS $qos tekrar $repeat"
            if ! ./scripts/mqtt_run.sh "$profile" "$qos" "$repeat" "$messages" "$csv" \
                >> "$out/kosular.log" 2>&1; then
                tail -n 15 "$out/kosular.log" >&2
                mv "$out" "$base/eksik-$batch"
                echo "HATA: kosu tamamlanamadi, olcum gecersiz. Kayitlar: $base/eksik-$batch" >&2
                exit 1
            fi
            tail -n 3 "$out/kosular.log" | grep benzersiz
        done
    done
    {
        echo "--- olcum sonrasi qdisc sayaclari"; each show
        each clear
        echo "--- ping: temizlikten sonra"; each ping
    } >> "$log"
done
echo "Tamam: $n kosu -> $out"
