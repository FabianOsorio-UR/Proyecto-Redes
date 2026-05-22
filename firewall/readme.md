# Firewall - Proyecto de Seguridad en Redes

Este repositorio contiene la configuración y despliegue de un **Firewall basado en Ubuntu 22.04 y nftables**, diseñado para segmentar, controlar y proteger una arquitectura de red empresarial compuesta por varias zonas: **WAN, LAN, DMZ Pública y DMZ Privada**.

El firewall funciona como el punto central de seguridad de la infraestructura. Su principal objetivo es controlar el tráfico entre las diferentes redes, permitiendo únicamente los flujos autorizados y bloqueando todo tráfico no permitido mediante una política de seguridad **Default Drop**.

## Resumen Ejecutivo

Este proyecto presenta un firewall contenerizado basado en **Ubuntu 22.04, Docker, Docker Compose y nftables**, diseñado para proteger una infraestructura de red segmentada en cuatro zonas: **WAN, LAN, DMZ Pública y DMZ Privada**. El firewall opera bajo una política de seguridad **Default Drop**, por lo que todo tráfico es bloqueado por defecto y solo se permite aquello que ha sido autorizado mediante reglas específicas.

La configuración implementa un total de **48 reglas principales**, distribuidas entre validación temprana, filtrado de tráfico y NAT. Estas reglas permiten controlar la comunicación entre usuarios internos, servidores públicos, servicios privados y la red externa. Además, el firewall incorpora protección contra **IP spoofing**, bloqueo de paquetes TCP anómalos, control de fragmentación, restricción de tráfico ICMP hacia la WAN, acceso controlado a servicios como **HTTP, HTTPS, DNS, SMTP, LDAP, IMAP y POP3**, y traducción de direcciones mediante **SNAT y masquerade**.

El sistema también incluye scripts de automatización que permiten desplegar el firewall, detectar dinámicamente las interfaces asignadas por Docker, generar la configuración final de nftables y verificar la carga correcta de las reglas. En las siguientes secciones se describe con mayor detalle la arquitectura de red, el direccionamiento IP, la función de cada archivo, el proceso de instalación, las reglas implementadas, las pruebas de validación y las recomendaciones de mejora.

---

## Tabla de Contenido

- [1. Descripción del Proyecto](#1-descripción-del-proyecto)
- [2. Objetivo del Firewall](#2-objetivo-del-firewall)
- [3. Tecnologías Utilizadas](#3-tecnologías-utilizadas)
- [4. Arquitectura de Red](#4-arquitectura-de-red)
- [5. Direccionamiento IP](#5-direccionamiento-ip)
- [6. Estructura del Proyecto](#6-estructura-del-proyecto)
- [7. Descripción de los Archivos](#7-descripción-de-los-archivos)
- [8. Instalación y Despliegue](#8-instalación-y-despliegue)
- [9. Funcionamiento General](#9-funcionamiento-general)
- [10. Reglas del Firewall](#10-reglas-del-firewall)
- [11. Matriz de Tráfico Permitido y Bloqueado](#11-matriz-de-tráfico-permitido-y-bloqueado)
- [12. Comandos Útiles](#12-comandos-útiles)
- [13. Pruebas de Validación](#13-pruebas-de-validación)
- [14. Logs y Auditoría](#14-logs-y-auditoría)
- [15. Errores Comunes y Soluciones](#15-errores-comunes-y-soluciones)
- [16. Historial de Ajustes](#16-historial-de-ajustes)
- [17. Recomendaciones de Mejora](#17-recomendaciones-de-mejora)
- [18. Licencia](#18-licencia)
- [19. Resumen Final](#19-resumen-final)

---

# 1. Descripción del Proyecto

Este proyecto implementa un firewall usando **nftables**, el framework moderno de filtrado de paquetes de Linux. La solución se ejecuta dentro de un contenedor Docker basado en **Ubuntu 22.04**, con privilegios de administración de red para permitir la configuración de reglas, rutas e interfaces.

El firewall protege una infraestructura dividida en varias zonas:

- **WAN:** representa la red externa o salida hacia Internet.
- **LAN:** representa la red interna de usuarios.
- **DMZ Pública:** contiene servicios que pueden ser accesibles desde el exterior.
- **DMZ Privada:** contiene servicios internos críticos que no deben ser accesibles directamente desde la WAN.

La configuración utiliza una política de seguridad **Default Drop**, es decir, todo tráfico es bloqueado por defecto y únicamente se permite el tráfico expresamente autorizado en las reglas.

---

# 2. Objetivo del Firewall

El objetivo principal del firewall es controlar y proteger el tráfico entre las diferentes zonas de red del proyecto, aplicando reglas de seguridad basadas en origen, destino, interfaz, protocolo y puerto.

De manera específica, el firewall permite:

- Segmentar la red en zonas de seguridad.
- Controlar el tráfico entre LAN, WAN, DMZ Pública y DMZ Privada.
- Permitir servicios específicos como HTTP, HTTPS, DNS, SMTP, LDAP, IMAP y POP3.
- Bloquear accesos no autorizados desde la WAN hacia la LAN y la DMZ Privada.
- Evitar suplantación de direcciones IP mediante reglas anti-spoofing.
- Bloquear paquetes TCP malformados o sospechosos.
- Bloquear tráfico fragmentado.
- Permitir navegación controlada mediante proxy.
- Aplicar NAT para salida hacia la WAN.
- Registrar eventos importantes mediante logs.
- Automatizar el despliegue mediante scripts Bash y Docker Compose.

---

# 3. Tecnologías Utilizadas

| Tecnología | Descripción |
|---|---|
| **Ubuntu 22.04** | Sistema operativo base del contenedor del firewall. |
| **Docker** | Plataforma utilizada para contenerizar el firewall. |
| **Docker Compose** | Herramienta para definir y levantar redes y servicios. |
| **nftables** | Framework de filtrado de paquetes y NAT de Linux. |
| **iproute2** | Herramientas para administrar interfaces, rutas y direcciones IP. |
| **net-tools** | Herramientas clásicas para diagnóstico de red. |
| **iputils-ping** | Utilidad para realizar pruebas de conectividad mediante ping. |
| **Bash** | Lenguaje usado para automatizar el inicio y despliegue del firewall. |

---

# 4. Arquitectura de Red

El sistema está dividido en cuatro zonas principales:

| Zona | Red | IP del Firewall | Descripción |
|---|---|---|---|
| **WAN** | `10.38.32.0/24` | `10.38.32.2` | Red externa o simulación de Internet. |
| **LAN** | `220.200.20.0/24` | `220.200.20.1` | Red interna de usuarios. |
| **DMZ Pública** | `172.16.50.0/24` | `172.16.50.1` | Zona de servidores públicos. |
| **DMZ Privada** | `192.168.100.0/24` | `192.168.100.1` | Zona de servidores internos críticos. |

---

## Diagrama lógico de red

```text
                         WAN / Red externa
                         10.38.32.0/24
                              |
                              |
                         10.38.32.2
                          FIREWALL
                   Ubuntu 22.04 + nftables
                              |
       -------------------------------------------------
       |                      |                        |
       |                      |                        |
      LAN                DMZ Pública              DMZ Privada
220.200.20.0/24       172.16.50.0/24          192.168.100.0/24
       |                      |                        |
       |                      |                        |
Usuarios internos       Servidores públicos       Servidores internos
PC1, PC2, Proxy         Web, DNS, Mail Relay      LDAP, DNS, Mail, File
```

---

# 5. Direccionamiento IP

## 5.1. Direcciones del Firewall

| Zona | Interfaz lógica | IP del Firewall |
|---|---|---|
| LAN | `FW_LAN` | `220.200.20.1` |
| DMZ Pública | `FW_DMZ_PUB` | `172.16.50.1` |
| DMZ Privada | `FW_DMZ_PRIV` | `192.168.100.1` |
| WAN | `FW_WAN` | `10.38.32.2` |

---

## 5.2. Equipos y Servicios

| Nombre | IP | Zona | Función |
|---|---|---|---|
| `PROXY` | `220.200.20.10` | LAN | Proxy web. |
| `PC1` | `220.200.20.20` | LAN | Cliente interno 1. |
| `PC2` | `220.200.20.30` | LAN | Cliente interno 2. |
| `WEB_SRV` | `172.16.50.10` | DMZ Pública | Servidor web. |
| `DNS_EXT` | `172.16.50.20` | DMZ Pública | Servidor DNS externo. |
| `MAIL_RELAY` | `172.16.50.30` | DMZ Pública | Relay de correo. |
| `LDAP_SRV` | `192.168.100.10` | DMZ Privada | Servidor LDAP. |
| `DNS_INT` | `192.168.100.20` | DMZ Privada | Servidor DNS interno. |
| `FILE_SRV` | `192.168.100.30` | DMZ Privada | Servidor de archivos. |
| `MAIL_SRV` | `192.168.100.40` | DMZ Privada | Servidor de correo interno. |

---

# 6. Estructura del Proyecto

La carpeta del firewall está organizada de la siguiente manera:

```text
firewall/
├── Dockerfile
├── LICENSE
├── docker-compose.yml
├── nftables.conf
├── nftables.conf.template
├── readme.md
├── start-deploy.sh
└── start.sh
```

---

# 7. Descripción de los Archivos

## 7.1. `Dockerfile`

Este archivo construye la imagen personalizada del firewall a partir de Ubuntu 22.04.

Instala las herramientas necesarias para que el contenedor pueda funcionar como firewall:

- `nftables`
- `iproute2`
- `net-tools`
- `iputils-ping`

También copia los archivos de configuración y el script de inicio dentro del contenedor.

```dockerfile
FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    nftables \
    iproute2 \
    net-tools \
    iputils-ping \
    && rm -rf /var/lib/apt/lists/*

COPY start.sh /start.sh
COPY nftables.conf.template /etc/nftables.conf.template
COPY nftables.conf /etc/nftables.conf

RUN chmod +x /start.sh

CMD ["/start.sh"]
```

---

## 7.2. `docker-compose.yml`

Este archivo define la infraestructura de red y los servicios del escenario.

Crea el contenedor principal del firewall llamado `fw-ubuntu`, lo conecta a cuatro redes y le asigna una IP estática en cada una.

También define un servicio adicional llamado `proxy`, conectado a la LAN.

Aspectos importantes:

- El firewall se ejecuta con `privileged: true`.
- Se agrega la capacidad `NET_ADMIN`.
- Se asignan IPs estáticas.
- Se crean cuatro redes bridge.
- En LAN, DMZ Pública y DMZ Privada se configura el gateway en `.254`, dejando la IP `.1` libre para el firewall.

---

## 7.3. `nftables.conf`

Es el archivo principal de reglas del firewall.

Contiene:

- Definición de interfaces.
- Definición de redes.
- Definición de servidores.
- Reglas anti-spoofing.
- Reglas contra escaneos TCP.
- Reglas contra fragmentación.
- Reglas de filtrado.
- Reglas de NAT.

Este archivo representa la configuración final que nftables debe cargar.

---

## 7.4. `nftables.conf.template`

Es una plantilla de configuración.

Se usa porque Docker puede cambiar el orden de las interfaces `eth0`, `eth1`, `eth2` y `eth3` después de reconstruir el contenedor.

Por eso, el script `start.sh` detecta automáticamente las interfaces según sus IPs y genera el archivo final `/etc/nftables.conf`.

Flujo de funcionamiento:

```text
nftables.conf.template
        |
        v
start.sh detecta interfaces
        |
        v
/etc/nftables.conf generado
        |
        v
nft -f /etc/nftables.conf
```

---

## 7.5. `start.sh`

Este script se ejecuta automáticamente al iniciar el contenedor.

Sus funciones son:

1. Detectar las interfaces de red según las IPs asignadas.
2. Identificar qué interfaz corresponde a LAN, WAN, DMZ Pública y DMZ Privada.
3. Configurar la ruta por defecto hacia la WAN.
4. Generar `/etc/nftables.conf` a partir de la plantilla.
5. Cargar las reglas de nftables.
6. Mostrar las rutas actuales.
7. Mantener el contenedor encendido.

Este archivo es fundamental porque evita errores cuando Docker cambia el orden de las interfaces.

---

## 7.6. `start-deploy.sh`

Este script automatiza el despliegue del firewall.

Realiza las siguientes tareas:

1. Limpia contenedores y redes anteriores.
2. Elimina redes huérfanas.
3. Construye la imagen del firewall.
4. Levanta los servicios con Docker Compose.
5. Verifica que las reglas de nftables estén cargadas.
6. Muestra la configuración de red actual del firewall.

Este es el script recomendado para iniciar el proyecto.

---

## 7.7. `LICENSE`

Contiene la licencia MIT del proyecto.

Esta licencia permite usar, copiar, modificar y distribuir el software, siempre que se conserve el aviso de copyright.

---

# 8. Instalación y Despliegue

## 8.1. Requisitos Previos

Antes de ejecutar el proyecto se debe tener instalado:

- Docker.
- Docker Compose.
- Git.
- Permisos para ejecutar contenedores privilegiados.

Verificar Docker:

```bash
docker --version
```

Verificar Docker Compose:

```bash
docker-compose --version
```

O también:

```bash
docker compose version
```

---

## 8.2. Clonar el repositorio

```bash
git clone <URL_DEL_REPOSITORIO>
```

Entrar al proyecto:

```bash
cd <NOMBRE_DEL_REPOSITORIO>/firewall
```

---

## 8.3. Dar permisos al script de despliegue

```bash
chmod +x start-deploy.sh
```

---

## 8.4. Ejecutar el firewall

```bash
./start-deploy.sh
```

---

## 8.5. Verificar que el contenedor esté activo

```bash
docker ps
```

Debe aparecer un contenedor llamado:

```text
fw-ubuntu
```

---

## 8.6. Verificar las interfaces del firewall

```bash
docker exec -it fw-ubuntu ip -brief addr
```

Ejemplo de salida:

```text
lo      UNKNOWN        127.0.0.1/8
eth0    UP             220.200.20.1/24
eth1    UP             192.168.100.1/24
eth2    UP             172.16.50.1/24
eth3    UP             10.38.32.2/24
```

Nota: el orden de las interfaces puede cambiar. Por eso el proyecto detecta las interfaces automáticamente.

---

## 8.7. Verificar que las reglas estén cargadas

```bash
docker exec -it fw-ubuntu nft list ruleset
```

Deben aparecer las siguientes tablas:

```text
table inet raw
table inet filter
table ip nat
```

---

# 9. Funcionamiento General

El firewall usa tres tablas principales de nftables:

| Tabla | Función |
|---|---|
| `inet raw` | Validación temprana, anti-spoofing y bloqueo de tráfico sospechoso. |
| `inet filter` | Filtrado principal del tráfico de entrada, reenvío y salida. |
| `ip nat` | Traducción de direcciones mediante SNAT y masquerade. |

---

## 9.1. Política Default Drop

El firewall utiliza una política de bloqueo por defecto:

```text
Todo tráfico se bloquea, salvo el tráfico permitido explícitamente.
```

Esta política se aplica en las cadenas principales:

```nft
chain input {
    policy drop;
}

chain forward {
    policy drop;
}

chain output {
    policy drop;
}
```

Esto permite aplicar el principio de mínimo privilegio.

---

# 10. Reglas del Firewall

A continuación se explican las reglas principales implementadas en `nftables.conf`.

---

## 10.1. Tabla `inet raw`

La tabla `raw` se ejecuta antes del filtrado principal. Se usa para descartar paquetes sospechosos de forma temprana.

---

### Regla 1. Limpieza del ruleset

```nft
flush ruleset
```

Elimina todas las reglas existentes antes de cargar la nueva configuración.

Esto evita conflictos con reglas anteriores.

---

### Regla 2. Bloqueo de paquetes con origen local falso

```nft
fib saddr type local iif != lo drop
```

Descarta paquetes que llegan por interfaces reales usando direcciones locales o loopback.

Sirve para evitar ataques donde un paquete externo intenta hacerse pasar por tráfico local.

---

### Regla 3. Anti-spoofing en LAN

```nft
iif $LAN_IF ip saddr != $LAN_NET log prefix "[SPOOF-LAN] " drop
```

Todo paquete que ingrese por la interfaz LAN debe tener una IP origen perteneciente a:

```text
220.200.20.0/24
```

Si el origen no pertenece a la LAN, se considera suplantación y se bloquea.

---

### Regla 4. Anti-spoofing en DMZ Pública

```nft
iif $DMZ_PUB_IF ip saddr != $DMZ_PUB_NET log prefix "[SPOOF-DMZPUB] " drop
```

Valida que los paquetes que ingresen por la DMZ Pública tengan IP origen de:

```text
172.16.50.0/24
```

---

### Regla 5. Anti-spoofing en DMZ Privada

```nft
iif $DMZ_PRIV_IF ip saddr != $DMZ_PRIV_NET log prefix "[SPOOF-DMZPRIV] " drop
```

Valida que los paquetes que ingresen por la DMZ Privada tengan IP origen de:

```text
192.168.100.0/24
```

---

### Regla 6. Anti-spoofing desde WAN hacia redes internas

```nft
iif $WAN_IF ip saddr $LAN_NET log prefix "[SPOOF-WAN->LAN] " drop
iif $WAN_IF ip saddr $DMZ_PUB_NET log prefix "[SPOOF-WAN->DMZPUB] " drop
iif $WAN_IF ip saddr $DMZ_PRIV_NET log prefix "[SPOOF-WAN->DMZPRIV] " drop
```

Estas reglas impiden que desde la WAN lleguen paquetes usando direcciones internas como origen.

Esto protege contra ataques en los que un equipo externo intenta hacerse pasar por un host interno.

---

### Regla 7. Bloqueo de banderas TCP inválidas

```nft
tcp flags & (fin|syn) == (fin|syn) drop
tcp flags & (syn|rst) == (syn|rst) drop
tcp flags & (fin|rst) == (fin|rst) drop
tcp flags & (fin|ack) == fin drop
tcp flags & (urg|ack) == urg drop
tcp flags == 0x0 drop
tcp flags == (fin|urg|psh) drop
```

Estas reglas bloquean combinaciones anómalas de banderas TCP.

Ayudan a mitigar:

- NULL Scan.
- FIN Scan.
- XMAS Scan.
- Paquetes malformados.
- Técnicas de evasión de firewall.

---

### Regla 8. Bloqueo de fragmentación

```nft
ip frag-off & 0x1fff != 0 drop
ip6 nexthdr ipv6-frag drop
```

Bloquea paquetes fragmentados.

Esto ayuda a reducir riesgos asociados a técnicas de evasión o ataques por fragmentación.

---

## 10.2. Tabla `inet filter`

Esta tabla contiene las reglas principales de filtrado.

Tiene tres cadenas:

| Cadena | Función |
|---|---|
| `input` | Controla tráfico dirigido al firewall. |
| `forward` | Controla tráfico que atraviesa el firewall. |
| `output` | Controla tráfico generado por el firewall. |

---

# 10.3. Chain `input`

La cadena `input` controla el tráfico que tiene como destino el propio firewall.

---

### Regla 9. Política por defecto en input

```nft
type filter hook input priority 0; policy drop;
```

Bloquea por defecto todo tráfico dirigido al firewall.

---

### Regla 10. Permitir loopback

```nft
iif lo accept
```

Permite comunicación interna del propio sistema.

---

### Regla 11. Permitir conexiones establecidas

```nft
ct state established,related accept
```

Permite respuestas de conexiones ya autorizadas.

---

### Regla 12. Bloquear conexiones inválidas

```nft
ct state invalid drop
```

Descarta paquetes inválidos.

---

### Regla 13. Permitir ICMP desde zonas internas

```nft
iif $LAN_IF ip protocol icmp accept
iif $DMZ_PUB_IF ip protocol icmp accept
iif $DMZ_PRIV_IF ip protocol icmp accept
```

Permite hacer ping al firewall desde:

- LAN.
- DMZ Pública.
- DMZ Privada.

No se permite ICMP desde la WAN hacia el firewall.

---

# 10.4. Chain `forward`

La cadena `forward` controla el tráfico que pasa de una red a otra a través del firewall.

---

### Regla 14. Política por defecto en forward

```nft
type filter hook forward priority 0; policy drop;
```

Bloquea por defecto todo tráfico entre zonas.

---

### Regla 15. Permitir tráfico establecido y relacionado

```nft
ct state established,related accept
```

Permite respuestas de conexiones previamente autorizadas.

---

### Regla 16. Bloquear tráfico inválido

```nft
ct state invalid drop
```

Bloquea paquetes inválidos.

---

### Regla 17. Permitir navegación del proxy hacia WAN

```nft
iif $LAN_IF oif $WAN_IF ip saddr $PROXY tcp dport { 80, 443 } accept
```

Permite que el proxy salga hacia la WAN usando:

| Puerto | Servicio |
|---|---|
| 80 | HTTP |
| 443 | HTTPS |

---

### Regla 18. Permitir DNS del proxy hacia WAN

```nft
iif $LAN_IF oif $WAN_IF ip saddr $PROXY udp dport 53 accept
```

Permite que el proxy consulte DNS externo usando UDP puerto 53.

---

### Regla 19. Bloquear PC2 hacia 8.8.8.8

```nft
iif $LAN_IF oif $WAN_IF ip saddr $PC2 ip daddr 8.8.8.8 counter log prefix "[BLOCK-PC2-8888] " drop
```

Bloquea el tráfico desde `PC2` hacia `8.8.8.8`.

---

### Regla 20. Bloquear PC1 hacia 8.8.8.8

```nft
iif $LAN_IF oif $WAN_IF ip saddr $PC1 ip daddr 8.8.8.8 counter log prefix "[BLOCK-PC1-8888] " drop
```

Bloquea el tráfico desde `PC1` hacia `8.8.8.8`.

---

### Regla 21. Bloquear ICMP desde LAN hacia WAN

```nft
iif $LAN_IF oif $WAN_IF ip protocol icmp counter log prefix "[LAN-WAN-ICMP-BLOCK] " drop
```

Bloquea el ping desde la LAN hacia la WAN.

Esto ayuda a evitar diagnóstico externo no autorizado o túneles ICMP.

---

### Regla 22. Permitir HTTP y HTTPS del proxy hacia WAN

```nft
iif $LAN_IF oif $WAN_IF ip saddr $PROXY tcp dport { 80, 443 } accept
```

Permite nuevamente navegación web del proxy hacia la WAN.

Nota: esta regla aparece duplicada en la configuración. No impide el funcionamiento, pero podría optimizarse eliminando una de las dos reglas repetidas.

---

### Regla 23. Permitir DNS del proxy hacia WAN

```nft
iif $LAN_IF oif $WAN_IF ip saddr $PROXY udp dport 53 accept
```

Permite DNS desde el proxy hacia la WAN.

Nota: esta regla también aparece duplicada y puede optimizarse.

---

### Regla 24. Permitir DNS general desde LAN hacia WAN

```nft
iif $LAN_IF oif $WAN_IF ip saddr $LAN_NET udp dport 53 limit rate 20/second accept
```

Permite consultas DNS UDP desde la LAN hacia la WAN, con límite de tasa de 20 paquetes por segundo.

---

### Regla 25. Permitir DNS, HTTP y HTTPS desde LAN hacia WAN

```nft
iif $LAN_IF oif $WAN_IF ip saddr $LAN_NET tcp dport {53, 80, 443} limit rate 20/second accept
```

Permite tráfico TCP desde la LAN hacia la WAN para:

| Puerto | Servicio |
|---|---|
| 53 | DNS TCP |
| 80 | HTTP |
| 443 | HTTPS |

También aplica límite de tasa de 20 paquetes por segundo.

---

### Regla 26. Permitir acceso del proxy al servidor web público

```nft
iif $LAN_IF oif $DMZ_PUB_IF ip saddr $PROXY ip daddr $WEB_SRV tcp dport {80, 443} accept
```

Permite que el proxy acceda al servidor web de la DMZ Pública.

---

### Regla 27. Permitir acceso de LAN al DNS externo

```nft
iif $LAN_IF oif $DMZ_PUB_IF ip daddr $DNS_EXT udp dport 53 accept
```

Permite consultas DNS desde LAN hacia el DNS externo ubicado en la DMZ Pública.

---

### Regla 28. Permitir acceso de LAN al servidor de correo interno

```nft
iif $LAN_IF oif $DMZ_PRIV_IF ip daddr $MAIL_SRV tcp dport {143, 993, 110, 995} accept
```

Permite que los usuarios internos consulten el servidor de correo de la DMZ Privada mediante:

| Puerto | Servicio |
|---|---|
| 143 | IMAP |
| 993 | IMAPS |
| 110 | POP3 |
| 995 | POP3S |

---

### Regla 29. Permitir acceso de LAN al DNS interno

```nft
iif $LAN_IF oif $DMZ_PRIV_IF ip daddr $DNS_INT udp dport 53 accept
```

Permite que la LAN consulte el servidor DNS interno.

---

### Regla 30. Permitir acceso desde WAN al servidor web público

```nft
iif $WAN_IF oif $DMZ_PUB_IF ip daddr $WEB_SRV tcp dport {80, 443} accept
```

Permite acceso externo al servidor web ubicado en la DMZ Pública.

---

### Regla 31. Permitir acceso desde WAN al DNS externo

```nft
iif $WAN_IF oif $DMZ_PUB_IF ip daddr $DNS_EXT udp dport 53 accept
```

Permite consultas DNS desde la WAN hacia el DNS externo.

---

### Regla 32. Permitir acceso desde WAN al Mail Relay

```nft
iif $WAN_IF oif $DMZ_PUB_IF ip daddr $MAIL_RELAY tcp dport 25 accept
```

Permite acceso SMTP desde la WAN hacia el Mail Relay.

| Puerto | Servicio |
|---|---|
| 25 | SMTP |

---

### Regla 33. Permitir Mail Relay hacia Mail Server interno

```nft
iif $DMZ_PUB_IF oif $DMZ_PRIV_IF ip saddr $MAIL_RELAY ip daddr $MAIL_SRV tcp dport 25 accept
```

Permite que el relay de correo de la DMZ Pública entregue correos al servidor interno.

---

### Regla 34. Permitir Mail Relay hacia LDAP interno

```nft
iif $DMZ_PUB_IF oif $DMZ_PRIV_IF ip saddr $MAIL_RELAY ip daddr $LDAP_SRV tcp dport 389 accept
```

Permite que el Mail Relay consulte el servidor LDAP interno para validación de usuarios.

| Puerto | Servicio |
|---|---|
| 389 | LDAP |

---

### Regla 35. Permitir Mail Server interno hacia Mail Relay

```nft
iif $DMZ_PRIV_IF oif $DMZ_PUB_IF ip saddr $MAIL_SRV ip daddr $MAIL_RELAY tcp dport 25 accept
```

Permite que el servidor de correo interno envíe correos hacia el Mail Relay.

---

### Regla 36. Bloquear WAN hacia LAN

```nft
iif $WAN_IF oif $LAN_IF log prefix "[FW-WAN-LAN-DROP] " drop
```

Bloquea tráfico iniciado desde la WAN hacia la LAN.

Esto protege los equipos internos de accesos externos no autorizados.

---

### Regla 37. Bloquear WAN hacia DMZ Privada

```nft
iif $WAN_IF oif $DMZ_PRIV_IF log prefix "[FW-WAN-PRIVDMZ-DROP] " drop
```

Bloquea el acceso directo desde WAN hacia la DMZ Privada.

---

### Regla 38. Bloquear DMZ Privada hacia LAN

```nft
iif $DMZ_PRIV_IF oif $LAN_IF log prefix "[FW-PRIVDMZ-LAN-DROP] " drop
```

Bloquea conexiones iniciadas desde la DMZ Privada hacia la LAN.

Esto reduce el riesgo de movimiento lateral si un servidor interno se ve comprometido.

---

### Regla 39. Bloqueo final de forward

```nft
log prefix "[FW-FORWARD-DROP] " drop
```

Bloquea y registra cualquier tráfico que no haya sido permitido por reglas anteriores.

---

# 10.5. Chain `output`

La cadena `output` controla el tráfico generado por el propio firewall.

---

### Regla 40. Política por defecto en output

```nft
type filter hook output priority 0; policy drop;
```

Bloquea por defecto todo tráfico generado desde el firewall.

---

### Regla 41. Permitir loopback

```nft
oif lo accept
```

Permite comunicación local del propio firewall.

---

### Regla 42. Permitir tráfico establecido y relacionado

```nft
ct state established,related accept
```

Permite respuestas de conexiones ya establecidas.

---

### Regla 43. Permitir DNS UDP hacia WAN

```nft
oif $WAN_IF udp dport 53 accept
```

Permite que el firewall haga consultas DNS usando UDP puerto 53.

---

### Regla 44. Permitir servicios TCP básicos hacia WAN

```nft
oif $WAN_IF tcp dport {53, 80, 443, 123} accept
```

Permite que el firewall genere tráfico TCP hacia la WAN para:

| Puerto | Servicio |
|---|---|
| 53 | DNS TCP |
| 80 | HTTP |
| 443 | HTTPS |
| 123 | NTP, aunque normalmente NTP usa UDP |

Nota: para NTP lo más adecuado sería permitir UDP puerto 123.

---

### Regla 45. Permitir ICMP desde firewall hacia WAN

```nft
oif $WAN_IF ip protocol icmp accept
```

Permite que el firewall haga ping hacia la WAN para diagnóstico.

---

### Regla 46. Bloqueo final de output

```nft
log prefix "[FW-OUTPUT-DROP] " drop
```

Bloquea y registra todo tráfico generado por el firewall que no esté permitido.

---

# 10.6. Tabla `ip nat`

La tabla NAT se encarga de traducir direcciones IP.

---

### Regla 47. SNAT del proxy hacia servidor web público

```nft
oif $DMZ_PUB_IF ip saddr $PROXY ip daddr $WEB_SRV tcp dport {80, 443} snat to $FW_DMZ_PUB
```

Cuando el proxy accede al servidor web de la DMZ Pública, se cambia la IP origen por la IP del firewall en esa zona:

```text
172.16.50.1
```

Esto permite centralizar y controlar el tráfico desde la LAN hacia la DMZ Pública.

---

### Regla 48. Masquerade para salida LAN hacia WAN

```nft
oif $WAN_IF ip saddr $LAN_NET masquerade
```

Permite que los equipos de la LAN salgan hacia la WAN usando la IP del firewall.

Esto equivale a compartir la salida hacia la red externa.

---

# 11. Matriz de Tráfico Permitido y Bloqueado

| Origen | Destino | Servicio | Estado |
|---|---|---|---|
| LAN | Firewall | ICMP | Permitido |
| DMZ Pública | Firewall | ICMP | Permitido |
| DMZ Privada | Firewall | ICMP | Permitido |
| WAN | Firewall | ICMP | Bloqueado |
| Proxy LAN | WAN | HTTP / HTTPS | Permitido |
| Proxy LAN | WAN | DNS UDP 53 | Permitido |
| LAN | WAN | ICMP | Bloqueado |
| PC1 | 8.8.8.8 | Tráfico hacia IP específica | Bloqueado |
| PC2 | 8.8.8.8 | Tráfico hacia IP específica | Bloqueado |
| LAN | WAN | DNS / HTTP / HTTPS | Permitido con límite de tasa |
| Proxy LAN | WEB_SRV | HTTP / HTTPS | Permitido |
| LAN | DNS_EXT | DNS UDP 53 | Permitido |
| LAN | MAIL_SRV | IMAP / IMAPS / POP3 / POP3S | Permitido |
| LAN | DNS_INT | DNS UDP 53 | Permitido |
| WAN | WEB_SRV | HTTP / HTTPS | Permitido |
| WAN | DNS_EXT | DNS UDP 53 | Permitido |
| WAN | MAIL_RELAY | SMTP 25 | Permitido |
| MAIL_RELAY | MAIL_SRV | SMTP 25 | Permitido |
| MAIL_RELAY | LDAP_SRV | LDAP 389 | Permitido |
| MAIL_SRV | MAIL_RELAY | SMTP 25 | Permitido |
| WAN | LAN | Cualquier tráfico | Bloqueado |
| WAN | DMZ Privada | Cualquier tráfico | Bloqueado |
| DMZ Privada | LAN | Cualquier tráfico iniciado desde DMZ Privada | Bloqueado |

---

# 12. Comandos Útiles

## Ver contenedores activos

```bash
docker ps
```

---

## Entrar al contenedor del firewall

```bash
docker exec -it fw-ubuntu bash
```

---

## Ver interfaces del firewall

```bash
docker exec -it fw-ubuntu ip -brief addr
```

---

## Ver rutas del firewall

```bash
docker exec -it fw-ubuntu ip route show
```

---

## Ver reglas activas de nftables

```bash
docker exec -it fw-ubuntu nft list ruleset
```

---

## Validar sintaxis de nftables sin aplicar cambios

```bash
docker exec -it fw-ubuntu nft -c -f /etc/nftables.conf
```

---

## Recargar reglas manualmente

```bash
docker exec -it fw-ubuntu nft -f /etc/nftables.conf
```

---

## Ver logs del contenedor

```bash
docker logs fw-ubuntu
```

---

## Apagar el escenario

```bash
docker-compose down
```

---

## Apagar y eliminar contenedores huérfanos

```bash
docker-compose down --remove-orphans
```

---

## Limpiar redes no utilizadas

```bash
docker network prune -f
```

---

## Inspeccionar una red de Docker

```bash
docker network inspect lan_net
```

---

# 13. Pruebas de Validación

Las siguientes pruebas permiten comprobar que el firewall funciona correctamente.

---

## Prueba 1. Verificar que el firewall esté activo

```bash
docker ps
```

Resultado esperado:

```text
El contenedor fw-ubuntu debe aparecer en estado Up.
```

---

## Prueba 2. Verificar reglas cargadas

```bash
docker exec -it fw-ubuntu nft list ruleset
```

Resultado esperado:

```text
Deben aparecer las tablas inet raw, inet filter e ip nat.
```

---

## Prueba 3. Ping desde LAN hacia el firewall

Desde un equipo de la LAN:

```bash
ping 220.200.20.1
```

Resultado esperado:

```text
Permitido.
```

---

## Prueba 4. Ping desde LAN hacia WAN

Desde un equipo de la LAN:

```bash
ping 8.8.8.8
```

Resultado esperado:

```text
Bloqueado.
```

Motivo:

```text
El firewall bloquea ICMP desde LAN hacia WAN.
```

---

## Prueba 5. Acceso del proxy hacia Internet

Desde el proxy:

```bash
curl http://example.com
```

Resultado esperado:

```text
Permitido.
```

Motivo:

```text
El proxy puede salir hacia WAN por HTTP y HTTPS.
```

---

## Prueba 6. Acceso desde WAN hacia servidor web público

Desde un equipo en WAN:

```bash
curl http://172.16.50.10
```

Resultado esperado:

```text
Permitido.
```

Motivo:

```text
La WAN puede acceder al WEB_SRV por HTTP y HTTPS.
```

---

## Prueba 7. Acceso desde WAN hacia LAN

Desde WAN hacia un equipo LAN:

```bash
ping 220.200.20.20
```

Resultado esperado:

```text
Bloqueado.
```

Motivo:

```text
El tráfico desde WAN hacia LAN está bloqueado explícitamente.
```

---

## Prueba 8. Acceso desde WAN hacia DMZ Privada

Desde WAN hacia un servidor interno:

```bash
ping 192.168.100.10
```

Resultado esperado:

```text
Bloqueado.
```

Motivo:

```text
La DMZ Privada no es accesible directamente desde la WAN.
```

---

## Prueba 9. Consulta LDAP desde Mail Relay

Desde el Mail Relay:

```bash
telnet 192.168.100.10 389
```

Resultado esperado:

```text
Permitido.
```

Motivo:

```text
MAIL_RELAY puede consultar LDAP_SRV por el puerto 389.
```

---

## Prueba 10. SMTP entre Mail Relay y Mail Server

Desde el Mail Relay:

```bash
telnet 192.168.100.40 25
```

Resultado esperado:

```text
Permitido.
```

Motivo:

```text
MAIL_RELAY puede entregar correos al MAIL_SRV por SMTP.
```

---

# 14. Logs y Auditoría

El firewall registra eventos importantes mediante prefijos de log.

| Prefijo | Significado |
|---|---|
| `[SPOOF-LAN]` | Paquete con IP falsa entrando por LAN. |
| `[SPOOF-DMZPUB]` | Paquete con IP falsa entrando por DMZ Pública. |
| `[SPOOF-DMZPRIV]` | Paquete con IP falsa entrando por DMZ Privada. |
| `[SPOOF-WAN->LAN]` | Paquete desde WAN usando IP de LAN. |
| `[SPOOF-WAN->DMZPUB]` | Paquete desde WAN usando IP de DMZ Pública. |
| `[SPOOF-WAN->DMZPRIV]` | Paquete desde WAN usando IP de DMZ Privada. |
| `[BLOCK-PC1-8888]` | Bloqueo de PC1 hacia 8.8.8.8. |
| `[BLOCK-PC2-8888]` | Bloqueo de PC2 hacia 8.8.8.8. |
| `[LAN-WAN-ICMP-BLOCK]` | Bloqueo de ICMP desde LAN hacia WAN. |
| `[FW-WAN-LAN-DROP]` | Bloqueo de WAN hacia LAN. |
| `[FW-WAN-PRIVDMZ-DROP]` | Bloqueo de WAN hacia DMZ Privada. |
| `[FW-PRIVDMZ-LAN-DROP]` | Bloqueo de DMZ Privada hacia LAN. |
| `[FW-FORWARD-DROP]` | Bloqueo general en forward. |
| `[FW-OUTPUT-DROP]` | Bloqueo general en output. |

---

## Ver logs del contenedor

```bash
docker logs fw-ubuntu
```

---

## Buscar logs del firewall en el sistema anfitrión

```bash
dmesg | grep FW
```

---

## Buscar intentos de spoofing

```bash
dmesg | grep SPOOF
```

---

# 15. Errores Comunes y Soluciones

## Error 1. `Address already in use`

### Causa

Docker puede estar usando una IP que se desea asignar al firewall.

### Solución

Ejecutar:

```bash
docker-compose down --remove-orphans
docker network prune -f
./start-deploy.sh
```

También se debe verificar que los gateways de Docker estén configurados en `.254`.

---

## Error 2. Las reglas cargan, pero no hay conectividad

### Causa

Las interfaces `eth0`, `eth1`, `eth2` o `eth3` pueden no coincidir con la red esperada.

### Solución

Revisar la detección automática:

```bash
docker logs fw-ubuntu
```

También revisar las interfaces:

```bash
docker exec -it fw-ubuntu ip -brief addr
```

---

## Error 3. `nftables.conf` no carga

### Causa

Puede existir un error de sintaxis en las reglas.

### Solución

Validar la configuración con:

```bash
docker exec -it fw-ubuntu nft -c -f /etc/nftables.conf
```

---

## Error 4. El contenedor se reinicia constantemente

### Causa

El script `start.sh` puede estar fallando al cargar las reglas.

### Solución

Revisar los logs:

```bash
docker logs fw-ubuntu
```

Validar sintaxis:

```bash
docker exec -it fw-ubuntu nft -c -f /etc/nftables.conf
```

---

## Error 5. No aparece alguna interfaz

### Causa

La red puede no haberse creado correctamente o el contenedor no quedó conectado a ella.

### Solución

Ver redes:

```bash
docker network ls
```

Inspeccionar el contenedor:

```bash
docker inspect fw-ubuntu
```

---

# 16. Historial de Ajustes

## 16.1. Corrección de conflictos de IP

### Problema

El contenedor del firewall no podía iniciar porque intentaba asignar la IP `.1` a sus interfaces, pero Docker podía reservar esa dirección como gateway de sus redes bridge.

### Solución

Se modificó `docker-compose.yml` para asignar el gateway de Docker a la dirección `.254`, dejando `.1` disponible para el firewall.

| Red | Gateway Docker |
|---|---|
| `dmz_pub_net` | `172.16.50.254` |
| `lan_net` | `220.200.20.254` |
| `dmz_priv_net` | `192.168.100.254` |

---

## 16.2. Ajuste de mapeo de interfaces

### Problema

Docker no siempre asigna las interfaces en el mismo orden.

Por ejemplo, una ejecución puede asignar:

```text
eth0 = LAN
eth1 = DMZ_PRIV
eth2 = DMZ_PUB
eth3 = WAN
```

Pero después de reconstruir el contenedor, el orden puede cambiar.

### Solución

Se implementó detección automática en `start.sh`.

El script identifica las interfaces según sus IPs:

| Red detectada | Interfaz lógica |
|---|---|
| `220.200.20.x` | LAN |
| `172.16.50.x` | DMZ Pública |
| `192.168.100.x` | DMZ Privada |
| `10.38.32.x` | WAN |

---

## 16.3. Corrección de máscara de red

### Problema

La red `DMZ_PRIV_NET` tenía una máscara incorrecta.

### Solución

Se corrigió a:

```text
192.168.100.0/24
```

Esto mantiene coherencia con el diseño del proyecto.

---

## 16.4. Uso de plantilla dinámica

### Problema

Si se usaba únicamente `nftables.conf`, el firewall podía fallar cuando Docker cambiaba el orden de las interfaces.

### Solución

Se usa `nftables.conf.template` como plantilla.

Luego `start.sh` genera automáticamente `/etc/nftables.conf` con las interfaces correctas.

---

# 17. Recomendaciones de Mejora

Aunque el firewall ya cumple su función principal, se pueden implementar mejoras futuras:

1. Agregar reglas específicas para el servidor de archivos `FILE_SRV`.
2. Eliminar reglas duplicadas del proxy hacia WAN para optimizar el ruleset.
3. Agregar una regla UDP para NTP puerto 123.
4. Separar reglas por archivos modulares.
5. Agregar pruebas automáticas de conectividad.
6. Incluir capturas de validación en la documentación.
7. Agregar monitoreo persistente de logs.
8. Implementar reglas más estrictas para DNS.
9. Agregar limitación de tasa para servicios expuestos.
10. Documentar los demás contenedores del proyecto.
11. Agregar un diagrama gráfico de red.
12. Crear una sección de evidencias con resultados de pruebas.

---

# 18. Licencia

Este proyecto se distribuye bajo licencia MIT.

Copyright (c) 2026 FabianOsorio-UR.

La licencia permite usar, copiar, modificar, fusionar, publicar, distribuir, sublicenciar y vender copias del software, siempre que se conserve el aviso de copyright y la licencia correspondiente.

---

# 19. Resumen Final

Este firewall implementa una arquitectura segura y segmentada usando:

- Ubuntu 22.04.
- Docker.
- Docker Compose.
- nftables.
- Scripts Bash de automatización.

El proyecto contiene:

- Un contenedor firewall con privilegios de red.
- Cuatro zonas de red diferenciadas.
- Reglas de filtrado con política Default Drop.
- Inspección de conexiones mediante estados.
- Protección anti-spoofing.
- Bloqueo de paquetes TCP sospechosos.
- Bloqueo de fragmentación.
- Control de tráfico entre LAN, WAN y DMZ.
- Reglas para HTTP, HTTPS, DNS, SMTP, LDAP, IMAP y POP3.
- NAT para salida de LAN hacia WAN.
- SNAT para tráfico del proxy hacia el servidor web.
- Detección dinámica de interfaces.
- Despliegue automatizado.
- Comandos de verificación.
- Pruebas funcionales.
- Guía de solución de errores.

En conclusión, este firewall funciona como un componente central de defensa perimetral y segmentación interna, permitiendo únicamente los flujos necesarios y bloqueando todo tráfico no autorizado.
