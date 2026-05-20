#!/bin/bash

BLUE='\033[0;34m'; GREEN='\033[0;32m'; RED='\033[0;31m'; YELLOW='\033[1;33m'; NC='\033[0m'
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
LAN_NET="lan_net"

echo -e "${BLUE}>>> Iniciando despliegue de estaciones de trabajo PROTEGIDAS...${NC}"

# 1. Limpieza
docker rm -f PC1 PC2 2>/dev/null

# 2. Construcción
echo -e "${GREEN}[2/4] Construyendo imágenes...${NC}"
docker build -t pc1-kali-final -f "$SCRIPT_DIR/Dockerfile.pc1" "$SCRIPT_DIR"
docker build -t pc2-ubuntu-final -f "$SCRIPT_DIR/Dockerfile.pc2" "$SCRIPT_DIR"

# 3. Lanzamiento de PC1 (Kali) con CREDENCIALES
echo -e "${GREEN}[3/4] Lanzando PC1 - Kali PROTEGIDA (.20)...${NC}"
docker run -itd \
    --name PC1 \
    --hostname PC1-kali \
    --cap-add NET_ADMIN \
    --network "$LAN_NET" \
    --ip 220.200.20.20 \
    -e WEB_USER="redes20261" \
    -e WEB_PASS="b@iti01o76i*" \
    -p 5901:5900 \
    -p 6080:6080 \
    pc1-kali-final

# 4. Lanzamiento de PC2 (Ubuntu)
echo -e "${GREEN}[4/4] Lanzando PC2 - Ubuntu (.30)...${NC}"
docker run -itd \
    --name PC2 \
    --hostname PC2-ubuntu \
    --cap-add NET_ADMIN \
    --network "$LAN_NET" \
    --ip 220.200.20.30 \
    -p 5902:5900 \
    -p 6081:6080 \
    pc2-ubuntu-final

echo -e "${BLUE}------------------------------------------------${NC}"
echo -e "${GREEN}¡Despliegue completado con éxito!${NC}"
echo -e "${BLUE}PC1 (Kali):${NC} http://localhost:6080/vnc.html"
echo -e "${BLUE}PC2 (Ubuntu):${NC} http://localhost:6081/vnc.html"
echo -e "${BLUE}------------------------------------------------${NC}"
