#!/bin/bash

echo "Deteniendo infraestructura de correo..."

echo ""
echo "[1/2] Deteniendo mail-relay..."
cd mail-relay || exit 1
docker compose down

echo ""
echo "[2/2] Deteniendo mail-server..."
cd ../mail-server || exit 1
docker compose down

echo ""
echo "Infraestructura de correo detenida."
