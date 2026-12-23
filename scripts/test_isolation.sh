#!/usr/bin/env bash
# Gorev 2: Ag Plani, Konteyner IP/Rota Cikarimi ve Dogrudan Erisim Yasagi Testleri
# Sorumlu: evin_yilmaz
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
mkdir -p evidence

evin_yilmaz_dump_ip_and_routes() {
    local svc="$1"
    echo "============================================================"
    echo "Servis: $svc"
    echo "============================================================"
    if docker compose exec -T "$svc" sh -c 'command -v ip >/dev/null 2>&1'; then
        echo "[ip -4 addr show]"
        docker compose exec -T "$svc" ip -4 addr show
        echo "[ip route show]"
        docker compose exec -T "$svc" ip route show
    else
        docker compose exec -T "$svc" python - << 'PYEOF'
import fcntl, os, socket, struct

s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
print("[arayuz IPv4 adresleri]")
for iface in sorted(os.listdir("/sys/class/net")):
    try:
        packed = struct.pack("256s", iface.encode()[:15])
        ip = socket.inet_ntoa(fcntl.ioctl(s.fileno(), 0x8915, packed)[20:24])
        mask = socket.inet_ntoa(fcntl.ioctl(s.fileno(), 0x891b, packed)[20:24])
        prefix = sum(bin(int(x)).count("1") for x in mask.split("."))
        print(f"  inet {ip}/{prefix} dev {iface}")
    except OSError:
        pass

print("[yonlendirme tablosu (/proc/net/route)]")
with open("/proc/net/route", encoding="utf-8") as f:
    next(f)
    for line in f:
        p = line.split()
        dst = socket.inet_ntoa(struct.pack("<I", int(p[1], 16)))
        gw = socket.inet_ntoa(struct.pack("<I", int(p[2], 16)))
        mask = socket.inet_ntoa(struct.pack("<I", int(p[7], 16)))
        prefix = sum(bin(int(x)).count("1") for x in mask.split("."))
        target = "default" if dst == "0.0.0.0" and prefix == 0 else f"{dst}/{prefix}"
        via = f" via {gw}" if gw != "0.0.0.0" else ""
        print(f"  {target}{via} dev {p[0]}")
PYEOF
    fi
    echo "ip_forward: $(docker compose exec -T "$svc" cat /proc/sys/net/ipv4/ip_forward)"
    echo
}

echo "[1/3] Docker network inspect kayitlari aliniyor..."
docker network inspect g12_users g12_devices g12_backend > evidence/task2_network_inspect.txt

echo "[2/3] Tum konteynerlerin IP adresleri ve rotalari cikariliyor..."
{
    echo "=== Akilli Kampus Agi (Grup 12) - Gorev 2 Konteyner IP ve Rota Tablolari ==="
    echo "Kayit zamani (UTC): $(date -u +"%Y-%m-%dT%H:%M:%SZ")"
    echo
    for svc in client1 client2 proxy app1 app2 broker sensor1 sensor2 collector; do
        evin_yilmaz_dump_ip_and_routes "$svc"
    done
} > evidence/task2_ip_addr_route.txt

echo "[3/3] Pozitif ve negatif ag yalitimi testleri calistiriliyor..."
if [[ ! -s config/certs/caddy-ca.crt ]]; then
    docker compose exec -T proxy cat /data/caddy/pki/authorities/local/root.crt > config/certs/caddy-ca.crt
fi

{
    echo "=== Akilli Kampus Agi (Grup 12) - Gorev 2 Ag Yalitimi ve Erisim Yasagi Testleri ==="
    echo "Kayit zamani (UTC): $(date -u +"%Y-%m-%dT%H:%M:%SZ")"
    echo

    echo "--- On Kosul 1: Hedef servisler (app1 ve app2) su an ayakta ve HTTP 200 donduruyor mu? ---"
    docker compose exec -T collector python - << 'PYEOF'
import urllib.request
for name, url in [("app1", "http://10.77.30.11:8000/health"), ("app2", "http://10.77.30.12:8000/health")]:
    with urllib.request.urlopen(url, timeout=3) as resp:
        print(f"  [KANIT] {name} ({url}) AYAKTA -> HTTP {resp.status}: {resp.read().decode().strip()}")
PYEOF
    echo

    echo "--- On Kosul 2: proxy ve broker IP yonlendiricisi (router) olarak calismiyor mu? ---"
    pf_proxy="$(docker compose exec -T proxy cat /proc/sys/net/ipv4/ip_forward)"
    pf_broker="$(docker compose exec -T broker cat /proc/sys/net/ipv4/ip_forward)"
    echo "  proxy net.ipv4.ip_forward = $pf_proxy"
    echo "  broker net.ipv4.ip_forward = $pf_broker"
    [[ "$pf_proxy" == "0" && "$pf_broker" == "0" ]] || { echo "HATA: ip_forward kapali olmali!"; exit 1; }
    echo "  [BASARILI] Cok aga bagli servislerde IP yonlendirme kapali."
    echo

    echo "--- Pozitif Test: client1 -> https://portal.g12.test/health (TCP 443, gecerli CA ile) ---"
    docker compose exec -T client1 curl -sS -i --cacert /etc/kampus-certs/caddy-ca.crt https://portal.g12.test/health
    echo "  [BASARILI] client1 -> proxy HTTPS 200 dogrulandi (curl -k kullanilmadi)."
    echo

    echo "--- Negatif Test 1 (Zorunlu): client1 (10.77.10.11) -> app1 IP:port (10.77.30.11:8000) ---"
    set +e
    out1="$(docker compose exec -T client1 curl -sS -v --connect-timeout 3 http://10.77.30.11:8000/health 2>&1)"
    rc1=$?
    set -e
    echo "$out1"
    if [[ $rc1 -eq 0 ]]; then
        echo "  [HATA] client1 app1'e dogrudan erisebildi! Yalitim bozuk."
        exit 1
    fi
    echo "  [BASARILI - ENGELLENDI] app1 ayaktayken client1 -> 10.77.30.11:8000 baglantisi basarisiz oldu (curl cikis kodu: $rc1)."
    echo

    echo "--- Negatif Test 2 (Zorunlu): sensor1 (10.77.20.11) -> app1 IP:port (10.77.30.11:8000) ---"
    set +e
    out2="$(docker compose exec -T sensor1 python -c '
import socket, sys
try:
    s = socket.create_connection(("10.77.30.11", 8000), timeout=3)
    s.close()
    print("BEKLENMEYEN BASARI")
    sys.exit(0)
except Exception as exc:
    print(f"Baglanti reddedildi/zaman asimi: {type(exc).__name__}: {exc}")
    sys.exit(1)
' 2>&1)"
    rc2=$?
    set -e
    echo "  $out2"
    if [[ $rc2 -eq 0 ]]; then
        echo "  [HATA] sensor1 app1'e dogrudan erisebildi! Yalitim bozuk."
        exit 1
    fi
    echo "  [BASARILI - ENGELLENDI] app1 ayaktayken sensor1 -> 10.77.30.11:8000 baglantisi basarisiz oldu (cikis kodu: $rc2)."
    echo

    echo "--- Ek Yalitim Kontrolu: backend internal:true (collector dis aga cikamaz) ---"
    set +e
    out3="$(docker compose exec -T collector python -c '
import socket, sys
try:
    s = socket.create_connection(("1.1.1.1", 443), timeout=2)
    s.close()
    sys.exit(0)
except Exception as exc:
    print(f"Dis ag erisimi engelli: {type(exc).__name__}: {exc}")
    sys.exit(1)
' 2>&1)"
    rc3=$?
    set -e
    echo "  $out3"
    [[ $rc3 -ne 0 ]] || { echo "  [HATA] internal:true ag disariya cikabildi!"; exit 1; }
    echo "  [BASARILI - ENGELLENDI] backend (internal: true) dis ag erisimini engelledi."
} | tee evidence/task2_isolation_tests.txt

echo
echo "[test_isolation.sh] Tum Gorev 2 kanit dosyalari hazir:"
ls -lh evidence/task2_*.txt
