#!/bin/bash
# =============================================================
# Script de configuracion inicial del servidor Nextcloud
# Ejecutar como root en Ubuntu 22.04 LTS limpio
# =============================================================
set -euo pipefail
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
    fail2ban net-tools ufw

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

# -- 4b. Copiar proyecto a /opt/nextcloud --------------------
log "Copiando proyecto a /opt/nextcloud..."
mkdir -p /opt/nextcloud
cp "$SCRIPT_DIR/docker-compose.yml" /opt/nextcloud/
[ -f "$SCRIPT_DIR/.env" ] && cp "$SCRIPT_DIR/.env" /opt/nextcloud/

# -- 5. Copiar configuracion de Nginx ------------------------
log "Copiando configuracion de Nginx..."
cp nginx/nextcloud.conf /srv/nextcloud/nginx/nextcloud.conf

# -- 6. Configurar Fail2ban ----------------------------------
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

# -- 7. Configurar script de backup --------------------------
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

# Programar en cron
(crontab -l 2>/dev/null; echo "0 2 * * * /usr/local/bin/nextcloud-backup.sh >> /var/log/nextcloud-backup.log 2>&1") | crontab -
log "Backup programado diariamente a las 2:00 AM"

# -- 8. Mensaje final ----------------------------------------
echo ""
echo "============================================="
echo "  Configuracion completada exitosamente"
echo "============================================="
echo ""
echo "SIGUIENTES PASOS:"
echo "1. Genera el certificado SSL con tu IP:"
echo "   openssl req -x509 -nodes -days 3650 -newkey rsa:4096 \\"
echo "       -keyout /srv/nextcloud/certs/nextcloud.key \\"
echo "       -out /srv/nextcloud/certs/nextcloud.crt \\"
echo "       -subj \"/CN=192.168.100.30\" \\"
echo "       -addext \"subjectAltName=IP:192.168.100.30\""
echo "2. Edita /opt/nextcloud/.env con tus credenciales reales."
echo "3. Levanta los contenedores:"
echo "   cd /opt/nextcloud && docker compose up -d"
echo "============================================="
