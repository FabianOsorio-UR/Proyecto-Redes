#!/bin/bash
set -euo pipefail

BLUE='\033[0;34m'; GREEN='\033[0;32m'; RED='\033[0;31m'; YELLOW='\033[1;33m'; NC='\033[0m'
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
LAN_NET="lan_net"
LAB_CA="$ROOT_DIR/web server/certs/lab-ca.crt"
LAB_CA_MOUNT=()

echo -e "${BLUE}>>> Iniciando despliegue de estaciones de trabajo PROTEGIDAS...${NC}"

# 1. Limpieza de seguridad
echo -e "${GREEN}[1/5] Limpiando contenedores previos...${NC}"
docker rm -f PC1 PC2 2>/dev/null || true

# 2. Gestión de Red
# Usamos la red existente 'lan_net' sin NAT automático
LAN_NET="lan_net"
echo -e "${GREEN}[✔] Usando red dedicada: $LAN_NET${NC}"

# Copiar CA al contexto de build para que quede dentro de la imagen
if [ -f "$LAB_CA" ]; then
    cp "$LAB_CA" "$SCRIPT_DIR/lab-ca.crt"
    echo -e "${GREEN}[✔] CA del laboratorio copiada a la imagen.${NC}"
else
    # Placeholder vacío para que Docker build no falle; entrypoint lo maneja
    touch "$SCRIPT_DIR/lab-ca.crt"
    echo -e "${YELLOW}[!] No existe $LAB_CA. La CA no estará disponible en las PCs.${NC}"
fi

# 3. Construcción de imágenes
echo -e "${GREEN}[2/5] Construyendo imágenes de PC1 y PC2...${NC}"
docker build -t pc1-kali-final -f "$SCRIPT_DIR/Dockerfile.pc1" "$SCRIPT_DIR"
docker build -t pc2-ubuntu-final -f "$SCRIPT_DIR/Dockerfile.pc2" "$SCRIPT_DIR"

# Limpiar CA temporal del contexto de build
rm -f "$SCRIPT_DIR/lab-ca.crt"

# 4. Lanzamiento de PC1 (Kali)
echo -e "${GREEN}[3/5] Lanzando PC1 - Kali (.20)...${NC}"
docker run -itd \
    --name PC1 \
    --hostname PC1-kali \
    --cap-add NET_ADMIN \
    --network "$LAN_NET" \
    --ip 220.200.20.20 \
    --dns 172.16.50.20 \
    -e WEB_USER="redes20261" \
    -e WEB_PASS="b@iti01o76i*" \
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
    -v pc2_thunderbird:/root/.thunderbird \
    -v pc2_thunderbird_cache:/root/.cache/thunderbird \
    -p 5902:5900 \
    -p 6081:6080 \
    pc2-ubuntu-final

echo -e "${GREEN}[5/5] Configurando rutas de PC1 y PC2 por el firewall...${NC}"
sleep 5

# Rutas de PC1 por el firewall de LAN. Docker Desktop host stays on .254
# so published VNC/noVNC ports can return to localhost.
docker exec PC1 bash -c "ip route del default || true"
docker exec PC1 bash -c "ip route add default via 220.200.20.10 dev eth0 || true"
docker exec PC1 bash -c "ip route add 192.168.65.0/24 via 220.200.20.254 dev eth0 || true"
docker exec PC1 bash -c "ip route add 10.38.32.0/24 via 220.200.20.10 || true"
docker exec PC1 bash -c "ip route add 172.16.50.0/24 via 220.200.20.10 || true"
docker exec PC1 bash -c "ip route add 192.168.100.0/24 via 220.200.20.1 || true"

# Rutas de PC2 por el firewall de LAN. Docker Desktop host stays on .254
# so published VNC/noVNC ports can return to localhost.
docker exec PC2 bash -c "ip route del default || true"
docker exec PC2 bash -c "ip route add default via 220.200.20.10 dev eth0 || true"
docker exec PC2 bash -c "ip route add 192.168.65.0/24 via 220.200.20.254 dev eth0 || true"
docker exec PC2 bash -c "ip route add 10.38.32.0/24 via 220.200.20.10 || true"
docker exec PC2 bash -c "ip route add 172.16.50.0/24 via 220.200.20.10 || true"
docker exec PC2 bash -c "ip route add 192.168.100.0/24 via 220.200.20.1 || true"

echo -e "${GREEN}[✔] Rutas configuradas. Verificando salida por proxy y retorno al host Docker...${NC}"

echo -e "${BLUE}--- Rutas PC1 ---${NC}"
docker exec PC1 bash -c "ip route"
docker exec PC1 bash -c "ip route get 8.8.8.8 | grep -q 'via 220.200.20.10' && echo '[OK] PC1 sale por proxy/firewall' || echo '[!] PC1 no usa proxy/firewall'"
docker exec PC1 bash -c "ip route get 192.168.65.1 | grep -q 'via 220.200.20.254' && echo '[OK] PC1 retorna al host Docker por .254' || echo '[!] PC1 sin retorno al host Docker'"

echo -e "${BLUE}--- Rutas PC2 ---${NC}"
docker exec PC2 bash -c "ip route"
docker exec PC2 bash -c "ip route get 8.8.8.8 | grep -q 'via 220.200.20.10' && echo '[OK] PC2 sale por proxy/firewall' || echo '[!] PC2 no usa proxy/firewall'"
docker exec PC2 bash -c "ip route get 192.168.65.1 | grep -q 'via 220.200.20.254' && echo '[OK] PC2 retorna al host Docker por .254' || echo '[!] PC2 sin retorno al host Docker'"

echo -e "${GREEN}[✔] Thunderbird configurará la cuenta del usuario LDAP al abrir la aplicación.${NC}"

echo -e "${BLUE}------------------------------------------------${NC}"
echo -e "${GREEN}¡Despliegue completado con éxito!${NC}"
echo -e "${BLUE}PC1 (Kali):${NC} http://localhost:6080/vnc.html"
echo -e "${BLUE}PC2 (Ubuntu):${NC} http://localhost:6081/vnc.html"
echo -e "${BLUE}Thunderbird PC1 persistente:${NC} volumen pc1_thunderbird"
echo -e "${BLUE}Thunderbird PC2 persistente:${NC} volumen pc2_thunderbird"
echo -e "${BLUE}------------------------------------------------${NC}"
