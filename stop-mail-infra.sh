#!/bin/bash

echo "======================================"
echo " Deteniendo infraestructura de correo"
echo "======================================"

BASE_DIR="$(cd "$(dirname "$0")" && pwd)"

RELAY_DIR="$BASE_DIR/mail-relay"
MAIL_SERVER_DIR="$BASE_DIR/mail-server"

echo ""
echo "[1/2] Deteniendo relay..."

cd "$RELAY_DIR" || exit 1
docker compose down

echo ""
echo "[2/2] Deteniendo mail-server..."

cd "$MAIL_SERVER_DIR" || exit 1
docker compose down

echo ""
echo "Infraestructura detenida correctamente."
