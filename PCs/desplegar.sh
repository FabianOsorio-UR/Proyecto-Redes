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

configure_thunderbird_profile() {
    CONTAINER="$1"
    EMAIL="$2"
    IMAP_USER="$3"
    SMTP_USER="$4"

    echo -e "${GREEN}[✔] Configurando Thunderbird en $CONTAINER para $EMAIL...${NC}"

    docker exec "$CONTAINER" bash -c "
set -e

BASE_DIR='/root/.thunderbird'
mkdir -p \"\$BASE_DIR\"

# Si Thunderbird ya creo profiles.ini, detectar el perfil activo real.
# Thunderbird a veces ignora default-release y usa un perfil tipo xxxxx.default-default.
if [ -f \"\$BASE_DIR/profiles.ini\" ]; then
    ACTIVE_PROFILE=\$(awk '
        /^\\[Install/ {in_install=1; next}
        /^\\[/ && in_install {in_install=0}
        in_install && /^Default=/ {print substr(\$0,9)}
    ' \"\$BASE_DIR/profiles.ini\" | tail -n 1)

    if [ -z \"\$ACTIVE_PROFILE\" ]; then
        ACTIVE_PROFILE=\$(awk '
            /^\\[Profile/ {in_profile=1; path=\"\"; def=\"\"; next}
            /^\\[/ && in_profile {
                if (def==\"1\" && path!=\"\") print path
                in_profile=0
            }
            in_profile && /^Path=/ {path=substr(\$0,6)}
            in_profile && /^Default=1/ {def=\"1\"}
            END {
                if (in_profile && def==\"1\" && path!=\"\") print path
            }
        ' \"\$BASE_DIR/profiles.ini\" | tail -n 1)
    fi

    if [ -z \"\$ACTIVE_PROFILE\" ]; then
        ACTIVE_PROFILE='default-release'
    fi
else
    ACTIVE_PROFILE='default-release'
fi

PROFILE_DIR=\"\$BASE_DIR/\$ACTIVE_PROFILE\"
mkdir -p \"\$PROFILE_DIR\"

# Forzar que Thunderbird use el perfil activo detectado.
cat > \"\$BASE_DIR/profiles.ini\" <<EOF
[Profile0]
Name=default-release
IsRelative=1
Path=\$ACTIVE_PROFILE
Default=1

[General]
StartWithLastProfile=1
Version=2

[InstallFDC34C9F024745EB]
Default=\$ACTIVE_PROFILE
Locked=1
EOF

# Escribir configuracion completa en el perfil que Thunderbird realmente usa.
cat > \"\$PROFILE_DIR/prefs.js\" <<EOF
user_pref(\"mail.account.account1.identities\", \"id1\");
user_pref(\"mail.account.account1.server\", \"server1\");

user_pref(\"mail.account.account2.server\", \"server2\");

user_pref(\"mail.accountmanager.accounts\", \"account1,account2\");
user_pref(\"mail.accountmanager.defaultaccount\", \"account1\");
user_pref(\"mail.accountmanager.localfoldersserver\", \"server2\");

user_pref(\"mail.identity.id1.fullName\", \"$IMAP_USER\");
user_pref(\"mail.identity.id1.useremail\", \"$EMAIL\");
user_pref(\"mail.identity.id1.smtpServer\", \"smtp1\");

user_pref(\"mail.server.server1.hostname\", \"192.168.100.40\");
user_pref(\"mail.server.server1.name\", \"$EMAIL\");
user_pref(\"mail.server.server1.port\", 143);
user_pref(\"mail.server.server1.socketType\", 2);
user_pref(\"mail.server.server1.type\", \"imap\");
user_pref(\"mail.server.server1.userName\", \"$IMAP_USER\");
user_pref(\"mail.server.server1.login_at_startup\", true);
user_pref(\"mail.server.server1.check_new_mail\", true);
user_pref(\"mail.server.server1.check_time\", 1);

user_pref(\"mail.server.server2.hostname\", \"Local Folders\");
user_pref(\"mail.server.server2.name\", \"Local Folders\");
user_pref(\"mail.server.server2.type\", \"none\");
user_pref(\"mail.server.server2.userName\", \"nobody\");

user_pref(\"mail.smtp.defaultserver\", \"smtp1\");
user_pref(\"mail.smtpserver.smtp1.authMethod\", 3);
user_pref(\"mail.smtpserver.smtp1.description\", \"Relay SMTP empresa.local\");
user_pref(\"mail.smtpserver.smtp1.hostname\", \"172.16.50.30\");
user_pref(\"mail.smtpserver.smtp1.port\", 587);
user_pref(\"mail.smtpserver.smtp1.try_ssl\", 2);
user_pref(\"mail.smtpserver.smtp1.username\", \"$SMTP_USER\");
user_pref(\"mail.smtpservers\", \"smtp1\");

user_pref(\"mail.startup.enabledMailCheckOnce\", true);
user_pref(\"mailnews.start_page.enabled\", false);
user_pref(\"app.update.enabled\", false);
EOF

# Limpiar cache IMAP local para evitar buzones trabados.
rm -rf \"\$PROFILE_DIR/ImapMail\" || true

chown -R root:root \"\$BASE_DIR\"

echo \"[OK] Thunderbird configurado en \$PROFILE_DIR para $EMAIL\"
"
}


echo -e "${GREEN}[✔] Preconfigurando cuentas de Thunderbird...${NC}"

configure_thunderbird_profile \
    "PC1" \
    "usuario1@empresa.local" \
    "usuario1" \
    "usuario1@empresa.local"

configure_thunderbird_profile \
    "PC2" \
    "usuario2@empresa.local" \
    "usuario2" \
    "usuario2@empresa.local"

echo -e "${BLUE}------------------------------------------------${NC}"
echo -e "${GREEN}¡Despliegue completado con éxito!${NC}"
echo -e "${BLUE}PC1 (Kali):${NC} http://localhost:6080/vnc.html"
echo -e "${BLUE}PC2 (Ubuntu):${NC} http://localhost:6081/vnc.html"
echo -e "${BLUE}Thunderbird PC1 persistente:${NC} volumen pc1_thunderbird"
echo -e "${BLUE}Thunderbird PC2 persistente:${NC} volumen pc2_thunderbird"
echo -e "${BLUE}------------------------------------------------${NC}"
