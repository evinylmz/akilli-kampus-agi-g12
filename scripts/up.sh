#!/usr/bin/env bash
# Akilli Kampus Agi (Grup 12) - Tek Komutla Baslatma Betigi
# Sorumlu: evin_yilmaz (Gorev 1)
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

evin_yilmaz_prepare_env() {
    if [[ ! -f .env ]]; then
        cp .env.example .env
        if command -v openssl >/dev/null 2>&1; then
            sed -i "s/CHANGE_ME_LOCAL_SENSOR1/$(openssl rand -hex 12)/" .env
            sed -i "s/CHANGE_ME_LOCAL_SENSOR2/$(openssl rand -hex 12)/" .env
            sed -i "s/CHANGE_ME_LOCAL_COLLECTOR/$(openssl rand -hex 12)/" .env
        fi
        echo "[up.sh] .env dosyasi .env.example uzerinden yerel parolalarla olusturuldu."
    fi
}

evin_yilmaz_export_public_ca() {
    local ca_src="/data/caddy/pki/authorities/local/root.crt"
    local ca_dst="config/certs/caddy-ca.crt"
    echo "[up.sh] Caddy yerel CA acik sertifikasi bekleniyor (ozel anahtar disari cikarilmaz)..."
    for _ in {1..15}; do
        if docker compose exec -T proxy test -f "$ca_src" 2>/dev/null; then
            docker compose exec -T proxy cat "$ca_src" > "$ca_dst"
            chmod 644 "$ca_dst"
            echo "[up.sh] Acik CA sertifikasi hazir: $ca_dst"
            return 0
        fi
        sleep 1
    done
    echo "[up.sh] UYARI: CA sertifikasi henuz olusmadi; ilk HTTPS isteginden sonra tekrar deneyin." >&2
}

evin_yilmaz_prepare_env

echo "[up.sh] Compose yapilandirmasi dogrulaniyor..."
docker compose config --quiet

echo "[up.sh] MQTT sertifikasi ve kullanicilari hazirlaniyor..."
./scripts/mqtt_setup.sh

echo "[up.sh] Servisler baslatiliyor (ilk calistirmada imaj indirme internet gerektirebilir)..."
docker compose up -d --build

evin_yilmaz_export_public_ca

echo "[up.sh] Calisan servis durumu:"
docker compose ps
