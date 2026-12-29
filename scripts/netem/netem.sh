#!/usr/bin/env bash
# Gorev 7: tc netem profillerini tek bir konteynerin cikis arayuzune uygular.
# Kullanim: ./scripts/netem/netem.sh apply <P0|P1|P2> <servis>
#           ./scripts/netem/netem.sh clear <servis>
#           ./scripts/netem/netem.sh show  <servis>
#           ./scripts/netem/netem.sh ping  <servis>
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

usage() { sed -n '3,6p' "${BASH_SOURCE[0]}" >&2; exit 2; }

# Olculen trafigin gittigi hedef; cikis arayuzu bu hedefe giden rotadan bulunur.
target_for() {
    case "$1" in
        client1) echo "${IP_PROXY_USERS:-10.77.10.10}" ;;
        sensor1|sensor2) echo "${IP_BROKER_DEVICES:-10.77.20.10}" ;;
        *) echo "HATA: netem yalnizca client1, sensor1 ve sensor2 icin kullanilir: $1" >&2; return 1 ;;
    esac
}

in_svc() { local svc="$1"; shift; docker compose exec -T "$svc" "$@" </dev/null; }

egress_dev() {
    local dev
    dev="$(in_svc "$1" ip -o route get "$2" | sed -n 's/.* dev \([^ ]*\).*/\1/p')"
    [[ -n "$dev" ]] || { echo "HATA: $1 icin cikis arayuzu bulunamadi" >&2; return 1; }
    echo "$dev"
}

clear_rules() {
    # Kural yoksa "tc qdisc del" hata verir; asil denetim alttaki kontroldur.
    in_svc "$1" tc qdisc del dev "$2" root >/dev/null 2>&1 || true
    if in_svc "$1" tc qdisc show dev "$2" | grep -q netem; then
        echo "HATA: $1/$2 uzerindeki netem kurali silinemedi" >&2
        return 1
    fi
}

action="${1:-}"
case "$action" in
    apply) [[ $# -eq 3 ]] || usage; profile="$2"; svc="$3" ;;
    clear|show|ping) [[ $# -eq 2 ]] || usage; profile=""; svc="$2" ;;
    *) usage ;;
esac

target="$(target_for "$svc")"
if ! in_svc "$svc" sh -c 'command -v tc && command -v ip' >/dev/null; then
    echo "HATA: $svc ayakta degil veya imajinda iproute2 (tc, ip) yok" >&2
    exit 1
fi
dev="$(egress_dev "$svc" "$target")"

case "$action" in
    apply)
        case "$profile" in
            P0) rule=() ;;
            P1) rule=(delay 50ms) ;;
            P2) rule=(delay 50ms loss 1%) ;;
            *) usage ;;
        esac
        clear_rules "$svc" "$dev"
        if [[ ${#rule[@]} -gt 0 ]]; then
            in_svc "$svc" tc qdisc add dev "$dev" root netem "${rule[@]}"
        fi
        echo "profil=$profile servis=$svc arayuz=$dev"
        in_svc "$svc" tc qdisc show dev "$dev"
        ;;
    clear) clear_rules "$svc" "$dev"; echo "temizlendi servis=$svc arayuz=$dev" ;;
    show) in_svc "$svc" tc -s qdisc show dev "$dev" ;;
    # %1 kayipta ping paketi de dusebilir; bu bir hata degildir.
    ping) in_svc "$svc" ping -c 5 -i 0.2 -W 2 "$target" || true ;;
esac
