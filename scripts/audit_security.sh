#!/usr/bin/env bash
# Gorev 2, 7 ve Final Kabul Kontrolu: En Az Yetki (NET_ADMIN), Port Ifsasi ve Anahtar Sizintisi Denetimi
# Sorumlu: evin_yilmaz
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
mkdir -p evidence

evin_yilmaz_audit_security() {
    echo "=== Akilli Kampus Agi (Grup 12) - Konteyner Guvenlik ve En Az Yetki Denetimi ==="
    echo "Kayit zamani (UTC): $(date -u +"%Y-%m-%dT%H:%M:%SZ")"
    echo

    echo "--- 1. Ag Uyelikleri ve Ortak Varsayilan Ag Kontrolu ---"
    for c in g12-client1 g12-client2 g12-proxy g12-app1 g12-app2 g12-broker g12-sensor1 g12-sensor2 g12-collector; do
        nets="$(docker inspect -f '{{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}' "$c" | xargs)"
        echo "  $c -> [$nets]"
        if [[ "$nets" == *"default"* ]]; then
            echo "  [HATA] $c varsayilan (default) ortak aga bagli!"
            exit 1
        fi
    done
    internal_flag="$(docker network inspect -f '{{.Internal}}' g12_backend)"
    echo "  g12_backend Internal bayragi: $internal_flag"
    [[ "$internal_flag" == "true" ]] || { echo "  [HATA] g12_backend internal:true olmali!"; exit 1; }
    echo "  [DOGRULANDI] Ortak default ag yok ve g12_backend internal:true durumunda."
    echo

    echo "--- 2. Ana Makine Port Ifsa Kontrolu (app1, app2, broker disari acilmamali) ---"
    for c in g12-app1 g12-app2 g12-broker g12-sensor1 g12-sensor2 g12-collector g12-client1 g12-client2; do
        bindings="$(docker inspect -f '{{range $p, $conf := .NetworkSettings.Ports}}{{if $conf}}{{$p}}->{{(index $conf 0).HostIp}}:{{(index $conf 0).HostPort}} {{end}}{{end}}' "$c" | xargs)"
        echo "  $c host port eslemesi: ${bindings:-YOK}"
        if [[ -n "$bindings" ]]; then
            echo "  [HATA] $c ana makineye port acmamalidir!"
            exit 1
        fi
    done
    proxy_bind="$(docker inspect -f '{{range $p, $conf := .NetworkSettings.Ports}}{{if $conf}}{{$p}}->{{(index $conf 0).HostIp}}:{{(index $conf 0).HostPort}} {{end}}{{end}}' g12-proxy | xargs)"
    echo "  g12-proxy host port eslemesi: $proxy_bind"
    if [[ "$proxy_bind" != *"127.0.0.1:"* || "$proxy_bind" == *"0.0.0.0:"* ]]; then
        echo "  [HATA] proxy yalniz 127.0.0.1 uzerinden eslenmelidir!"
        exit 1
    fi
    echo "  [DOGRULANDI] Uygulamalar ve broker disari kapali; proxy yalnizca 127.0.0.1'e bagli."
    echo

    echo "--- 3. Ag Yonetim Yetkisi (NET_ADMIN) En Az Yetki Denetimi ---"
    for c in g12-client1 g12-sensor1 g12-sensor2; do
        caps="$(docker inspect -f '{{.HostConfig.CapAdd}}' "$c")"
        echo "  [DENEY BILESENI] $c CapAdd: $caps"
        [[ "$caps" == *"NET_ADMIN"* ]] || { echo "  [HATA] $c icin NET_ADMIN eksik!"; exit 1; }
    done
    for c in g12-client2 g12-proxy g12-app1 g12-app2 g12-broker g12-collector; do
        caps="$(docker inspect -f '{{.HostConfig.CapAdd}}' "$c")"
        echo "  [STANDART SERVIS] $c CapAdd: $caps"
        if [[ "$caps" == *"NET_ADMIN"* ]]; then
            echo "  [HATA] $c gereksiz NET_ADMIN yetkisine sahip!"
            exit 1
        fi
    done
    echo "  [DOGRULANDI] NET_ADMIN yalnizca tc netem uygulayacak deney bilesenlerine verilmistir."
    echo

    echo "--- 4. Istemcilerde CA Ozel Anahtar Sizintisi Kontrolu ---"
    for svc in client1 client2; do
        leaked="$(docker compose exec -T "$svc" sh -c 'find /etc/kampus-certs -type f \( -name "*.key" -o -name "*priv*" \) 2>/dev/null' || true)"
        certs="$(docker compose exec -T "$svc" sh -c 'ls -1 /etc/kampus-certs 2>/dev/null' | tr '\n' ' ')"
        echo "  $svc /etc/kampus-certs icerigi: [${certs% }]"
        if [[ -n "$leaked" ]]; then
            echo "  [HATA] $svc icinde ozel anahtar tespit edildi: $leaked"
            exit 1
        fi
    done
    echo "  [DOGRULANDI] Istemcilere yalnizca acik CA sertifikasi verilmis, CA ozel anahtari kopyalanmamistir."
}

evin_yilmaz_audit_security | tee evidence/task2_security_audit.txt
echo
echo "[audit_security.sh] Guvenlik denetim kaniti kaydedildi: evidence/task2_security_audit.txt"
