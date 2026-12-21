#!/usr/bin/env bash
# Akilli Kampus Agi (Grup 12) - Durdurma ve Temizleme Betigi
# Kullanim: ./scripts/down.sh [--clean]
# Sorumlu: evin_yilmaz (Gorev 1)
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

evin_yilmaz_stop_stack() {
    local mode="${1:-stop}"
    if [[ "$mode" == "--clean" ]]; then
        echo "[down.sh] Tum konteynerler, aglar, volume'lar ve yerel sertifikalar temizleniyor..."
        docker compose down -v --remove-orphans
        rm -f config/certs/*.crt
    else
        echo "[down.sh] Servisler ve aglar durduruluyor..."
        docker compose down --remove-orphans
    fi
}

evin_yilmaz_stop_stack "${1:-stop}"
