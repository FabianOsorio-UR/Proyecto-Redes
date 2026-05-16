#!/bin/bash

echo "======================================"
echo " Iniciando infraestructura de correo"
echo " Relay + Mail Server"
echo "======================================"

BASE_DIR="$(cd "$(dirname "$0")" && pwd)"

RELAY_DIR="$BASE_DIR/mail-relay"
MAIL_SERVER_DIR="$BASE_DIR/mail-server"

echo ""
echo "[1/4] Verificando carpetas..."

if [ ! -d "$RELAY_DIR" ]; then
    echo "Error: no existe la carpeta del relay: $RELAY_DIR"
    exit 1
fi

if [ ! -d "$MAIL_SERVER_DIR" ]; then
    echo "Error: no existe la carpeta del mail server: $MAIL_SERVER_DIR"
    exit 1
fi

echo "Carpetas encontradas correctamente."

echo ""
echo "[2/4] Iniciando mail-server..."

cd "$MAIL_SERVER_DIR" || exit 1

docker compose up -d --build

if [ $? -ne 0 ]; then
    echo "Error iniciando mail-server."
    exit 1
fi

echo "Mail-server iniciado correctamente."

echo ""
echo "[3/4] Iniciando relay..."

cd "$RELAY_DIR" || exit 1

docker compose up -d --build

if [ $? -ne 0 ]; then
    echo "Error iniciando relay."
    exit 1
fi

echo "Relay iniciado correctamente."

echo ""
echo "[4/4] Estado de contenedores..."

docker ps

echo ""
echo "======================================"
echo " Infraestructura iniciada correctamente"
echo "======================================"
