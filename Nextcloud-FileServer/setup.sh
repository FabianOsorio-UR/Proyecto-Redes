#!/bin/bash
# =============================================================
# Script de configuracion inicial del servidor Nextcloud
# Ejecutar como root en Ubuntu 22.04 LTS limpio
# =============================================================
set -euo pipefail

[[ $EUID -ne 0 ]] && { echo "ERROR: Ejecutar como root (sudo ./setup.sh)"; exit 1; }

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"; }

log "=== Iniciando configuracion del servidor Nextcloud ==="

# -- 1. Actualizar el sistema --------------------------------
log "Actualizando el sistema..."
apt update && apt upgrade -y

# -- 2. Instalar dependencias --------------------------------
log "Instalando dependencias..."
apt install -y curl gnupg2 ca-certificates lsb-release \
    apt-transport-https software-properties-common \
    fail2ban net-tools ufw openssl

# -- 3. Instalar Docker --------------------------------------
log "Instalando Docker..."
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | \
    gpg --dearmor -o /etc/apt/keyrings/docker.gpg
chmod a+r /etc/apt/keyrings/docker.gpg

echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
  https://download.docker.com/linux/ubuntu \
  $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
  tee /etc/apt/sources.list.d/docker.list > /dev/null

apt update
apt install -y docker-ce docker-ce-cli containerd.io \
    docker-buildx-plugin docker-compose-plugin

systemctl enable docker
systemctl start docker
log "Docker instalado correctamente"

# -- 4. Crear estructura de directorios ----------------------
log "Creando estructura de directorios..."
mkdir -p /srv/nextcloud/{data,config,db,certs,nginx,logs}
mkdir -p /srv/backups/nextcloud
chmod 750 /srv/nextcloud/data
# uid=33 (www-data) es el usuario de Nextcloud dentro del contenedor
chown -R 33:33 /srv/nextcloud/data
chown -R 33:33 /srv/nextcloud/config

# -- 4b. Copiar proyecto a /opt/nextcloud --------------------
log "Copiando proyecto a /opt/nextcloud..."
mkdir -p /opt/nextcloud
cp "$SCRIPT_DIR/docker-compose.yml" /opt/nextcloud/
[ -f "$SCRIPT_DIR/.env" ] && cp "$SCRIPT_DIR/.env" /opt/nextcloud/

# Cargar variables para uso en el resto del script
# shellcheck source=/dev/null
source /opt/nextcloud/.env

# -- 5. Copiar configuracion de Nginx ------------------------
log "Copiando configuracion de Nginx..."
cp "$SCRIPT_DIR/nginx/nextcloud.conf" /srv/nextcloud/nginx/nextcloud.conf

# -- 6. Generar certificado SSL ------------------------------
log "Generando certificado SSL..."
if [ ! -f /srv/nextcloud/certs/nextcloud.crt ]; then
    CERT_CN=""
    SAN=""
    for domain in $NEXTCLOUD_TRUSTED_DOMAINS; do
        if [[ $domain =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            [[ -z "$CERT_CN" ]] && CERT_CN="$domain"
            SAN="${SAN:+$SAN,}IP:$domain"
        else
            [[ -z "$CERT_CN" ]] && CERT_CN="$domain"
            SAN="${SAN:+$SAN,}DNS:$domain"
        fi
    done
    openssl req -x509 -nodes -days 3650 -newkey rsa:4096 \
        -keyout /srv/nextcloud/certs/nextcloud.key \
        -out /srv/nextcloud/certs/nextcloud.crt \
        -subj "/CN=${CERT_CN:-nextcloud}" \
        -addext "subjectAltName=${SAN}" \
        2>/dev/null
    chmod 600 /srv/nextcloud/certs/nextcloud.key
    log "Certificado SSL generado correctamente"
else
    log "Certificado SSL ya existe, omitiendo generacion"
fi

# -- 7. Configurar Fail2ban ----------------------------------
log "Configurando Fail2ban..."
tee /etc/fail2ban/filter.d/nextcloud.conf << 'FAIL2BAN'
[Definition]
failregex = ^.*Login failed: '?.*'? \(Remote IP: '<HOST>'\).*$
            ^.*"remoteAddr":"<HOST>".*Trusted domain error.*$
ignoreregex =
FAIL2BAN

tee /etc/fail2ban/jail.d/nextcloud.conf << 'JAIL'
[nextcloud]
backend   = auto
enabled   = true
port      = 80,443
protocol  = tcp
filter    = nextcloud
maxretry  = 5
bantime   = 3600
findtime  = 600
logpath   = /srv/nextcloud/logs/nextcloud_access.log
            /srv/nextcloud/data/nextcloud.log
JAIL

systemctl enable fail2ban
systemctl restart fail2ban
log "Fail2ban configurado correctamente"

# -- 8. Configurar logrotate ---------------------------------
log "Configurando logrotate..."
tee /etc/logrotate.d/nextcloud << 'LOGROTATE'
/srv/nextcloud/logs/*.log {
    daily
    missingok
    rotate 14
    compress
    delaycompress
    notifempty
    sharedscripts
    postrotate
        docker kill --signal=USR1 nextcloud_proxy 2>/dev/null || true
    endscript
}
LOGROTATE
log "Logrotate configurado correctamente"

# -- 9. Configurar script de backup --------------------------
log "Configurando backup automatico..."
tee /usr/local/bin/nextcloud-backup.sh << 'BACKUP'
#!/bin/bash
set -euo pipefail
BACKUP_DIR="/srv/backups/nextcloud"
DATE=$(date +%Y%m%d_%H%M%S)
RETENTION_DAYS=30
LOG="/var/log/nextcloud-backup.log"
COMPOSE_DIR="/opt/nextcloud"

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG"; }

log "=== Inicio de backup ==="
mkdir -p "$BACKUP_DIR"

log "Activando modo mantenimiento..."
cd "$COMPOSE_DIR"
docker compose exec --user www-data nextcloud php occ maintenance:mode --on

log "Backup de base de datos..."
source "$COMPOSE_DIR/.env"
docker compose exec -T db mariadb-dump \
    -u root -p"${MYSQL_ROOT_PASSWORD}" \
    --single-transaction nextcloud \
    > "$BACKUP_DIR/db_${DATE}.sql"

log "Comprimiendo datos..."
tar -czf "$BACKUP_DIR/data_${DATE}.tar.gz" \
    /srv/nextcloud/data \
    /srv/nextcloud/config \
    /srv/nextcloud/nginx \
    /opt/nextcloud/docker-compose.yml

log "Desactivando modo mantenimiento..."
docker compose exec --user www-data nextcloud php occ maintenance:mode --off

log "Eliminando backups antiguos..."
find "$BACKUP_DIR" -name "*.sql" -mtime +"$RETENTION_DAYS" -delete
find "$BACKUP_DIR" -name "*.tar.gz" -mtime +"$RETENTION_DAYS" -delete

log "=== Backup completado ==="
BACKUP

chmod 700 /usr/local/bin/nextcloud-backup.sh
chown root:root /usr/local/bin/nextcloud-backup.sh

# Programar en cron (evitar duplicados en re-ejecucion)
if ! crontab -l 2>/dev/null | grep -q 'nextcloud-backup'; then
    (crontab -l 2>/dev/null; echo "0 2 * * * /usr/local/bin/nextcloud-backup.sh >> /var/log/nextcloud-backup.log 2>&1") | crontab -
    log "Backup programado diariamente a las 2:00 AM"
else
    log "Cron de backup ya existe, omitiendo"
fi

# -- 10. Levantar contenedores --------------------------------
log "Descargando imagenes actualizadas..."
cd /opt/nextcloud
docker compose pull

log "Levantando contenedores..."
docker compose up -d
log "Contenedores iniciados correctamente"

# -- 11. Mensaje final ----------------------------------------
echo ""
echo "============================================="
echo "  Configuracion completada exitosamente"
echo "============================================="
echo ""
echo "ACCESO:"
echo "  URL:    ${NEXTCLOUD_URL}"
echo "  Admin:  ${NEXTCLOUD_ADMIN_USER}"
echo ""
echo "NOTA: Certificado SSL auto-firmado."
echo "      Acepta la excepcion de seguridad en el navegador."
echo "============================================="
