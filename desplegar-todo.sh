#!/usr/bin/env bash
set -Eeuo pipefail

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOTAL_STEPS=8

die() {
    echo -e "${RED}ERROR: $*${NC}" >&2
    exit 1
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "No se encontró el comando '$1'."
}

require_file() {
    [ -f "$1" ] || die "No se encontró $1."
}

run_script_step() {
    local step="$1"
    local label="$2"
    local directory="$3"
    local script="$4"

    require_file "$directory/$script"
    echo -e "${YELLOW}[$step/$TOTAL_STEPS] $label${NC}"
    (
        cd "$directory"
        bash "$script"
    )
}

run_compose_step() {
    local step="$1"
    local label="$2"
    local directory="$3"

    require_file "$directory/docker-compose.yml"
    echo -e "${YELLOW}[$step/$TOTAL_STEPS] $label${NC}"
    (
        cd "$directory"
        docker compose up -d --build
    )
}

require_command docker
docker compose version >/dev/null 2>&1 || die "Docker Compose v2 no está disponible como 'docker compose'."
require_command docker-compose

echo -e "${BLUE}==========================================================${NC}"
echo -e "${BLUE}       DESPLIEGUE GLOBAL DEL LABORATORIO DE REDES         ${NC}"
echo -e "${BLUE}==========================================================${NC}"
echo -e "${BLUE}Orden: redes base -> servicios DMZ -> estaciones LAN.${NC}"

# Firewall owns the Docker networks and its compose file also starts web-proxy.
run_script_step 1 "Levantando Firewall y Web Proxy..." "$ROOT_DIR/firewall" "start-deploy.sh"

# The web setup needs the public DMZ network and generates the CA mounted by PCs.
run_script_step 2 "Levantando Web Server HTTPS y certificados del laboratorio..." "$ROOT_DIR/web server" "setup.sh"

# DNS needs both firewall DMZ networks before creating dns-master and dns-slave.
run_script_step 3 "Levantando DNS interno y DNS externo..." "$ROOT_DIR/DNS" "dns.sh"

# LDAP joins the private DMZ and resolves ldap.misarchivos.com through internal DNS.
run_script_step 4 "Levantando LDAP y phpLDAPadmin..." "$ROOT_DIR/LDAP" "setup_ldap_pruebafw.sh"

# Mail uses the DMZ networks created by the firewall. Start the mailbox before the relay.
run_compose_step 5 "Levantando Mail Server..." "$ROOT_DIR/mail-server"
run_compose_step 6 "Levantando Mail Relay..." "$ROOT_DIR/mail-relay"

# The global lab runs on Docker Desktop too; do not provision the host OS here.
run_script_step 7 "Levantando Servidor de Archivos Nextcloud..." "$ROOT_DIR/Nextcloud-FileServer" "deploy-lab.sh"

# PCs come last: they use DNS .20, route through the LAN proxy/firewall path,
# mount the web CA when present, derive mail from LDAP login, and reach Nextcloud
# once the file server is running.
run_script_step 8 "Levantando PC1 y PC2..." "$ROOT_DIR/PCs" "desplegar.sh"

echo -e "${BLUE}==========================================================${NC}"
echo -e "${GREEN}    INFRAESTRUCTURA COMPLETA DESPLEGADA Y OPERATIVA       ${NC}"
echo -e "${BLUE}==========================================================${NC}"
echo -e "${YELLOW}Servicios desplegados:${NC}"
echo -e "  - Firewall y Web Proxy"
echo -e "  - Web Server HTTPS"
echo -e "  - DNS master interno y DNS slave externo"
echo -e "  - LDAP y phpLDAPadmin"
echo -e "  - Mail Server y Mail Relay"
echo -e "  - Servidor de Archivos Nextcloud"
echo -e "  - PC1 y PC2"
echo -e "${YELLOW}Validación de red:${NC}"
echo -e "  ./unit-tests.sh/test-connectivity.sh"
echo -e "${BLUE}==========================================================${NC}"
