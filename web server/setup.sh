#!/bin/bash
# setup.sh
set -euo pipefail

# Colores para que se vea bacano
GREEN='\033[0;32m'
NC='\033[0m'

command -v docker >/dev/null 2>&1 || { echo "Docker no está instalado. Instala Docker antes de continuar."; exit 1; }
command -v docker-compose >/dev/null 2>&1 || { echo "docker-compose no está instalado. Instala docker-compose antes de continuar."; exit 1; }

echo -e "${GREEN}[1/4] Instalando dependencias de seguridad (mkcert)...${NC}"
sudo apt update && sudo apt install -y libnss3-tools wget
if [ ! -f /usr/local/bin/mkcert ]; then
    sudo wget --https-only -q -O /usr/local/bin/mkcert https://github.com/FiloSottile/mkcert/releases/download/v1.4.4/mkcert-v1.4.4-linux-amd64
    sudo chmod +x /usr/local/bin/mkcert
fi

echo -e "${GREEN}[2/4] Generando Certificados SSL Locales...${NC}"
mkdir -p certs

# Generamos el certificado para el dominio público del laboratorio y la IP DMZ.
mkcert -install
mkcert www.eltiempo.com eltiempo.com 172.16.50.10
mv www.eltiempo.com+2.pem certs/server.crt
mv www.eltiempo.com+2-key.pem certs/server.key

# Exportamos la CA local para que PC1/PC2 la monten y confíen en HTTPS.
cp "$(mkcert -CAROOT)/rootCA.pem" certs/lab-ca.crt

echo -e "${GREEN}[3/4] Limpiando contenedores previos...${NC}"
docker-compose down 2>/dev/null || true

echo -e "${GREEN}[4/4] Levantando Apache en la DMZ Pública...${NC}"
docker-compose up -d

echo -e "${GREEN}✅ ¡TODO LISTO!${NC}"
echo -e "🔗 Accede vía: https://172.16.50.10"
