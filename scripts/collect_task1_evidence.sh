#!/usr/bin/env bash
# Gorev 1 kanit dosyalarini uretir: surum listesi, compose config kontrolu, calisan servis listesi
# Sorumlu: evin_yilmaz
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
mkdir -p evidence

{
    echo "=== Akilli Kampus Agi (Grup 12) - Gorev 1 Ortam ve Arac Surumleri ==="
    echo "Kayit zamani (UTC): $(date -u +"%Y-%m-%dT%H:%M:%SZ")"
    echo
    echo "--- Linux Dagitim ve Cekirdek ---"
    grep -E '^(PRETTY_NAME|VERSION)=' /etc/os-release
    uname -srvm
    echo "CPU sayisi: $(nproc)"
    free -h | head -2
    echo
    echo "--- Ana Makine Docker ve Ag Araclari ---"
    docker --version
    docker compose version
    tc -V
    ip -V
    git --version
    echo
    echo "--- Deney Istemcisi (client1) Icindeki Arac Surumleri ---"
    docker compose exec -T client1 python --version
    docker compose exec -T client1 curl --version | head -1
    docker compose exec -T client1 openssl version
    docker compose exec -T client1 dig -v 2>&1
    docker compose exec -T client1 tcpdump --version 2>&1 | head -2
    docker compose exec -T client1 tc -V
} > evidence/task1_versions.txt

{
    echo "=== Docker Compose Yapilandirma Dogrulamasi ==="
    docker compose config --quiet && echo "DURUM: BASARILI (docker compose config --quiet cikis kodu 0)"
    echo
    docker compose config
} > evidence/task1_compose_config.txt

{
    echo "=== Temiz Kurulumdan Sonra Calisan Servis Listesi ==="
    echo "Komut: ./scripts/up.sh"
    echo
    docker compose ps
} > evidence/task1_running_services.txt

echo "[collect_task1_evidence.sh] Kanitlar uretildi:"
ls -lh evidence/task1_*.txt
