#!/bin/bash

echo "Limpiando ambiente..."
docker-compose down --remove-orphans
docker network prune -f

# Colores para la terminal
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo -e "${BLUE}>>> Iniciando despliegue de infraestructura de red...${NC}"

# 1. Limpieza de seguridad
echo -e "${GREEN}[1/4] Limpiando contenedores y redes antiguas...${NC}"
# Esto evita el error de "Address already in use"
docker-compose down --remove-orphans
docker network prune -f

# 2. Construcción y levantamiento
echo -e "${GREEN}[2/4] Construyendo imágenes y levantando el Firewall...${NC}"
# --build asegura que el Dockerfile no se use vacío
docker-compose up --build -d

# 3. Verificación de carga de reglas
echo -e "${GREEN}[3/4] Verificando la carga de nftables...${NC}"
sleep 2 # Esperamos a que el contenedor termine de subir
docker exec -it fw-ubuntu nft list ruleset > /dev/null

if [ $? -eq 0 ]; then
    echo -e "${BLUE}Reglas de nftables cargadas correctamente.${NC}"
else
    echo -e "${RED}Error: Las reglas no se cargaron. Revisa tu nftables.conf${NC}"
fi

# 4. Resumen de interfaces
echo -e "${GREEN}[4/4] Configuración de red actual del Firewall:${NC}"
docker exec -it fw-ubuntu ip -brief addr
echo -e "${BLUE}>>> Todo listo. El firewall está operando en las zonas LAN, DMZ y WAN.${NC}"
