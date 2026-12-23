#!/usr/bin/env bash
set -Eeuo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

compose=(docker compose --project-directory .)
if [[ -n "${COMPOSE_FILE:-}" ]]; then
    compose+=(-f "$COMPOSE_FILE")
fi

portal_url="${PORTAL_URL:-https://portal.g12.test/}"
experiment_id="failover-$(date -u +%Y%m%dT%H%M%SZ)-$$"
output_dir="results/raw/$experiment_id"
client_ca="/tmp/$experiment_id.crt"
local_ca="$(mktemp)"
event_pid=""

cleanup() {
    if [[ -n "$event_pid" ]]; then
        kill "$event_pid" 2>/dev/null || true
        wait "$event_pid" 2>/dev/null || true
        "${compose[@]}" start app1 >/dev/null 2>&1 || true
    fi
    "${compose[@]}" exec -T client1 rm -f "$client_ca" 2>/dev/null || true
    rm -f "$local_ca"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p "$output_dir"

# İstemciye yalnızca Caddy'nin açık CA sertifikasını kopyala.
"${compose[@]}" cp proxy:/data/caddy/pki/authorities/local/root.crt "$local_ca"
chmod 644 "$local_ca"
"${compose[@]}" cp "$local_ca" "client1:$client_ca"

# DNS ve sertifika doğrulaması çalışıyorsa ölçüme başla.
"${compose[@]}" exec -T client1 curl --fail --silent --show-error \
    --cacert "$client_ca" --max-time 1 "$portal_url" >/dev/null

now_ms() {
    date +%s%3N
}

sleep_until() {
    local remaining_ms
    remaining_ms=$(( $1 - $(now_ms) ))
    if (( remaining_ms > 0 )); then
        sleep "$(printf '%d.%03d' "$((remaining_ms / 1000))" "$((remaining_ms % 1000))")"
    fi
}

record_event() {
    local action="$1" elapsed_ms
    elapsed_ms=$(( $(now_ms) - started_ms ))
    printf '%s,%s,%s,requested\n' \
        "$experiment_id" "$repeat" "$elapsed_ms:$action" >> "$events_csv"
    "${compose[@]}" "$action" app1
    elapsed_ms=$(( $(now_ms) - started_ms ))
    printf '%s,%s,%s,completed\n' \
        "$experiment_id" "$repeat" "$elapsed_ms:$action" >> "$events_csv"
}

for repeat in 1 2 3; do
    requests_csv="$output_dir/requests-$repeat.csv"
    events_csv="$output_dir/events-$repeat.csv"
    printf 'experiment_id,repeat,profile,timestamp,second,status_code,http_version,success,timeout,duration_ms,instance_id\n' > "$requests_csv"
    printf 'experiment_id,repeat,elapsed_ms_and_action,state\n' > "$events_csv"

    printf 'Tekrar %s/3 başladı.\n' "$repeat"
    started_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    started_ms="$(now_ms)"

    (
        sleep_until "$((started_ms + 30000))"
        record_event stop
        sleep_until "$((started_ms + 60000))"
        record_event start
    ) &
    event_pid=$!

        "${compose[@]}" exec -T client1 bash -s -- \
        "$experiment_id" "$repeat" "$started_ms" "$client_ca" "$portal_url" \
        >> "$requests_csv" 2>> "$output_dir/curl-$repeat.log" <<'CLIENT_SCRIPT'
experiment_id="$1"
repeat="$2"
started_ms="$3"
client_ca="$4"
portal_url="$5"

for ((second = 0; second < 90; second++)); do
    remaining_ms=$((started_ms + second * 1000 - $(date +%s%3N)))
    if ((remaining_ms > 0)); then
        sleep "$(printf '%d.%03d' "$((remaining_ms / 1000))" "$((remaining_ms % 1000))")"
    fi

    request_started_ms="$(date +%s%3N)"
    timestamp="$(date -u +%Y-%m-%dT%H:%M:%S.%3NZ)"
    curl_exit=0
    response=$(curl --silent --show-error --http1.1 \
        --cacert "$client_ca" --max-time 1 \
        --write-out $'\n%{http_code},%{http_version}' "$portal_url") || curl_exit=$?
    duration_ms=$(( $(date +%s%3N) - request_started_ms ))

    IFS=, read -r status_code http_version <<< "${response##*$'\n'}"
    success=0
    timeout=0
    instance_id=""
    if ((curl_exit == 0)) && [[ "$status_code" == 200 ]]; then
        success=1
        if [[ "$response" =~ instance=(app1|app2) ]]; then
            instance_id="${BASH_REMATCH[1]}"
        fi
    fi
    if ((curl_exit == 28)); then
        timeout=1
    fi

    printf '%s,%s,P0,%s,%s,%s,%s,%s,%s,%s,%s\n' \
        "$experiment_id" "$repeat" "$timestamp" "$second" \
        "${status_code:-000}" "$http_version" "$success" "$timeout" \
        "$duration_ms" "$instance_id"
done
CLIENT_SCRIPT

    sleep_until "$((started_ms + 90000))"
    wait "$event_pid"
    event_pid=""
    "${compose[@]}" logs --no-color --timestamps --since "$started_at" proxy \
        > "$output_dir/proxy-$repeat.log"
done

printf 'Sonuçlar: %s\n' "$output_dir"