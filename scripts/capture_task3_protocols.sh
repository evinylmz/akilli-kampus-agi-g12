#!/usr/bin/env bash
# Gorev 3: Docker Yerlesik DNS Cozumlemesi ve ARP / DNS / TCP / TLS PCAP Yakalama Betigi
# Sorumlu: evin_yilmaz
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
mkdir -p evidence

if [[ ! -s config/certs/caddy-ca.crt ]]; then
    docker compose exec -T proxy cat /data/caddy/pki/authorities/local/root.crt > config/certs/caddy-ca.crt
fi

echo "[1/3] Docker yerlesik DNS (127.0.0.11) uzerinden portal.g12.test cozumlemesi ve DNS PCAP kaydi..."
rm -f evidence/task3_dns_query.pcap evidence/task3_arp_tcp_tls.pcap
docker compose exec -T client1 bash -c '
    rm -f /tmp/task3_dns_query.pcap
    tcpdump --immediate-mode -Z root -i any -nn -U -w /tmp/task3_dns_query.pcap "host 127.0.0.11" 2>/tmp/tcpdump_dns.log &
    TPID=$!
    sleep 1
    dig portal.g12.test +noall +answer +comments >/tmp/dig_out.txt
    sleep 1
    kill -INT "$TPID" 2>/dev/null || true
    wait "$TPID" 2>/dev/null || true
'
docker compose exec -T client1 cat /tmp/task3_dns_query.pcap > evidence/task3_dns_query.pcap

echo "[2/3] users aginda ARP + TCP 3-lu el sikisma + TLS el sikisma PCAP kaydi..."
docker compose exec -T client1 bash -c '
    rm -f /tmp/task3_arp_tcp_tls.pcap
    ip neigh flush 10.77.10.10 || true
    tcpdump --immediate-mode -Z root -i eth0 -nn -U -w /tmp/task3_arp_tcp_tls.pcap "arp or (tcp port 443 and host 10.77.10.10)" 2>/tmp/tcpdump_tls.log &
    TPID=$!
    sleep 1
    curl -sS --http1.1 --cacert /etc/kampus-certs/caddy-ca.crt https://portal.g12.test/health >/tmp/https_out.txt
    sleep 1
    kill -INT "$TPID" 2>/dev/null || true
    wait "$TPID" 2>/dev/null || true
'
docker compose exec -T client1 cat /tmp/task3_arp_tcp_tls.pcap > evidence/task3_arp_tcp_tls.pcap

echo "[3/3] DNS karsilastirmasi ve paket numarali PCAP ozeti olusturuluyor..."
{
    echo "=== Akilli Kampus Agi (Grup 12) - Gorev 3 DNS ve Protokol Incelemesi Kaniti ==="
    echo "Kayit zamani (UTC): $(date -u +"%Y-%m-%dT%H:%M:%SZ")"
    echo
    echo "--- 1. client1 /etc/resolv.conf (Docker Yerlesik DNS Yapilandirmasi) ---"
    docker compose exec -T client1 cat /etc/resolv.conf
    echo
    echo "--- 2. dig portal.g12.test Cozumleme Ciktisi ---"
    docker compose exec -T client1 dig portal.g12.test
    echo
    echo "--- 3. DNS Yaniti ile Gercek proxy Konteyner Adresinin Karsilastirilmasi ---"
    dns_ip="$(docker compose exec -T client1 dig +short portal.g12.test | tail -n1 | tr -d '\r')"
    actual_ip="$(docker inspect -f '{{(index .NetworkSettings.Networks "g12_users").IPAddress}}' g12-proxy)"
    echo "  dig portal.g12.test yaniti          : $dns_ip"
    echo "  docker inspect g12-proxy (g12_users): $actual_ip"
    [[ "$dns_ip" == "$actual_ip" ]] || { echo "HATA: DNS yaniti ile gercek IP eslesmiyor!"; exit 1; }
    echo "  [DOGRULANDI] DNS yaniti ($dns_ip) gercek konteyner IP adresi ($actual_ip) ile birebir aynidir."
    echo
    echo "--- 4. PCAP 1: task3_dns_query.pcap (Paket Numarali Dokum - any/lo arayuzu, 127.0.0.11) ---"
    docker compose exec -T client1 tcpdump -nn -# -tt -r /tmp/task3_dns_query.pcap
    echo
    echo "--- 5. PCAP 2: task3_arp_tcp_tls.pcap (Paket Numarali Dokum - eth0 arayuzu: ARP + TCP + TLS) ---"
    docker compose exec -T client1 tcpdump -nn -# -tt -r /tmp/task3_arp_tcp_tls.pcap
    echo
    echo "--- 6. PCAP 2 Katman ve TLS Kayit (Record Layer) Ayristirmasi ---"
    docker compose exec -T client1 python - << 'PYEOF'
import socket, struct

pcap_path = "/tmp/task3_arp_tcp_tls.pcap"
with open(pcap_path, "rb") as f:
    ghdr = f.read(24)
    magic = struct.unpack("<I", ghdr[:4])[0]
    endian = "<" if magic in (0xA1B2C3D4, 0xA1B23C4D) else ">"
    pkt_no = 0
    while True:
        phdr = f.read(16)
        if len(phdr) < 16:
            break
        pkt_no += 1
        _, _, incl_len, _ = struct.unpack(endian + "IIII", phdr)
        raw = f.read(incl_len)
        if len(raw) < 14:
            continue
        eth_type = struct.unpack("!H", raw[12:14])[0]
        if eth_type == 0x0806 and len(raw) >= 42:
            op = struct.unpack("!H", raw[20:22])[0]
            spa = socket.inet_ntoa(raw[28:32])
            tpa = socket.inet_ntoa(raw[38:42])
            if op == 1:
                print(f"  Paket #{pkt_no:02d}: [L2 ARP Request] Who has {tpa}? Tell {spa}")
            else:
                sha = ":".join(f"{b:02x}" for b in raw[22:28])
                print(f"  Paket #{pkt_no:02d}: [L2 ARP Reply]   {spa} is at {sha}")
        elif eth_type == 0x0800 and len(raw) >= 34:
            ihl = (raw[14] & 0x0F) * 4
            proto = raw[23]
            src_ip = socket.inet_ntoa(raw[26:30])
            dst_ip = socket.inet_ntoa(raw[30:34])
            if proto != 6 or len(raw) < 14 + ihl + 20:
                continue
            tcp_start = 14 + ihl
            src_port, dst_port, seq, ack, off_flags = struct.unpack("!HHIIH", raw[tcp_start:tcp_start + 14])
            data_off = ((off_flags >> 12) & 0x0F) * 4
            flags = off_flags & 0x3F
            f_names = [name for bit, name in [(0x02, "SYN"), (0x10, "ACK"), (0x08, "PSH"), (0x01, "FIN"), (0x04, "RST")] if flags & bit]
            payload = raw[tcp_start + data_off:]
            tls_info = ""
            if len(payload) >= 5 and payload[0] in (20, 21, 22, 23):
                ct_map = {20: "TLS ChangeCipherSpec", 21: "TLS Alert", 22: "TLS Handshake", 23: "TLS ApplicationData"}
                recs = []
                idx = 0
                while idx + 5 <= len(payload) and payload[idx] in ct_map:
                    ct = payload[idx]
                    rlen = struct.unpack("!H", payload[idx + 3:idx + 5])[0]
                    detail = ct_map[ct]
                    if ct == 22 and idx + 6 <= len(payload):
                        hs_type = payload[idx + 5]
                        if hs_type == 1:
                            detail = "TLS Handshake: ClientHello"
                            if b"portal.g12.test" in payload[idx:idx + 5 + rlen]:
                                detail += " (SNI=portal.g12.test)"
                        elif hs_type == 2:
                            detail = "TLS Handshake: ServerHello"
                    recs.append(detail)
                    idx += 5 + rlen
                if recs:
                    tls_info = " -> " + " + ".join(recs)
            print(f"  Paket #{pkt_no:02d}: [L4 TCP {'+'.join(f_names)}] {src_ip}:{src_port} -> {dst_ip}:{dst_port} (len={len(payload)}B){tls_info}")
PYEOF
} | tee evidence/task3_dns_and_pcap_summary.txt

echo
echo "[capture_task3_protocols.sh] Gorev 3 PCAP ve analiz ciktilari hazir:"
ls -lh evidence/task3_*
