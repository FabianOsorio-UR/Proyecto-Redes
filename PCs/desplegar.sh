#!/bin/bash

# Colores para la terminal
BLUE='\033[0;34m'
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Obtener la ruta del directorio del script
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

echo -e "${BLUE}>>> Iniciando despliegue de estaciones de trabajo (PCs)...${NC}"

# 1. Limpieza de seguridad
echo -e "${GREEN}[1/4] Limpiando contenedores previos...${NC}"
docker rm -f PC1 PC2 2>/dev/null

# 2. Gestión de Red
# Usamos la red existente 'lan_net' sin NAT automático
LAN_NET="lan_net"
echo -e "${GREEN}[✔] Usando red dedicada: $LAN_NET${NC}"

# 3. Construcción de imágenes
echo -e "${GREEN}[2/4] Construyendo imágenes de PC1 y PC2...${NC}"
docker build -t pc1-kali-final -f "$SCRIPT_DIR/Dockerfile.pc1" "$SCRIPT_DIR"
docker build -t pc2-ubuntu-final -f "$SCRIPT_DIR/Dockerfile.pc2" "$SCRIPT_DIR"

# 4. Lanzamiento de PC1 (Kali)
echo -e "${GREEN}[3/4] Lanzando PC1 - Kali (.20)...${NC}"
docker run -itd \
    --name PC1 \
    --hostname PC1-kali \
    --cap-add NET_ADMIN \
    -p 5901:5901 \
    -p 6080:6080 \
    pc1-kali-final

docker network connect --ip 220.200.20.20 "$LAN_NET" PC1

# 5. Lanzamiento de PC2 (Ubuntu)
echo -e "${GREEN}[4/4] Lanzando PC2 - Ubuntu (.30)...${NC}"
docker run -itd \
    --name PC2 \
    --hostname PC2-ubuntu \
    --cap-add NET_ADMIN \
    -p 5902:5901 \
    -p 6081:6080 \
    pc2-ubuntu-final

docker network connect --ip 220.200.20.30 "$LAN_NET" PC2

# La configuración de routing se hace automáticamente en los entrypoints
echo -e "${GREEN}Esperando configuración de routing...${NC}"
sleep 10


echo -e "${BLUE}------------------------------------------------${NC}"
echo -e "${GREEN}¡Despliegue completado con éxito!${NC}"
echo -e "${BLUE}PC1 (Kali):${NC} http://localhost:6080/vnc.html"
echo -e "${BLUE}PC2 (Ubuntu):${NC} http://localhost:6081/vnc.html"
echo -e "${BLUE}------------------------------------------------${NC}"
