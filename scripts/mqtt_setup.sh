#!/usr/bin/env bash
# Gorev 5: Broker TLS sertifikasini ve MQTT kullanicilarini yerelde olusturur.
# Kullanim: ./scripts/mqtt_setup.sh [--renew-certs]   (up.sh otomatik cagirir)
# Sorumlu: meltem_can
#
# Sunucu ozel anahtari ve parola dosyasi yalnizca g12_mqtt_secrets volume'unda
# durur. Ana makineye yalnizca acik CA sertifikasi (config/certs/mqtt-ca.crt) cikar.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

VOLUME="g12_mqtt_secrets"
CLIENT_IMAGE="akilli-kampus-client:1.0.0"   # openssl icin
CA_OUT="config/certs/mqtt-ca.crt"
RENEW="${1:-}"

fail() { echo "[mqtt_setup] HATA: $*" >&2; exit 1; }

env_value() {
    sed -n "s/^$1=//p" .env | tail -n 1 | tr -d '\r'
}

[[ -f .env ]] || fail ".env yok; once ./scripts/up.sh calistirin veya .env.example dosyasini kopyalayin."

# 1) Kullanicilari oku ve denetle
users=""
for role in SENSOR1 SENSOR2 COLLECTOR; do
    name="$(env_value "MQTT_${role}_USER")"
    pass="$(env_value "MQTT_${role}_PASS")"
    # ACL kullanici adlarina bagli oldugu icin adlar sabittir
    [[ "$name" == "${role,,}" ]] || fail "MQTT_${role}_USER '${role,,}' olmali (aclfile ile ayni)."
    [[ -n "$pass" && "$pass" != CHANGE_ME* ]] || fail "MQTT_${role}_PASS icin .env dosyasina yerel bir parola yazin."
    users+="${name}:${pass}"$'\n'
done

# 2) Volume'u Compose'a olusturt, openssl iceren istemci imajini hazirla
docker compose build client1
docker compose create broker
BROKER_IMAGE="$(docker inspect -f '{{.Config.Image}}' g12-broker)"

# 3) Sertifika: gecerliyse korunur. CA ozel anahtari hicbir yere kaydedilmez.
tls_result="$(docker run --rm -i --network none -e RENEW="$RENEW" \
    -v "$VOLUME:/secrets" "$CLIENT_IMAGE" sh -s <<'TLS'
set -eu
umask 077
S=/secrets
if [ "$RENEW" != "--renew-certs" ] && [ -s "$S/server.key" ] \
    && openssl x509 -in "$S/server.crt" -noout -checkend 604800 >/dev/null 2>&1 \
    && openssl verify -CAfile "$S/ca.crt" "$S/server.crt" >/dev/null 2>&1; then
    echo kept
    exit 0
fi
W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT
cat > "$W/ca.cnf" <<'CNF'
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = Grup 12 MQTT Yerel CA
[ext]
basicConstraints = critical,CA:TRUE,pathlen:0
keyUsage = critical,keyCertSign,cRLSign
subjectKeyIdentifier = hash
CNF
cat > "$W/server.cnf" <<'CNF'
[req]
distinguished_name = dn
prompt = no
[dn]
CN = broker
[ext]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = serverAuth
subjectAltName = DNS:broker
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid
CNF
openssl ecparam -name prime256v1 -genkey -noout -out "$W/ca.key"
openssl req -x509 -new -sha256 -days 365 -key "$W/ca.key" -config "$W/ca.cnf" -out "$W/ca.crt"
openssl ecparam -name prime256v1 -genkey -noout -out "$W/server.key"
openssl req -new -key "$W/server.key" -config "$W/server.cnf" -out "$W/server.csr"
openssl x509 -req -sha256 -days 365 -in "$W/server.csr" -CA "$W/ca.crt" -CAkey "$W/ca.key" \
    -CAcreateserial -extfile "$W/server.cnf" -extensions ext -out "$W/server.crt" 2>/dev/null
openssl verify -CAfile "$W/ca.crt" "$W/server.crt" >/dev/null
cp "$W/ca.crt" "$W/server.crt" "$W/server.key" "$S/"
echo created
TLS
)"
echo "[mqtt_setup] Sunucu sertifikasi: $tls_result"

# 4) Parolalar: stdin ile gider, volume'a yalnizca ozetleri (hash) yazilir
printf '%s' "$users" | docker run --rm -i --network none --entrypoint sh \
    -v "$VOLUME:/secrets" "$BROKER_IMAGE" -c '
set -eu
umask 077
cat > /tmp/passwd
mosquitto_passwd -U /tmp/passwd
cp /tmp/passwd /secrets/passwd
chown -R mosquitto:mosquitto /secrets
chmod 700 /secrets
chmod 600 /secrets/passwd /secrets/server.key
'
echo "[mqtt_setup] Kullanicilar hazir: sensor1, sensor2, collector"

# 5) Acik CA sertifikasini istemciler icin disari cikar
docker run --rm --network none --entrypoint cat \
    -v "$VOLUME:/secrets:ro" "$BROKER_IMAGE" /secrets/ca.crt > "$CA_OUT"
chmod 644 "$CA_OUT"
echo "[mqtt_setup] Acik CA sertifikasi: $CA_OUT"

# 6) Broker zaten calisiyorsa yeni dosyalari yuklet
if [[ "$(docker inspect -f '{{.State.Running}}' g12-broker)" == "true" ]]; then
    if [[ "$tls_result" == "created" ]]; then
        docker compose restart broker
    else
        docker compose kill -s HUP broker
    fi
fi
