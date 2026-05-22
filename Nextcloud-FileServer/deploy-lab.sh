#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="$SCRIPT_DIR/.runtime"
CERT_DIR="$STATE_DIR/certs"
CERT_FILE="$CERT_DIR/nextcloud.crt"
KEY_FILE="$CERT_DIR/nextcloud.key"
LAB_CA_FILE="$SCRIPT_DIR/../web server/certs/lab-ca.crt"

die() {
    echo "ERROR: $*" >&2
    exit 1
}

command -v docker >/dev/null 2>&1 || die "No se encontro docker."
docker compose version >/dev/null 2>&1 || die "Docker Compose v2 no esta disponible."
command -v openssl >/dev/null 2>&1 || die "No se encontro openssl."
[ -f "$SCRIPT_DIR/.env" ] || die "Falta $SCRIPT_DIR/.env."

set -a
# shellcheck source=/dev/null
source "$SCRIPT_DIR/.env"
set +a

mkdir -p "$STATE_DIR"/{data,config,db,certs,nginx,logs}
cp "$SCRIPT_DIR/nginx/nextcloud.conf" "$STATE_DIR/nginx/nextcloud.conf"
chmod 0777 "$STATE_DIR"/data "$STATE_DIR"/config "$STATE_DIR"/db "$STATE_DIR"/logs

if [ -s "$LAB_CA_FILE" ] && command -v mkcert >/dev/null 2>&1; then
    mkcert \
        -cert-file "$CERT_FILE" \
        -key-file "$KEY_FILE" \
        $NEXTCLOUD_TRUSTED_DOMAINS >/dev/null
    chmod 0600 "$KEY_FILE"
elif [ ! -s "$CERT_FILE" ] || [ ! -s "$KEY_FILE" ]; then
    CERT_CN=""
    SAN=""
    for domain in $NEXTCLOUD_TRUSTED_DOMAINS; do
        if [[ $domain =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            [ -n "$CERT_CN" ] || CERT_CN="$domain"
            SAN="${SAN:+$SAN,}IP:$domain"
        else
            [ -n "$CERT_CN" ] || CERT_CN="$domain"
            SAN="${SAN:+$SAN,}DNS:$domain"
        fi
    done

    openssl req -x509 -nodes -days 3650 -newkey rsa:4096 \
        -keyout "$KEY_FILE" \
        -out "$CERT_FILE" \
        -subj "/CN=${CERT_CN:-nextcloud}" \
        -addext "subjectAltName=${SAN:-DNS:misarchivos.com}" \
        >/dev/null 2>&1
    chmod 0600 "$KEY_FILE"
    echo "ADVERTENCIA: mkcert o la CA del laboratorio no estan disponibles; Nextcloud usa certificado autofirmado." >&2
fi

export NEXTCLOUD_STATE_ROOT="$STATE_DIR"
cd "$SCRIPT_DIR"

# Limpiar contenedores/redes huerfanos de deploys anteriores (idempotente)
docker compose down --remove-orphans 2>/dev/null || true
# Forzar eliminacion por nombre en caso de que vengan de otro proyecto compose
for c in nextcloud_db nextcloud_app nextcloud_proxy; do
    docker rm -f "$c" 2>/dev/null || true
done

docker compose up --build -d
bash "$SCRIPT_DIR/configure-ldap.sh" "$SCRIPT_DIR"
bash "$SCRIPT_DIR/setup-folders.sh" "$SCRIPT_DIR"

echo "Nextcloud del laboratorio desplegado en la DMZ privada."
echo "Las PCs deben entrar por https://misarchivos.com via web-proxy."
