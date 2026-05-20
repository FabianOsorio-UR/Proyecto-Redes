# 📁 Servidor de Archvios Nextcloud 

Servidor de archivos seguro desplegado con **Nextcloud**, **MariaDB** y **Nginx** como reverse proxy, todo dentro de un contenedor en **Docker** donde se maneja exclusivamente el almacenamiento y gestión de archivos dentro del segmento `192.168.100.0/24`.

---

## ¿Qué se está desplegando?

| Componente | Imagen | Rol |
|---|---|---|
| `nextcloud_app` | `nextcloud:28-apache` | Servidor de archivos |
| `nextcloud_db` | `mariadb:10.11` | Base de datos |
| `nextcloud_proxy` | `nginx:alpine` | Reverse proxy + TLS |

**Dirección IP fija del servidor:** `192.168.100.40`
**Acceso:** `https://192.168.100.40`

Toda la configuración es persistente: los datos, la base de datos y la configuración de Nextcloud viven en el host bajo `/srv/nextcloud/` y sobreviven reinicios o recreaciones de contenedores.

---

## Estructura del repositorio

```
Nextcloud-FileServer/
├── docker-compose.yml       # Orquestación de los tres contenedores
├── setup.sh                 # Configuración inicial del SO (ejecutar una vez)
├── .env.example             # Plantilla de variables de entorno
├── .gitignore               # Excluye .env, certificados y datos sensibles
└── nginx/
    └── nextcloud.conf       # Configuración del reverse proxy con TLS
```

---

## Cómo setearlo (despliegue desde cero)

> **Requisito:** Ubuntu 22.04, con acceso a Internet y permisos de root.

### 1. Clonar el repositorio

```bash
git clone https://github.com/<org>/<repo>.git
cd <repo>/Nextcloud-FileServer
```

### 2. Ejecutar el script de configuración del SO

```bash
bash setup.sh
```

Esto instala y configura automáticamente:
- Docker Engine y Docker Compose
- Fail2ban con filtro específico para Nextcloud
- Estructura de directorios en `/srv/nextcloud/`
- Script de backup automático (cron diario a las 2:00 AM)

### 3. Crear el archivo de variables de entorno

```bash
cp .env.example .env
nano .env
```

Reemplaza todos los valores `CAMBIA_ESTE_VALOR` con contraseñas seguras. Para generarlas:

```bash
openssl rand -base64 32
```

> ⚠️ El archivo `.env` nunca debe subirse al repositorio. Ya está en `.gitignore`.

### 4. Configurar la IP estática del servidor

Edita el archivo de red:

```bash
nano /etc/netplan/00-installer-config.yaml
```

```yaml
network:
  version: 2
  ethernets:
    enp0s3:
      dhcp4: false
      addresses:
        - 192.168.100.40/24
      routes:
        - to: default
          via: 192.168.100.1
      nameservers:
        addresses:
          - 8.8.8.8
          - 1.1.1.1
```

```bash
chmod 600 /etc/netplan/00-installer-config.yaml
netplan apply
```

> ⚠️ Al aplicar la IP estática se pierde la conexión a Internet. Asegúrate de haber completado los pasos 1–3 antes de este punto.

### 5. Generar el certificado SSL autofirmado

```bash
openssl req -x509 -nodes -days 3650 -newkey rsa:4096 \
    -keyout /srv/nextcloud/certs/nextcloud.key \
    -out /srv/nextcloud/certs/nextcloud.crt \
    -subj "/C=CO/ST=Bogota/L=Bogota/O=InfraestructuraSegura/CN=192.168.100.40" \
    -addext "subjectAltName=IP:192.168.100.40"

chmod 400 /srv/nextcloud/certs/nextcloud.key
chmod 444 /srv/nextcloud/certs/nextcloud.crt
```

### 6. Levantar los contenedores

```bash
cd /opt/nextcloud   # o la carpeta donde está el docker-compose.yml
docker compose up -d
docker compose ps   # verificar que los tres contenedores estén Up
```

### 7. Configuración post-despliegue de Nextcloud

```bash
docker compose exec --user www-data nextcloud \
    php occ config:system:set trusted_domains 0 --value='192.168.100.40'

docker compose exec --user www-data nextcloud \
    php occ config:system:set overwrite.cli.url --value='https://192.168.100.40'

docker compose exec --user www-data nextcloud \
    php occ config:system:set forcessl --value='true' --type=boolean

docker compose exec --user www-data nextcloud \
    php occ config:system:set logtimezone --value='America/Bogota'

docker compose exec --user www-data nextcloud \
    php occ config:system:set loglevel --value='2' --type=integer
```

### 8. Verificar que Nextcloud responde

```bash
curl -sk https://192.168.100.40/status.php
```

---

## Seguridad implementada

### HTTPS obligatorio
Todo el tráfico pasa por Nginx con TLS 1.2/1.3. El servidor bloquea conexiones HTTP redirigiendo automáticamente a HTTPS. El parámetro `forcessl` en Nextcloud refuerza esto a nivel de aplicación.

### Cabeceras HTTP de seguridad
Nginx aplica las siguientes cabeceras en cada respuesta:

| Cabecera | Propósito |
|---|---|
| `Strict-Transport-Security` | Fuerza HTTPS en el navegador |
| `X-Frame-Options: SAMEORIGIN` | Previene clickjacking |
| `X-Content-Type-Options: nosniff` | Previene MIME sniffing |
| `X-XSS-Protection` | Protección básica contra XSS |
| `Referrer-Policy: no-referrer` | Limita fuga de información |

### Fail2ban
Monitorea los logs de acceso de Nginx y el log interno de Nextcloud. Bloquea IPs que fallen 5 intentos de login en 10 minutos durante 1 hora.

```
maxretry  = 5
findtime  = 600   # 10 minutos
bantime   = 3600  # 1 hora
```

### Certificado SSL autofirmado
Apropiado para red interna. El navegador mostrará una advertencia la primera vez — esto es esperado y no indica un fallo de seguridad. Para eliminar la advertencia, instala `nextcloud.crt` como certificado de confianza en cada equipo de la red.

### Aislamiento de contenedores
Los tres contenedores operan en una red Docker interna (`nextcloud_internal`). Desde fuera, solo Nginx expone los puertos 80 y 443 vinculados a la IP `192.168.100.40`. La base de datos y Nextcloud no son accesibles directamente desde la red.

### Persistencia y permisos
Los datos de usuarios (`/srv/nextcloud/data/`) tienen permisos `750`. Las claves privadas SSL tienen permisos `400`.

---

## Qué puede hacer este servidor

- **Almacenamiento de archivos** — subir, descargar, organizar archivos desde el navegador o cliente de escritorio Nextcloud
- **Gestión de usuarios y grupos** — crear usuarios, asignar roles y cuotas de almacenamiento
- **Carpetas compartidas** — compartir directorios entre grupos con permisos configurables (lectura, escritura, compartir)
- **Límite de subida** — hasta 10 GB por archivo (configurable en `.env`)
- **Backup automático** — snapshot diario de datos y base de datos en `/srv/backups/nextcloud/`, retención de 30 días

### Gestión de usuarios (CLI)

```bash
# Crear usuario
docker compose exec --user www-data nextcloud \
    php occ user:add --display-name="Nombre Apellido" nombreusuario

# Listar usuarios
docker compose exec --user www-data nextcloud php occ user:list

# Resetear contraseña
docker compose exec --user www-data nextcloud \
    php occ user:resetpassword nombreusuario
```
