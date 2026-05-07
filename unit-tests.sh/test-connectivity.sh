#!/bin/bash

# Colores para la terminal
GREEN='\033[0;32m'
RED='\033[0;31m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${BLUE}==========================================================${NC}"
echo -e "${BLUE}   TEST DE CONECTIVIDAD: REVERSE-PROXY & FIREWALL         ${NC}"
echo -e "${BLUE}==========================================================${NC}"

# 1. Verificar si los contenedores necesarios están corriendo
check_container() {
    if [ "$(docker inspect -f '{{.State.Running}}' $1 2>/dev/null)" != "true" ]; then
        echo -e "${RED}[!] Error: El contenedor $1 no está iniciado.${NC}"
        return 1
    fi
    return 0
}

check_container "fw-ubuntu" || exit 1
check_container "web-proxy" || exit 1

# Detectar el nombre real de la red LAN
LAN_NETWORK=$(docker network ls --format "{{.Name}}" | grep "lan_net" | head -n 1)

if [ -z "$LAN_NETWORK" ]; then
    echo -e "${RED}[!] Error: No se encontró ninguna red que contenga 'lan_net'.${NC}"
    exit 1
fi

echo -e "${YELLOW}[*] Usando red: $LAN_NETWORK${NC}"
echo -e "${YELLOW}[*] Iniciando contenedor tester en la red LAN...${NC}"

# 2. Ejecutar las pruebas desde un contenedor Alpine temporal en la LAN
docker run --rm --network "$LAN_NETWORK" alpine:latest sh -c "
    apk add --no-cache curl > /dev/null 2>&1
    
    echo ''
    echo '----------------------------------------------------------'
    echo 'PRUEBA 1: Acceso al Web Server a través del PROXY (.10)'
    echo 'Resultado esperado: HTTP 200 OK (o respuesta del servidor)'
    echo '----------------------------------------------------------'
    if curl -I -s --connect-timeout 5 http://220.200.20.10 | grep -q 'HTTP/'; then
        echo 'SUCCESS: El Proxy respondió correctamente.'
    else
        echo 'FAILURE: No se pudo alcanzar el Proxy.'
    fi

    echo ''
    echo '----------------------------------------------------------'
    echo 'PRUEBA 2: Acceso DIRECTO al Web Server en DMZ (.50.10)'
    echo 'Resultado esperado: BLOQUEO (Timeout o Error de conexión)'
    echo '----------------------------------------------------------'
    CURL_OUTPUT=\$(curl -I -s --connect-timeout 5 http://172.16.50.10 2>&1)
    if [ \$? -ne 0 ]; then
        echo 'SUCCESS: El Firewall bloqueó el acceso o el servidor no es alcanzable.'
        echo \"Detalle del error: \$CURL_OUTPUT\"
    else
        echo 'FAILURE: ¡Peligro! El tráfico directo fue PERMITIDO.'
    fi
"

echo -e "${BLUE}==========================================================${NC}"
echo -e "${BLUE}                PRUEBAS FINALIZADAS                       ${NC}"
echo -e "${BLUE}==========================================================${NC}"
