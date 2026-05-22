#!/bin/bash

# Colores para la terminal
BLUE='\033[0;34m'
GREEN='\033[0;32m'
NC='\033[0m'

echo -e "${BLUE}>>> Iniciando despliegue del módulo Reverse-Proxy...${NC}"

# Obtener la ruta del directorio del script
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
COMPOSE_DIR="$SCRIPT_DIR/../firewall"

if [ ! -f "$COMPOSE_DIR/docker-compose.yml" ]; then
    echo -e "${RED}Error: No se encontró el archivo docker-compose.yml en $COMPOSE_DIR${NC}"
    exit 1
fi

# Desplegar/Actualizar solo el servicio proxy
echo -e "${GREEN}>>> Reconstruyendo e iniciando el contenedor web-proxy...${NC}"
docker-compose -f "$COMPOSE_DIR/docker-compose.yml" up -d --build proxy

echo -e "${BLUE}>>> Estado del servicio:${NC}"
docker ps --filter "name=web-proxy"

echo -e "${GREEN}>>> Despliegue completado. El proxy está escuchando en 220.200.20.10:80${NC}"
