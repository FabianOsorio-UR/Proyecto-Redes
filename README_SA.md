# 📁 Servidor de Archivos Nextcloud 

Servidor de archivos seguro desplegado con **Nextcloud**, **MariaDB** y **Nginx** como reverse proxy, todo dentro de un contenedor en **Docker**. Opera dentro de la **DMZ Privada (Granja de Servidores)** de la infraestructura de red del proyecto, encargándose exclusivamente del almacenamiento centralizado y la gestión de archivos internos.

---

## 1. Resumen Ejecutivo

### ¿De qué se encarga este microservicio?

El servidor de archivos provee almacenamiento centralizado de archivos para los usuarios de la red interna. Permite subir, descargar, organizar y compartir archivos desde el navegador, contando con gestión de usuarios, grupos y permisos de acceso.

### Posición en el esquema de red

Este servidor vive en la **DMZ Privada (`192.168.100.0/24`)**, la zona de mayor protección de la infraestructura. No tiene acceso directo desde Internet ni desde la LAN de usuarios sin pasar por el Firewall.

```
Internet/WAN
     │
     ▼
 [Firewall fw-ubuntu]  ←── nftables / Default Drop
     │
     ├──► LAN (220.200.20.0/24)
     │       └── Web Proxy (.10) ──► PC1 / PC2
     │
     ├──► DMZ Pública (172.16.50.0/24)
     │       ├── Web Server (.10)
     │       ├── DNS Externo (.20)
     │       └── Mail Relay (.30)
     │
     └──► DMZ Privada (192.168.100.0/24)
             ├── LDAP Server (.10)
             ├── DNS Interno (.20)
             ├── FILE SERVER (.30)  ◄── somos nosotros :D
             └── Mail Server (.40)
```

| Parámetro | Valor |
|---|---|
| IP del servidor | `192.168.100.30` |
| Máscara | `255.255.255.0` |
| Gateway | `192.168.100.1` (Firewall) |
| Acceso | `https://192.168.100.30` |

### Comunicación con otros microservicios

El Firewall es el único nodo que enruta tráfico hacia y desde este servidor. No existe comunicación directa entre el File Server y otros servicios de la DMZ Privada ni de la LAN.

| Nodo | Dirección | Tipo de comunicación |
|---|---|---|
| **Firewall** (`192.168.100.1`) | Bidireccional | Gateway — todo el tráfico entra y sale por aquí |
| **LDAP Server** (`192.168.100.10`) | — | Sin comunicación directa configurada actualmente |
| **PCs de usuarios** (`220.200.20.x`) | Entrante (vía FW) | Acceso web al servidor de archivos |

> El Firewall solo permite el tráfico explícitamente autorizado hacia este servidor. Las PCs no tienen acceso directo ya que el tráfico pasa obligatoriamente por el Firewall.

---

## 2. Parte Técnica

### Componentes desplegados

| Contenedor | Imagen | Rol |
|---|---|---|
| `nextcloud_app` | `nextcloud:28-apache` | Aplicación de servidor de archivos |
| `nextcloud_db` | `mariadb:10.11` | Base de datos relacional |
| `nextcloud_proxy` | `nginx:alpine` | Reverse proxy con terminación TLS |

Los tres contenedores operan en una red Docker interna (`nextcloud_internal`). Solo Nginx expone puertos hacia el exterior, vinculados exclusivamente a `192.168.100.30`.

### Persistencia de datos

Toda la configuración y los datos sobreviven reinicios y recreaciones de contenedores mediante bind mounts en el host:

| Ruta en el host | Contenido |
|---|---|
| `/srv/nextcloud/data/` | Archivos de usuarios |
| `/srv/nextcloud/config/` | Configuración de Nextcloud (`config.php`) |
| `/srv/nextcloud/db/` | Base de datos MariaDB |
| `/srv/nextcloud/certs/` | Certificado y clave SSL |
| `/srv/nextcloud/nginx/` | Configuración de Nginx |
| `/srv/nextcloud/logs/` | Logs de acceso y errores de Nginx |

### Estructura del repositorio

```
Nextcloud-FileServer/
├── docker-compose.yml       # Orquestación de los tres contenedores
├── setup.sh                 # Configuración inicial del SO (ejecutar una sola vez)
├── .env.example             # Plantilla de variables de entorno sin valores reales
├── .gitignore               # Excluye .env, certificados y claves del repositorio
└── nginx/
    └── nextcloud.conf       # Configuración del reverse proxy con TLS
```

### Descripción de archivos de configuración

**`docker-compose.yml`**
Define los tres servicios, sus imágenes versionadas, los bind mounts de persistencia, las variables de entorno (referenciadas desde `.env`) y la red interna Docker. Los puertos de Nginx están vinculados a `192.168.100.30` para que no sean accesibles desde otras interfaces.

**`nginx/nextcloud.conf`**
Configura el reverse proxy con dos bloques server:
- Puerto 80 → redirección permanente a HTTPS (301)
- Puerto 443 → proxy hacia `nextcloud:80` con TLS 1.2/1.3, cabeceras de seguridad HTTP y timeouts extendidos para transferencias grandes (hasta 10 GB)

**`.env.example`**
Plantilla con las variables requeridas para el despliegue: credenciales de MariaDB, usuario admin de Nextcloud, dominio de confianza y límites de PHP. Los valores reales van en `.env` (excluido del repositorio).

**`setup.sh`**
Script de inicialización del SO. Se ejecuta una sola vez en un Ubuntu limpio e instala Docker, crea la estructura de directorios, configura Fail2ban y programa el backup automático en cron.

---

### Guía de despliegue

> **Requisito:** Ubuntu con acceso a Internet y permisos de root. Completar los pasos 1–3 **antes** de configurar la IP estática, ya que al asignarla se pierde la conexión a Internet.

**Paso 1 — Clonar el repositorio**
```bash
git clone https://github.com/<org>/<repo>.git
cd <repo>/Nextcloud-FileServer
```

**Paso 2 — Ejecutar el script de configuración del SO**
```bash
bash setup.sh
```
Instala Docker, Fail2ban, crea directorios y configura el backup automático.

**Paso 3 — Crear el archivo de variables de entorno**
```bash
cp .env.example .env
nano .env
```
Generar contraseñas seguras con:
```bash
openssl rand -base64 32
```
> ⚠️ `.env` nunca debe subirse al repositorio. Ya está en `.gitignore`.

**Paso 4 — Configurar la IP estática**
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
        - 192.168.100.30/24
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

**Paso 5 — Generar el certificado SSL autofirmado**
```bash
openssl req -x509 -nodes -days 3650 -newkey rsa:4096 \
    -keyout /srv/nextcloud/certs/nextcloud.key \
    -out /srv/nextcloud/certs/nextcloud.crt \
    -subj "/C=CO/ST=Bogota/L=Bogota/O=InfraestructuraSegura/CN=192.168.100.30" \
    -addext "subjectAltName=IP:192.168.100.30"

chmod 400 /srv/nextcloud/certs/nextcloud.key
chmod 444 /srv/nextcloud/certs/nextcloud.crt
```

**Paso 6 — Levantar los contenedores**
```bash
docker compose up -d
docker compose ps   # los tres contenedores deben estar en estado Up
```

**Paso 7 — Configuración post-despliegue**
```bash
docker compose exec --user www-data nextcloud \
    php occ config:system:set trusted_domains 0 --value='192.168.100.30'

docker compose exec --user www-data nextcloud \
    php occ config:system:set overwrite.cli.url --value='https://192.168.100.30'

docker compose exec --user www-data nextcloud \
    php occ config:system:set forcessl --value='true' --type=boolean

docker compose exec --user www-data nextcloud \
    php occ config:system:set logtimezone --value='America/Bogota'

docker compose exec --user www-data nextcloud \
    php occ config:system:set loglevel --value='2' --type=integer
```

**Paso 8 — Verificar que Nextcloud responde**
```bash
curl -sk https://192.168.100.30/status.php
# Respuesta esperada:
# {"installed":true,"maintenance":false,"needsDbUpgrade":false}
```

---

## 3. Seguridad Implementada

### 3.1 HTTPS obligatorio con TLS 1.2/1.3

Por defecto Nextcloud con Apache expone HTTP en el puerto 80 sin cifrado. Nginx actúa como reverse proxy y termina TLS antes de pasar el tráfico a Nextcloud. El bloque HTTP (puerto 80) solo emite una redirección 301 a HTTPS. Adicionalmente, el parámetro `forcessl = true` en `config.php` de Nextcloud refuerza el HTTPS a nivel de aplicación.

**Archivo:** `nginx/nextcloud.conf`
```nginx
server {
    listen 80;
    server_name _;
    return 301 https://$host$request_uri;   # fuerza HTTPS
}

server {
    listen 443 ssl;
    ssl_protocols TLSv1.2 TLSv1.3;          # deshabilita TLS 1.0 y 1.1
    ssl_ciphers ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:...;
    ssl_prefer_server_ciphers off;
    ...
}
```

---

### 3.2 Cabeceras HTTP de seguridad

**Por defecto:** Nginx no envía cabeceras de seguridad HTTP.

**Qué se cambió:** Se agregaron en `nginx/nextcloud.conf`:

| Cabecera | Valor configurado | Qué previene |
|---|---|---|
| `Strict-Transport-Security` | `max-age=15768000; includeSubDomains; preload` | Fuerza HTTPS en el navegador (HSTS) |
| `X-Frame-Options` | `SAMEORIGIN` | Clickjacking — carga en iframes de otros dominios |
| `X-Content-Type-Options` | `nosniff` | MIME sniffing — ejecución de archivos con tipo incorrecto |
| `X-XSS-Protection` | `1; mode=block` | Reflejo básico de XSS en navegadores legacy |
| `Referrer-Policy` | `no-referrer` | Fuga de URLs internas en cabeceras Referer |

**Relación con OWASP Top 10:** Mitiga *A05:2021 – Security Misconfiguration* (ausencia de cabeceras de seguridad) y *A03:2021 – Injection* (XSS).

---

### 3.3 Fail2ban — Protección contra fuerza bruta

**Por defecto:** Nextcloud no tiene mecanismo de bloqueo de IPs por intentos fallidos.

**Qué se cambió:** Fail2ban instalado en el SO monitorea dos archivos de log:
- `/srv/nextcloud/logs/nextcloud_access.log` — logs de Nginx
- `/srv/nextcloud/data/nextcloud.log` — log interno de Nextcloud

**Archivo:** `/etc/fail2ban/jail.d/nextcloud.conf`
```ini
[nextcloud]
enabled   = true
maxretry  = 5       # por defecto era 3 en otros jails; se sube a 5 para reducir falsos positivos
bantime   = 3600    # 1 hora de bloqueo (por defecto fail2ban usa 600s)
findtime  = 600     # ventana de 10 minutos para contar intentos
```

**Archivo:** `/etc/fail2ban/filter.d/nextcloud.conf`
```ini
[Definition]
failregex = ^.*Login failed: '?.*'? \(Remote IP: '<HOST>'\).*$
            ^.*"remoteAddr":"<HOST>".*Trusted domain error.*$
```

**Relación con MITRE ATT&CK:** Contramedida para *T1110 – Brute Force* y *T1110.001 – Password Guessing*.

---

### 3.4 Aislamiento de contenedores en red Docker interna

**Por defecto:** Docker expone los puertos de los contenedores en todas las interfaces del host (`0.0.0.0`).

**Qué se cambió:** En `docker-compose.yml`, los puertos de Nginx están vinculados exclusivamente a `192.168.100.30`. MariaDB y Nextcloud no exponen ningún puerto al exterior — solo son alcanzables dentro de la red Docker interna `nextcloud_internal`.

```yaml
ports:
  - "192.168.100.30:80:80"    # solo accesible desde la IP del servidor
  - "192.168.100.30:443:443"
```

**Relación con MITRE ATT&CK:** Reduce la superficie de ataque frente a *T1046 – Network Service Discovery*.

---

### 3.5 Certificado SSL autofirmado con clave RSA 4096

**Por defecto:** Sin certificado — Nextcloud quedaría en HTTP.

**Qué se cambió:** Certificado autofirmado generado con RSA 4096 bits (el doble del mínimo recomendado de 2048) y validez de 10 años, emitido para la IP `192.168.100.30` con campo `subjectAltName` para compatibilidad con navegadores modernos.

Los permisos del certificado:
```bash
chmod 400 nextcloud.key   # solo root puede leer la clave privada
chmod 444 nextcloud.crt   # el certificado público es de solo lectura
```

**Relación con OWASP Top 10:** Mitiga *A02:2021 – Cryptographic Failures*.

---

### 3.6 Permisos de archivos restrictivos

**Por defecto:** Docker crea los directorios de datos con permisos `755`.

**Qué se cambió:** El directorio `/srv/nextcloud/data/` (archivos de usuarios) tiene permisos `750` — el grupo no tiene acceso de escritura y otros usuarios no tienen ningún acceso.

---

### 3.7 Backup automático con modo mantenimiento

**Por defecto:** Sin backup.

**Qué se cambió:** Script programado en cron a las 2:00 AM que activa el modo mantenimiento de Nextcloud antes del backup (para garantizar consistencia), exporta la base de datos con `mariadb-dump`, comprime datos y configuración en tar.gz, y elimina backups con más de 30 días de antigüedad.

---

## 4. Comportamiento Esperado

### Acceso web
- `http://192.168.100.30` → redirección automática a `https://192.168.100.30`
- `https://192.168.100.30` → interfaz de login de Nextcloud
- El navegador mostrará advertencia de certificado autofirmado en el primer acceso — esto es esperado. Aceptar el riesgo o instalar `nextcloud.crt` como certificado de confianza en el equipo cliente para eliminar la advertencia.

### Capacidades del servidor

| Funcionalidad | Descripción |
|---|---|
| Almacenamiento de archivos | Subir, descargar y organizar archivos desde el navegador |
| Gestión de usuarios y grupos | Crear usuarios, asignar roles y cuotas |
| Carpetas compartidas | Compartir directorios entre grupos con permisos configurables |
| Límite de subida | Hasta 10 GB por archivo (configurable en `.env`) |
| Backup automático | Snapshot diario en `/srv/backups/nextcloud/`, retención 30 días |

### Verificación del estado

```bash
# Estado de los contenedores
docker compose ps

# Nextcloud responde correctamente
curl -sk https://192.168.100.30/status.php

# Fail2ban activo
fail2ban-client status nextcloud

# Logs en tiempo real
docker compose logs -f
```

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

# Crear grupo y agregar usuario
docker compose exec --user www-data nextcloud php occ group:add nombre_grupo
docker compose exec --user www-data nextcloud \
    php occ group:adduser nombre_grupo nombreusuario
```

### Comportamiento frente a fallos

| Situación | Comportamiento |
|---|---|
| Reinicio del host | Los contenedores se levantan automáticamente (`restart: unless-stopped`) |
| 5 intentos de login fallidos desde una IP | Fail2ban bloquea esa IP por 1 hora |
| Contenedor `nextcloud_db` no disponible | `nextcloud_app` no arranca (depende de healthcheck de la DB) |
| Certificado vencido | El navegador bloqueará el acceso — regenerar con el comando del Paso 5 |

---

