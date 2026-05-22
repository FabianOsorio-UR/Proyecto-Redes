#!/bin/bash

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${BLUE}==========================================================${NC}"
echo -e "${BLUE}        DETENIENDO LABORATORIO DE REDES                  ${NC}"
echo -e "${BLUE}==========================================================${NC}"

# 1. Detener PCs
echo -e "${YELLOW}[1/4] Deteniendo PC1 y PC2...${NC}"
docker rm -f PC1 PC2 2>/dev/null || true

# 2. Detener Mail Relay
echo -e "${YELLOW}[2/4] Deteniendo Mail Relay...${NC}"
if [ -f "mail-relay/docker-compose.yml" ]; then
    cd mail-relay
    docker compose down
    cd ..
else
    echo -e "${RED}Advertencia: no se encontró mail-relay/docker-compose.yml${NC}"
fi

# 3. Detener Mail Server
echo -e "${YELLOW}[3/4] Deteniendo Mail Server...${NC}"
if [ -f "mail-server/docker-compose.yml" ]; then
    cd mail-server
    docker compose down
    cd ..
else
    echo -e "${RED}Advertencia: no se encontró mail-server/docker-compose.yml${NC}"
fi

# 4. Detener Firewall y Proxy
echo -e "${YELLOW}[4/4] Deteniendo Firewall y Proxy...${NC}"
if [ -f "firewall/docker-compose.yml" ]; then
    cd firewall
    docker compose down --remove-orphans
    cd ..
else
    echo -e "${RED}Advertencia: no se encontró firewall/docker-compose.yml${NC}"
fi

echo -e "${BLUE}==========================================================${NC}"
echo -e "${GREEN}       LABORATORIO DETENIDO CORRECTAMENTE                 ${NC}"
echo -e "${BLUE}==========================================================${NC}"

echo -e "${YELLOW}Contenedores restantes:${NC}"
docker ps
