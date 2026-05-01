#!/bin/bash

# Colores
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}>>> Apagando el laboratorio de redes y liberando recursos...${NC}"

# 1. Detener servicios de Docker Compose (Firewall y Proxy)
if [ -d "firewall" ]; then
    docker-compose -f firewall/docker-compose.yml down --remove-orphans
fi

# 2. Detener contenedores de PCs
docker rm -f PC1 PC2 2>/dev/null

# 3. Limpieza de redes huérfanas
docker network prune -f

echo -e "${RED}>>> Laboratorio apagado. RAM liberada. ${NC}"
