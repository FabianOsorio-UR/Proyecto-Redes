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
LAN_NET=$(docker network ls --format "{{.Name}}" | grep "lan_net" | head -n 1)

if [ -z "$LAN_NET" ]; then
    echo -e "${YELLOW}[!] Red LAN del firewall no encontrada. Creando red 'lan_net' por defecto...${NC}"
    docker network create --subnet=220.200.20.0/24 --gateway=220.200.20.254 lan_net
    LAN_NET="lan_net"
else
    echo -e "${GREEN}[✔] Usando red existente: $LAN_NET${NC}"
fi

# 3. Construcción de imágenes
echo -e "${GREEN}[2/4] Construyendo imágenes de PC1 y PC2...${NC}"
docker build -t pc1-kali-final -f "$SCRIPT_DIR/Dockerfile.pc1" "$SCRIPT_DIR"
docker build -t pc2-ubuntu-final -f "$SCRIPT_DIR/Dockerfile.pc2" "$SCRIPT_DIR"

# 4. Lanzamiento de PC1 (Kali)
echo -e "${GREEN}[3/4] Lanzando PC1 - Kali (.20)...${NC}"
docker run -itd \
    --name PC1 \
    --hostname PC1-kali \
    --network "$LAN_NET" \
    --ip 220.200.20.20 \
    -p 5901:5901 \
    pc1-kali-final

# 5. Lanzamiento de PC2 (Ubuntu)
echo -e "${GREEN}[4/4] Lanzando PC2 - Ubuntu (.30)...${NC}"
docker run -itd \
    --name PC2 \
    --hostname PC2-ubuntu \
    --network "$LAN_NET" \
    --ip 220.200.20.30 \
    -p 5902:5901 \
    -p 6081:6080 \
    pc2-ubuntu-final

echo -e "${BLUE}------------------------------------------------${NC}"
echo -e "${GREEN}¡Despliegue completado con éxito!${NC}"
echo -e "${BLUE}PC1 (VNC):${NC} localhost:5901"
echo -e "${BLUE}PC2 (Navegador):${NC} http://localhost:6081/vnc.html"
echo -e "${BLUE}------------------------------------------------${NC}"
