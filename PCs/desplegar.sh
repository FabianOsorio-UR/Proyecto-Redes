#!/bin/bash

# Colores para la terminal
BLUE='\033[0;34m'
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Obtener la ruta del directorio del script
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
LAB_CA="$ROOT_DIR/web server/certs/lab-ca.crt"
LAB_CA_MOUNT=()

echo -e "${BLUE}>>> Iniciando despliegue de estaciones de trabajo (PCs)...${NC}"

# 1. Limpieza de seguridad
echo -e "${GREEN}[1/5] Limpiando contenedores previos...${NC}"
docker rm -f PC1 PC2 2>/dev/null || true

# 2. Gestión de Red
# Usamos la red existente 'lan_net' sin NAT automático
LAN_NET="lan_net"
echo -e "${GREEN}[✔] Usando red dedicada: $LAN_NET${NC}"

if [ ! -f "$LAB_CA" ]; then
    echo -e "${YELLOW}[!] No existe $LAB_CA. Ejecuta primero setup.sh del servidor web para generar la CA HTTPS.${NC}"
else
    LAB_CA_MOUNT=(-v "$LAB_CA:/usr/local/share/ca-certificates/lab-ca.crt:ro")
fi

# 3. Construcción de imágenes
echo -e "${GREEN}[2/5] Construyendo imágenes de PC1 y PC2...${NC}"
docker build -t pc1-kali-final -f "$SCRIPT_DIR/Dockerfile.pc1" "$SCRIPT_DIR"
docker build -t pc2-ubuntu-final -f "$SCRIPT_DIR/Dockerfile.pc2" "$SCRIPT_DIR"

# 4. Lanzamiento de PC1 (Kali)
echo -e "${GREEN}[3/5] Lanzando PC1 - Kali (.20)...${NC}"
docker run -itd \
    --name PC1 \
    --hostname PC1-kali \
    --cap-add NET_ADMIN \
    --network "$LAN_NET" \
    --ip 220.200.20.20 \
    --dns 172.16.50.20 \
    "${LAB_CA_MOUNT[@]}" \
    -v pc1_thunderbird:/root/.thunderbird \
    -v pc1_thunderbird_cache:/root/.cache/thunderbird \
    -p 5901:5900 \
    -p 6080:6080 \
    pc1-kali-final

# 5. Lanzamiento de PC2 (Ubuntu)
echo -e "${GREEN}[4/5] Lanzando PC2 - Ubuntu (.30)...${NC}"
docker run -itd \
    --name PC2 \
    --hostname PC2-ubuntu \
    --cap-add NET_ADMIN \
    --network "$LAN_NET" \
    --ip 220.200.20.30 \
    --dns 172.16.50.20 \
    "${LAB_CA_MOUNT[@]}" \
    -v pc2_thunderbird:/root/.thunderbird \
    -v pc2_thunderbird_cache:/root/.cache/thunderbird \
    -p 5902:5900 \
    -p 6081:6080 \
    pc2-ubuntu-final

echo -e "${GREEN}[5/5] Configurando rutas de PC1 y PC2 por el firewall...${NC}"
sleep 5

# Rutas de PC1 por el firewall de LAN
docker exec PC1 bash -c "ip route del default || true"
docker exec PC1 bash -c "ip route add default via 220.200.20.10 dev eth0 || true"
docker exec PC1 bash -c "ip route del 192.168.65.0/24 via 220.200.20.254 dev eth0 || true"
docker exec PC1 bash -c "ip route add 10.38.32.0/24 via 220.200.20.10 || true"
docker exec PC1 bash -c "ip route add 172.16.50.0/24 via 220.200.20.10 || true"
docker exec PC1 bash -c "ip route add 192.168.100.0/24 via 220.200.20.10 || true"

# Rutas de PC2 por el firewall de LAN
docker exec PC2 bash -c "ip route del default || true"
docker exec PC2 bash -c "ip route add default via 220.200.20.10 dev eth0 || true"
docker exec PC2 bash -c "ip route del 192.168.65.0/24 via 220.200.20.254 dev eth0 || true"
docker exec PC2 bash -c "ip route add 10.38.32.0/24 via 220.200.20.10 || true"
docker exec PC2 bash -c "ip route add 172.16.50.0/24 via 220.200.20.10 || true"
docker exec PC2 bash -c "ip route add 192.168.100.0/24 via 220.200.20.10 || true"

echo -e "${GREEN}[✔] Rutas configuradas. Verificando que no existan rutas por .254...${NC}"

echo -e "${BLUE}--- Rutas PC1 ---${NC}"
docker exec PC1 bash -c "ip route"
docker exec PC1 bash -c "ip route | grep 254 && echo '[!] PC1 aun tiene ruta .254' || echo '[OK] PC1 sin rutas .254'"

echo -e "${BLUE}--- Rutas PC2 ---${NC}"
docker exec PC2 bash -c "ip route"
docker exec PC2 bash -c "ip route | grep 254 && echo '[!] PC2 aun tiene ruta .254' || echo '[OK] PC2 sin rutas .254'"

echo -e "${BLUE}------------------------------------------------${NC}"
echo -e "${GREEN}¡Despliegue completado con éxito!${NC}"
echo -e "${BLUE}PC1 (Kali):${NC} http://localhost:6080/vnc.html"
echo -e "${BLUE}PC2 (Ubuntu):${NC} http://localhost:6081/vnc.html"
echo -e "${BLUE}Thunderbird PC1 persistente:${NC} volumen pc1_thunderbird"
echo -e "${BLUE}Thunderbird PC2 persistente:${NC} volumen pc2_thunderbird"
echo -e "${BLUE}------------------------------------------------${NC}"
