#!/bin/bash

# Colores para la terminal
BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${BLUE}==========================================================${NC}"
echo -e "${BLUE}       DESPLIEGUE GLOBAL DEL LABORATORIO DE REDES         ${NC}"
echo -e "${BLUE}==========================================================${NC}"

# 0. Asegurar red persistente sin NAT
if ! docker network inspect lan_net >/dev/null 2>&1; then
    echo -e "${YELLOW}[0/3] Creando red lan_net sin NAT...${NC}"
    docker network create --driver bridge --subnet=220.200.20.0/24 --gateway=220.200.20.254 -o com.docker.network.bridge.enable_ip_masquerade=false lan_net
fi

# 1. Desplegar Infraestructura Base (Firewall + Proxy)
echo -e "${YELLOW}[1/3] Levantando Firewall y Reverse-Proxy...${NC}"
if [ -f "firewall/start-deploy.sh" ]; then
    cd firewall
    chmod +x start-deploy.sh
    ./start-deploy.sh
    cd ..
else
    echo -e "${RED}Error: No se encontró firewall/start-deploy.sh${NC}"
    exit 1
fi
# 2. Desplegar infraestructura de correo
echo -e "${YELLOW}[2/4] Levantando Mail Server y Mail Relay...${NC}"

if [ -f "mail-server/docker-compose.yml" ]; then
    cd mail-server
    docker compose up -d --build
    cd ..
else
    echo -e "${RED}Error: No se encontró mail-server/docker-compose.yml${NC}"
    exit 1
fi

if [ -f "mail-relay/docker-compose.yml" ]; then
    cd mail-relay
    docker compose up -d --build
    cd ..
else
    echo -e "${RED}Error: No se encontró mail-relay/docker-compose.yml${NC}"
    exit 1
fi
# 3. Desplegar Estaciones de Trabajo (PC1 + PC2)
echo -e "${YELLOW}[2/3] Levantando PC1 y PC2...${NC}"
if [ -f "PCs/desplegar.sh" ]; then
    cd PCs
    chmod +x desplegar.sh
    ./desplegar.sh
    cd ..
else
    echo -e "${RED}Error: No se encontró PCs/desplegar.sh${NC}"
    exit 1
fi

echo -e "${BLUE}==========================================================${NC}"
echo -e "${GREEN}    ¡INFRAESTRUCTURA COMPLETA DESPLEGADA Y OPERATIVA!     ${NC}"
echo -e "${BLUE}==========================================================${NC}"
echo -e "${YELLOW}Validación de Red:${NC}"
echo -e "cd unit-tests.sh && ./test-connectivity.sh"
echo -e "${BLUE}==========================================================${NC}"
