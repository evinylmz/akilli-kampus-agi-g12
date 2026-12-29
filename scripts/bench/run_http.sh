#!/usr/bin/env bash
# Gorev 6-7: HTTP olcumu. 3 profil x 3 tekrar x (10 isinma + 100 istek).
# Kullanim: ./scripts/bench/run_http.sh          gercek olcum -> results/raw/
#           ./scripts/bench/run_http.sh --trial  kisa deneme  -> results/trial/ (git disi)
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

svc=client1
warmup=10
requests=100
base=results/raw
prefix=http
case "${1:-}" in
    "")
        if ! git cat-file -e HEAD:docs/hipotezler.md 2>/dev/null; then
            echo "HATA: Once iki hipotez docs/hipotezler.md dosyasina yazilip commit edilmeli." >&2
            echo "Denemek icin: $0 --trial" >&2
            exit 1
        fi
        ;;
    --trial) warmup=2; requests=10; base=results/trial; prefix=trial-http ;;
    *) sed -n '3,4p' "${BASH_SOURCE[0]}" >&2; exit 2 ;;
esac

netem=./scripts/netem/netem.sh
"$netem" clear "$svc"
trap '"$netem" clear "$svc" >/dev/null || echo "UYARI: netem kurali temizlenemedi" >&2' EXIT

# Olcumden once DNS, sertifika ve iki uygulamanin calistigini dogrula.
docker compose exec -T "$svc" curl -fsS --max-time 5 --cacert /etc/kampus-certs/caddy-ca.crt \
    https://portal.g12.test/health </dev/null >/dev/null

experiment_id="$prefix-$(date -u +%Y%m%dT%H%M%SZ)"
out="$base/$experiment_id"
mkdir -p "$out"
{
    echo "experiment_id=$experiment_id"
    echo "git_commit=$(git rev-parse HEAD)"
    echo "git_uncommitted_files=$(git status --porcelain --untracked-files=no | wc -l)"
    echo "kernel=$(uname -r)"
    echo "docker=$(docker version --format '{{.Server.Version}}')"
    echo "curl=$(docker compose exec -T "$svc" curl --version </dev/null | sed -n '1s/ (.*//p')"
    echo "http=HTTP/1.1 baglanti=her istekte yeni (sure DNS+TCP+TLS dahil)"
    echo "isinma=$warmup istek=$requests aralik_s=0.2 zaman_asimi_s=5 tekrar=3"
} > "$out/ortam.txt"

csv="$out/requests.csv"
echo "experiment_id,repeat,profile,timestamp,status_code,http_version,success,timeout,duration_ms,instance_id" > "$csv"

for profile in P0 P1 P2; do
    log="$out/netem-$profile.txt"
    {
        "$netem" clear "$svc"
        echo "--- ping: kural uygulanmadan once"; "$netem" ping "$svc"
        echo "--- uygulanan kural"; "$netem" apply "$profile" "$svc"
        echo "--- ping: kural uygulandiktan sonra"; "$netem" ping "$svc"
    } > "$log"
    for repeat in 1 2 3; do
        echo "[$profile] tekrar $repeat/3"
        docker compose exec -T "$svc" python - \
            --experiment-id "$experiment_id" --repeat "$repeat" --profile "$profile" \
            --warmup "$warmup" --requests "$requests" \
            < scripts/bench/http_bench.py >> "$csv" 2>> "$out/curl-hatalari.log"
    done
    {
        echo "--- olcum sonrasi qdisc sayaclari"; "$netem" show "$svc"
        "$netem" clear "$svc"
        echo "--- ping: temizlikten sonra"; "$netem" ping "$svc"
    } >> "$log"
done

rows=$(( $(wc -l < "$csv") - 1 ))
expected=$(( 9 * requests ))
[[ "$rows" -eq "$expected" ]] || { echo "HATA: $expected satir beklenirken $rows yazildi" >&2; exit 1; }
echo "Tamam: $rows istek -> $out"
