#!/bin/bash

GREEN='\033[0;32m'
RED='\033[0;31m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NFT_FILE="$ROOT_DIR/firewall/nftables.conf"

PASS_COUNT=0
FAIL_COUNT=0
SKIP_COUNT=0

pass() {
    echo -e "${GREEN}PASS${NC}: $1"
    PASS_COUNT=$((PASS_COUNT + 1))
}

fail() {
    echo -e "${RED}FAIL${NC}: $1"
    FAIL_COUNT=$((FAIL_COUNT + 1))
}

skip() {
    echo -e "${YELLOW}SKIP${NC}: $1"
    SKIP_COUNT=$((SKIP_COUNT + 1))
}

section() {
    echo ""
    echo -e "${BLUE}----------------------------------------------------------${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}----------------------------------------------------------${NC}"
}

get_define() {
    awk -v key="$1" '$1 == "define" && $2 == key { print $4; exit }' "$NFT_FILE"
}

container_running() {
    [ "$(docker inspect -f '{{.State.Running}}' "$1" 2>/dev/null)" = "true" ]
}

require_container() {
    if container_running "$1"; then
        pass "Contenedor $1 está corriendo"
        return 0
    fi
    fail "Contenedor $1 no está corriendo"
    return 1
}

exec_ok() {
    local container="$1"
    local description="$2"
    local command="$3"

    if ! container_running "$container"; then
        fail "$description ($container no está corriendo)"
        return 1
    fi

    if docker exec "$container" sh -c "$command" >/tmp/test-connectivity.out 2>&1; then
        pass "$description"
        return 0
    fi

    fail "$description"
    sed 's/^/      /' /tmp/test-connectivity.out
    return 1
}

exec_dns_a_ok() {
    local container="$1"
    local description="$2"
    local server="$3"
    local domain="$4"
    local expected="$5"

    if ! container_running "$container"; then
        fail "$description ($container no está corriendo)"
        return 1
    fi

    if docker exec "$container" python3 -c '
import ipaddress
import random
import socket
import struct
import sys

server, domain, expected = sys.argv[1:4]
query_id = random.randrange(0, 65536)
header = struct.pack("!HHHHHH", query_id, 0x0100, 1, 0, 0, 0)
question = b"".join(bytes([len(part)]) + part.encode() for part in domain.rstrip(".").split(".")) + b"\x00"
packet = header + question + struct.pack("!HH", 1, 1)

sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.settimeout(3)
sock.sendto(packet, (server, 53))
response, _ = sock.recvfrom(512)

if len(response) < 12:
    sys.exit(1)

resp_id, flags, qdcount, ancount, _, _ = struct.unpack("!HHHHHH", response[:12])
if resp_id != query_id or flags & 0x000f:
    sys.exit(1)

expected_bytes = ipaddress.ip_address(expected).packed
if expected_bytes not in response[12:] or ancount == 0:
    sys.exit(1)
' "$server" "$domain" "$expected" >/tmp/test-connectivity.out 2>&1; then
        pass "$description"
        return 0
    fi

    fail "$description"
    sed 's/^/      /' /tmp/test-connectivity.out
    return 1
}

echo -e "${BLUE}==========================================================${NC}"
echo -e "${BLUE}     TEST DE CONECTIVIDAD: PCs -> PROXY -> FIREWALL       ${NC}"
echo -e "${BLUE}==========================================================${NC}"

if [ ! -f "$NFT_FILE" ]; then
    echo -e "${RED}[!] No existe $NFT_FILE${NC}"
    exit 1
fi

FW_LAN="$(get_define FW_LAN)"
FW_DMZ_PUB="$(get_define FW_DMZ_PUB)"
FW_DMZ_PRIV="$(get_define FW_DMZ_PRIV)"
PROXY="$(get_define PROXY)"
PC1="$(get_define PC1)"
PC2="$(get_define PC2)"
DOCKER_HOST_NET="$(get_define DOCKER_HOST_NET)"
WEB_SRV="$(get_define WEB_SRV)"
DNS_EXT="$(get_define DNS_EXT)"
MAIL_RELAY="$(get_define MAIL_RELAY)"
DNS_INT="$(get_define DNS_INT)"
FILE_SRV="$(get_define FILE_SRV)"

section "Direcciones leídas desde firewall/nftables.conf"
for item in FW_LAN FW_DMZ_PUB FW_DMZ_PRIV PROXY PC1 PC2 DOCKER_HOST_NET WEB_SRV DNS_EXT MAIL_RELAY DNS_INT FILE_SRV; do
    value="${!item}"
    if [ -n "$value" ]; then
        pass "$item = $value"
    else
        fail "No se encontró define $item en $NFT_FILE"
    fi
done

section "Contenedores requeridos"
require_container fw-ubuntu
require_container web-proxy
require_container PC1
require_container PC2
require_container apache
require_container dns-master
require_container dns-slave
require_container nextcloud_db
require_container nextcloud_app
require_container nextcloud_proxy

section "PCs conectadas solo a LAN y enrutando por Proxy"
exec_ok PC1 "PC1 tiene IP LAN $PC1" "ip -o -4 addr show | grep -q 'inet $PC1/'"
exec_ok PC2 "PC2 tiene IP LAN $PC2" "ip -o -4 addr show | grep -q 'inet $PC2/'"
exec_ok PC1 "PC1 no tiene IP 172.17.0.0/16" "! ip -o -4 addr show | grep -q 'inet 172\\.17\\.'"
exec_ok PC2 "PC2 no tiene IP 172.17.0.0/16" "! ip -o -4 addr show | grep -q 'inet 172\\.17\\.'"
exec_ok PC1 "PC1 default route vía Proxy $PROXY" "ip route | grep -q '^default via $PROXY '"
exec_ok PC2 "PC2 default route vía Proxy $PROXY" "ip route | grep -q '^default via $PROXY '"
exec_ok PC1 "PC1 usa DNS del laboratorio $DNS_EXT" "grep -q '^nameserver $DNS_EXT$' /etc/resolv.conf"
exec_ok PC2 "PC2 usa DNS del laboratorio $DNS_EXT" "grep -q '^nameserver $DNS_EXT$' /etc/resolv.conf"
exec_ok PC1 "PC1 enruta Web DMZ vía Proxy" "ip route get $WEB_SRV | grep -q 'via $PROXY'"
exec_ok PC2 "PC2 enruta Web DMZ vía Proxy" "ip route get $WEB_SRV | grep -q 'via $PROXY'"
exec_ok PC1 "PC1 alcanza Proxy $PROXY por ICMP" "ping -c 1 -W 2 $PROXY >/dev/null"
exec_ok PC2 "PC2 alcanza Proxy $PROXY por ICMP" "ping -c 1 -W 2 $PROXY >/dev/null"

section "Proxy conectado al Firewall"
exec_ok web-proxy "Proxy tiene IP LAN $PROXY" "ip -o -4 addr show | grep -q 'inet $PROXY/'"
exec_ok web-proxy "Proxy default route vía Firewall $FW_LAN" "ip route | grep -q '^default via $FW_LAN '"
exec_ok web-proxy "Proxy tiene ip_forward activo" "[ \"\$(cat /proc/sys/net/ipv4/ip_forward)\" = '1' ]"
exec_ok web-proxy "Proxy aplica SNAT como $PROXY para tráfico no-LAN" "iptables -t nat -S POSTROUTING | grep -q -- '--to-source $PROXY'"
exec_ok web-proxy "Proxy enruta Web DMZ vía Firewall" "ip route get $WEB_SRV | grep -q 'via $FW_LAN'"

section "Firewall y reglas"
exec_ok fw-ubuntu "Firewall tiene IP LAN $FW_LAN" "ip -o -4 addr show | grep -q 'inet $FW_LAN/'"
exec_ok fw-ubuntu "Firewall tiene IP DMZ pública $FW_DMZ_PUB" "ip -o -4 addr show | grep -q 'inet $FW_DMZ_PUB/'"
exec_ok fw-ubuntu "nftables.conf carga sin errores" "nft -c -f /etc/nftables.conf"
exec_ok fw-ubuntu "Firewall permite LAN->DMZ desde PROXY en reglas activas" "nft list ruleset | grep -q \"ip saddr $PROXY ip daddr $WEB_SRV\""
exec_ok fw-ubuntu "Firewall hace SNAT proxy->web DMZ hacia $FW_DMZ_PUB" "nft list table ip nat | grep -q \"snat to $FW_DMZ_PUB\""
exec_ok fw-ubuntu "Firewall permite LAN->Servidor de Archivos solo por HTTP/HTTPS" "nft list ruleset | grep -q \"ip daddr $FILE_SRV tcp dport { 80, 443 }\""
exec_ok fw-ubuntu "Firewall hace SNAT LAN->Servidor de Archivos hacia $FW_DMZ_PRIV" "nft list table ip nat | grep -q \"snat to $FW_DMZ_PRIV\""

section "Servidor Web en DMZ"
exec_ok apache "Servidor Web apache tiene configuración válida" "httpd -t"
exec_ok web-proxy "Proxy alcanza Web Server DMZ $WEB_SRV vía Firewall" "wget -S --spider -T 8 http://$WEB_SRV 2>&1 | grep -q 'HTTP/'"
exec_ok PC1 "PC1 alcanza Web Server DMZ pasando por Proxy/FW" "curl -I -s --max-time 8 http://$WEB_SRV | grep -q '^HTTP/'"
exec_ok PC2 "PC2 alcanza Web Server DMZ pasando por Proxy/FW" "curl -I -s --max-time 8 http://$WEB_SRV | grep -q '^HTTP/'"
exec_ok PC1 "PC1 resuelve www.eltiempo.com al Web Server DMZ" "getent ahostsv4 www.eltiempo.com | grep -q '^$WEB_SRV '"
exec_ok PC2 "PC2 resuelve www.eltiempo.com al Web Server DMZ" "getent ahostsv4 www.eltiempo.com | grep -q '^$WEB_SRV '"
exec_ok PC1 "PC1 HTTP conserva dominio y redirige a HTTPS" "curl -4 -I -s --max-time 8 http://www.eltiempo.com/ | grep -q '^Location: https://www.eltiempo.com/'"
exec_ok PC2 "PC2 HTTP conserva dominio y redirige a HTTPS" "curl -4 -I -s --max-time 8 http://www.eltiempo.com/ | grep -q '^Location: https://www.eltiempo.com/'"
exec_ok PC1 "PC1 HTTPS valida certificado de www.eltiempo.com" "curl -4 -I -s --fail --max-time 8 https://www.eltiempo.com/ | grep -q '^HTTP/'"
exec_ok PC2 "PC2 HTTPS valida certificado de www.eltiempo.com" "curl -4 -I -s --fail --max-time 8 https://www.eltiempo.com/ | grep -q '^HTTP/'"
exec_ok PC2 "PC2 noVNC sigue accesible para Docker Desktop host" "ip route get 192.168.65.1 | grep -q 'via 220.200.20.254'"

section "Servidor de Archivos en DMZ privada"
exec_ok nextcloud_proxy "Nextcloud proxy tiene IP DMZ privada $FILE_SRV" "ip -o -4 addr show | grep -q 'inet $FILE_SRV/'"
exec_ok nextcloud_proxy "Nginx de Nextcloud tiene configuración válida" "nginx -t"
exec_ok nextcloud_proxy "Nextcloud responde localmente por HTTPS" "wget -qO- --no-check-certificate -T 8 https://127.0.0.1/status.php | grep -q '\"installed\":true'"
exec_ok PC1 "PC1 resuelve misarchivos.com usando DNS externo $DNS_EXT" "getent ahostsv4 misarchivos.com | grep -q '^$FILE_SRV '"
exec_ok PC2 "PC2 resuelve misarchivos.com usando DNS externo $DNS_EXT" "getent ahostsv4 misarchivos.com | grep -q '^$FILE_SRV '"
exec_ok PC1 "PC1 alcanza Nextcloud por HTTPS sin permitir ICMP" "curl -kI -s --max-time 8 https://misarchivos.com/status.php | grep -q '^HTTP/'"
exec_ok PC2 "PC2 alcanza Nextcloud por HTTPS sin permitir ICMP" "curl -kI -s --max-time 8 https://misarchivos.com/status.php | grep -q '^HTTP/'"
exec_ok PC1 "PC1 no puede hacer ping directo al Servidor de Archivos" "! ping -c 1 -W 2 $FILE_SRV >/dev/null"

section "DNS autoritativo y resolución de dominios"
exec_ok dns-master "dns-master named.conf válido" "named-checkconf /etc/bind/named.conf"
exec_ok dns-slave "dns-slave named.conf válido" "named-checkconf /etc/bind/named.conf"
exec_ok dns-master "Zona eltiempo.com en master resuelve www -> $WEB_SRV" "dig +short @$DNS_INT www.eltiempo.com | grep -qx '$WEB_SRV'"
exec_ok dns-master "Zona micorreo.com en master resuelve MX/host -> $MAIL_RELAY" "dig +short @$DNS_INT micorreo.com | grep -qx '$MAIL_RELAY'"
exec_ok dns-master "Zona misarchivos.com en master resuelve -> $FILE_SRV" "dig +short @$DNS_INT misarchivos.com | grep -qx '$FILE_SRV'"
exec_ok dns-slave "Zona eltiempo.com en slave resuelve www -> $WEB_SRV" "dig +short @$DNS_EXT www.eltiempo.com | grep -qx '$WEB_SRV'"
exec_ok dns-slave "Zona micorreo.com en slave resuelve -> $MAIL_RELAY" "dig +short @$DNS_EXT micorreo.com | grep -qx '$MAIL_RELAY'"
exec_ok dns-slave "Zona misarchivos.com en slave resuelve -> $FILE_SRV" "dig +short @$DNS_EXT misarchivos.com | grep -qx '$FILE_SRV'"
exec_dns_a_ok PC1 "PC1 resuelve www.eltiempo.com usando DNS externo $DNS_EXT" "$DNS_EXT" "www.eltiempo.com" "$WEB_SRV"
exec_dns_a_ok PC2 "PC2 resuelve www.eltiempo.com usando DNS externo $DNS_EXT" "$DNS_EXT" "www.eltiempo.com" "$WEB_SRV"
exec_dns_a_ok PC1 "PC1 resuelve misarchivos.com usando DNS externo $DNS_EXT" "$DNS_EXT" "misarchivos.com" "$FILE_SRV"
exec_dns_a_ok PC2 "PC2 resuelve misarchivos.com usando DNS externo $DNS_EXT" "$DNS_EXT" "misarchivos.com" "$FILE_SRV"
exec_dns_a_ok PC2 "PC2 resuelve misarchivos.com usando DNS interno $DNS_INT" "$DNS_INT" "misarchivos.com" "$FILE_SRV"

rm -f /tmp/test-connectivity.out

echo ""
echo -e "${BLUE}==========================================================${NC}"
echo -e "${BLUE}Resumen: ${GREEN}$PASS_COUNT passed${NC}, ${RED}$FAIL_COUNT failed${NC}, ${YELLOW}$SKIP_COUNT skipped${NC}"
echo -e "${BLUE}==========================================================${NC}"

if [ "$FAIL_COUNT" -ne 0 ]; then
    exit 1
fi
