#!/bin/bash

echo "Iniciando infraestructura de correo..."

echo ""
echo "[1/2] Iniciando mail-server..."
cd mail-server || exit 1
docker compose down
docker compose up -d --build

echo ""
echo "[2/2] Iniciando mail-relay..."
cd ../mail-relay || exit 1
docker compose down
docker compose up -d --build

echo ""
echo "Contenedores activos:"
docker ps
