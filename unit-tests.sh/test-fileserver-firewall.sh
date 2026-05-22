#!/bin/bash

GREEN='\033[0;32m'
RED='\033[0;31m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

PASS_COUNT=0
FAIL_COUNT=0

pass() {
    echo -e "${GREEN}PASS${NC}: $1"
    PASS_COUNT=$((PASS_COUNT + 1))
}

fail() {
    echo -e "${RED}FAIL${NC}: $1"
    FAIL_COUNT=$((FAIL_COUNT + 1))
}

section() {
    echo ""
    echo -e "${BLUE}----------------------------------------------------------${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}----------------------------------------------------------${NC}"
}

container_running() {
    [ "$(docker inspect -f '{{.State.Running}}' "$1" 2>/dev/null)" = "true" ]
}

exec_ok() {
    local container="$1"
    local description="$2"
    local command="$3"

    if ! container_running "$container"; then
        fail "$description ($container no está corriendo)"
        return 1
    fi

    if docker exec "$container" sh -c "$command" >/tmp/test-fw-nc.out 2>&1; then
        pass "$description"
        return 0
    fi

    fail "$description"
    sed 's/^/      /' /tmp/test-fw-nc.out
    return 1
}

echo -e "${BLUE}==========================================================${NC}"
echo -e "${BLUE}   PRUEBA: FIREWALL <-> SERVIDOR DE ARCHIVOS (NEXTCLOUD)  ${NC}"
echo -e "${BLUE}==========================================================${NC}"

# -------------------------------------------------------------------
section "0. Limpieza de estado previo"
# -------------------------------------------------------------------

cd "$ROOT_DIR/firewall"
docker compose down --remove-orphans 2>/dev/null || true
cd "$ROOT_DIR/Nextcloud-FileServer"
docker compose down --remove-orphans 2>/dev/null || true
cd "$ROOT_DIR"

# lan_net puede existir con labels vacías si fue creada fuera de compose
# (ej. por desplegar-todo.sh). Compose no puede adoptarla, hay que borrarla.
docker network rm lan_net 2>/dev/null || true

# Red interna de Nextcloud puede quedar de runs previos con subnet en conflicto
docker network rm nextcloud-fileserver_nextcloud_internal 2>/dev/null || true

# Eliminar redes sin uso que puedan tener subnets en conflicto
docker network prune -f

# -------------------------------------------------------------------
section "1. Despliegue del Firewall"
# -------------------------------------------------------------------

cd "$ROOT_DIR/firewall"
docker compose up --build -d
cd "$ROOT_DIR"

# -------------------------------------------------------------------
section "2. Despliegue del Servidor de Archivos (Nextcloud)"
# -------------------------------------------------------------------

cd "$ROOT_DIR/Nextcloud-FileServer"
docker compose up -d
cd "$ROOT_DIR"

echo -e "${YELLOW}Esperando que los contenedores inicien (15 s)...${NC}"
sleep 15

# -------------------------------------------------------------------
section "3. Estado de los contenedores"
# -------------------------------------------------------------------

FW_DMZ_PRIV="192.168.100.1"
FILE_SRV="192.168.100.30"

if container_running "fw-ubuntu"; then
    pass "Firewall (fw-ubuntu) está corriendo"
else
    fail "Firewall (fw-ubuntu) no está corriendo"
fi

if container_running "nextcloud_proxy"; then
    pass "Servidor de Archivos (nextcloud_proxy) está corriendo"
else
    fail "Servidor de Archivos (nextcloud_proxy) no está corriendo"
fi

# -------------------------------------------------------------------
section "4. Verificación de IPs en la red DMZ Privada (192.168.100.0/24)"
# -------------------------------------------------------------------

exec_ok fw-ubuntu \
    "Firewall tiene IP DMZ_Priv $FW_DMZ_PRIV" \
    "ip -o -4 addr show | grep -q 'inet $FW_DMZ_PRIV/'"

exec_ok nextcloud_proxy \
    "nextcloud_proxy tiene IP DMZ_Priv $FILE_SRV" \
    "ip -o -4 addr show | grep -q 'inet $FILE_SRV/'"

# -------------------------------------------------------------------
section "5. Prueba de conectividad ICMP: Servidor de Archivos -> Firewall"
# -------------------------------------------------------------------

exec_ok nextcloud_proxy \
    "nextcloud_proxy alcanza Firewall ($FW_DMZ_PRIV) por ICMP (ping -c 3)" \
    "ping -c 3 -W 2 $FW_DMZ_PRIV > /dev/null"

# -------------------------------------------------------------------
section "6. Verificación de reglas nftables para el File Server"
# -------------------------------------------------------------------

exec_ok fw-ubuntu \
    "nftables permite solo el Proxy hacia FILE_SRV ($FILE_SRV)" \
    "nft list ruleset | grep -q 'ip saddr 220.200.20.10 ip daddr $FILE_SRV'"

# -------------------------------------------------------------------
section "7. Nextcloud_proxy sirve HTTPS en $FILE_SRV:443"
# -------------------------------------------------------------------

exec_ok nextcloud_proxy \
    "nextcloud_proxy responde HTTPS en $FILE_SRV (wget self)" \
    "wget -q --no-check-certificate -O- --timeout=10 https://$FILE_SRV 2>/dev/null | grep -qi 'html'"

# -------------------------------------------------------------------
section "8. Regla nftables permite DNS desde LAN al DNS interno"
# -------------------------------------------------------------------

DNS_INT="192.168.100.20"

exec_ok fw-ubuntu \
    "nftables permite UDP 53 desde LAN hacia DNS interno ($DNS_INT)" \
    "nft list ruleset | grep -q '$DNS_INT'"

# -------------------------------------------------------------------
rm -f /tmp/test-fw-nc.out

echo ""
echo -e "${BLUE}==========================================================${NC}"
echo -e "${BLUE}Resumen: ${GREEN}$PASS_COUNT passed${NC}, ${RED}$FAIL_COUNT failed${NC}"
echo -e "${BLUE}==========================================================${NC}"

[ "$FAIL_COUNT" -eq 0 ]
