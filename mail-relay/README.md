# Mail Relay - Proyecto de Redes de Computadores

Este componente implementa un **relay de correo SMTP** usando **Postfix** dentro de un contenedor Docker.  
Su función principal es recibir tráfico SMTP dirigido al dominio `empresa.local` y reenviarlo al servidor de correo interno ubicado en la DMZ privada.

Este contenedor forma parte de una infraestructura segmentada con firewall central basado en `nftables`, donde el tráfico entre zonas está controlado bajo una política de **default drop**.

---

## 1. Rol del componente

El `mail-relay` actúa como intermediario entre redes externas o de usuarios y el servidor de correo interno.

El relay:

- Recibe conexiones SMTP en el puerto `25`.
- Acepta correos dirigidos al dominio `empresa.local`.
- No almacena buzones localmente.
- Reenvía los correos al servidor interno `192.168.100.40`.
- Evita exponer directamente el Mail Server interno.
- Permite separar la capa de recepción SMTP de la capa de almacenamiento de buzones.

---

## 2. Ubicación en la topología

| Elemento | Valor |
|---|---|
| Componente | Mail Relay |
| Contenedor | `mail-relay` |
| Imagen base | `debian:12` |
| Servicio principal | Postfix |
| Zona | `DMZ_Pub` |
| IP asignada | `172.16.50.30` |
| Red lógica | `172.16.50.0/24` |
| Gateway lógico | `172.16.50.1` |
| Gateway Docker | `172.16.50.254` |
| Dominio de correo | `empresa.local` |
| Puerto SMTP | `25/TCP` |

---

## 3. Flujo esperado de correo

El flujo general del correo es:

```text
WAN / LAN
   |
   v
Firewall
   |
   v
Mail Relay
172.16.50.30
DMZ_Pub
   |
   v
Firewall
   |
   v
Mail Server
192.168.100.40
DMZ_Priv
   |
   v
Buzón del usuario
```

Ejemplo:

```text
pc1@empresa.local envía correo a usuario1@empresa.local
        |
        v
El correo llega al Mail Relay en 172.16.50.30:25
        |
        v
Postfix valida que el dominio destino sea empresa.local
        |
        v
El relay consulta postfix/transport
        |
        v
Reenvía el correo a 192.168.100.40:25
        |
        v
El Mail Server almacena el correo en el buzón del usuario
```

---

## 4. Justificación de seguridad

El relay se ubica en la DMZ pública para evitar que el servidor de correo interno quede expuesto directamente.

Sin relay:

```text
WAN/LAN -> Mail Server interno
```

Con relay:

```text
WAN/LAN -> Mail Relay -> Mail Server interno
```

Esto permite:

- Reducir la superficie de ataque del Mail Server.
- Controlar el tráfico SMTP en una zona intermedia.
- Aplicar reglas específicas de firewall.
- Registrar intentos de conexión SMTP.
- Separar recepción de correo y almacenamiento de buzones.
- Permitir que el Mail Server interno permanezca en `DMZ_Priv`.

---

## 5. Estructura del componente

```text
mail-relay/
├── Dockerfile
├── docker-compose.yml
├── README.md
├── postfix/
│   ├── main.cf
│   └── transport
└── scripts/
    └── start.sh
```

| Archivo | Función |
|---|---|
| `Dockerfile` | Construye la imagen del relay con Postfix y herramientas de red |
| `docker-compose.yml` | Define el contenedor, la red y la IP fija |
| `postfix/main.cf` | Configuración principal de Postfix |
| `postfix/transport` | Tabla de reenvío hacia el Mail Server |
| `scripts/start.sh` | Configura rutas y arranca servicios |
| `README.md` | Documentación del componente |

---

## 6. Dockerfile

El contenedor se construye a partir de `debian:12`.

Paquetes instalados:

| Paquete | Uso |
|---|---|
| `postfix` | Servicio SMTP |
| `libsasl2-modules` | Soporte de autenticación SASL |
| `mailutils` | Herramientas básicas de correo |
| `net-tools` | Utilidades de red |
| `iputils-ping` | Pruebas ICMP |
| `telnet` | Pruebas manuales SMTP |
| `procps` | Inspección de procesos |
| `rsyslog` | Logs en `/var/log/mail.log` |
| `iproute2` | Configuración de rutas |

Contenido esperado:

```Dockerfile
FROM debian:12

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    postfix \
    libsasl2-modules \
    mailutils \
    net-tools \
    iputils-ping \
    telnet \
    procps \
    rsyslog \
    iproute2 \
    && apt-get clean

COPY postfix/main.cf /etc/postfix/main.cf
COPY postfix/transport /etc/postfix/transport
COPY scripts/start.sh /usr/local/bin/start.sh

RUN postmap /etc/postfix/transport && chmod +x /usr/local/bin/start.sh

EXPOSE 25

CMD /usr/local/bin/start.sh
```

---

## 7. Configuración de Postfix

Archivo:

```text
postfix/main.cf
```

Configuración esperada:

```ini
myhostname = relay.empresa.local
mydomain = empresa.local
myorigin = $mydomain

inet_interfaces = all
inet_protocols = ipv4

mydestination =
relay_domains = empresa.local

transport_maps = hash:/etc/postfix/transport

mynetworks = 127.0.0.0/8 10.38.32.0/24 172.16.50.0/24 192.168.100.0/24 220.200.20.0/24

smtpd_relay_restrictions = permit_mynetworks, reject_unauth_destination

maillog_file = /var/log/mail.log
```

### Parámetros relevantes

#### `myhostname`

```ini
myhostname = relay.empresa.local
```

Define el nombre del relay dentro del dominio.

#### `mydomain`

```ini
mydomain = empresa.local
```

Define el dominio de correo manejado en el laboratorio.

#### `mydestination`

```ini
mydestination =
```

Debe estar vacío porque este contenedor **no debe entregar correo localmente**.  
Si se configurara `empresa.local` aquí, Postfix intentaría almacenar los mensajes en el propio relay, lo cual rompería el diseño de la arquitectura.

#### `relay_domains`

```ini
relay_domains = empresa.local
```

Define los dominios para los cuales este servidor acepta actuar como relay.

#### `transport_maps`

```ini
transport_maps = hash:/etc/postfix/transport
```

Indica que Postfix debe consultar la tabla `transport` para saber a dónde reenviar los mensajes.

#### `mynetworks`

```ini
mynetworks = 127.0.0.0/8 10.38.32.0/24 172.16.50.0/24 192.168.100.0/24 220.200.20.0/24
```

Define las redes autorizadas del laboratorio.

#### `smtpd_relay_restrictions`

```ini
smtpd_relay_restrictions = permit_mynetworks, reject_unauth_destination
```

Permite relay desde redes confiables y rechaza destinos no autorizados.  
Esto ayuda a evitar que el contenedor funcione como un **open relay**.

---

## 8. Tabla de transporte

Archivo:

```text
postfix/transport
```

Contenido:

```text
empresa.local smtp:[192.168.100.40]:25
```

Esto significa:

```text
Todo correo dirigido a empresa.local debe reenviarse al Mail Server interno 192.168.100.40 usando SMTP puerto 25.
```

Los corchetes en `[192.168.100.40]` son importantes porque fuerzan a Postfix a usar directamente esa IP y evitan búsquedas DNS/MX.

Después de modificar este archivo, dentro de la imagen se ejecuta:

```bash
postmap /etc/postfix/transport
```

para generar el mapa que Postfix usa internamente.

---

## 9. Configuración de rutas

Archivo:

```text
scripts/start.sh
```

Contenido:

```bash
#!/bin/bash

ip route add 192.168.100.0/24 via 172.16.50.1 || true
ip route add 220.200.20.0/24 via 172.16.50.1 || true
ip route add 10.38.32.0/24 via 172.16.50.1 || true

service rsyslog start
service postfix start

tail -f /var/log/mail.log
```

### ¿Por qué se agregan rutas manualmente?

Docker tiene su propio gateway en la red `DMZ_Pub`, normalmente:

```text
172.16.50.254
```

Pero la arquitectura del proyecto busca que el firewall sea el gateway legítimo de la zona:

```text
172.16.50.1
```

Por eso el contenedor agrega rutas explícitas para enviar tráfico hacia otras redes usando el firewall.

### Rutas agregadas

| Destino | Siguiente salto | Motivo |
|---|---|---|
| `192.168.100.0/24` | `172.16.50.1` | Llegar al Mail Server en DMZ_Priv |
| `220.200.20.0/24` | `172.16.50.1` | Responder a PCs de LAN |
| `10.38.32.0/24` | `172.16.50.1` | Responder tráfico desde WAN |

El `|| true` evita que el contenedor falle si la ruta ya existe.

---

## 10. Docker Compose

Archivo:

```text
docker-compose.yml
```

Contenido:

```yaml
services:
  mail-relay:
    build: .
    container_name: mail-relay
    hostname: relay
    domainname: empresa.local
    cap_add:
      - NET_ADMIN
    networks:
      DMZ_Pub:
        ipv4_address: 172.16.50.30

networks:
  DMZ_Pub:
    external: true
```

### Explicación

#### `build: .`

Construye la imagen usando el `Dockerfile` de esta carpeta.

#### `container_name: mail-relay`

Asigna un nombre fijo al contenedor.

#### `hostname` y `domainname`

Permiten que el contenedor se identifique como:

```text
relay.empresa.local
```

#### `cap_add: NET_ADMIN`

Necesario para poder ejecutar:

```bash
ip route add ...
```

dentro del contenedor.

#### `DMZ_Pub`

El contenedor se conecta a la red oficial `DMZ_Pub`.

#### `ipv4_address`

Asigna la IP oficial:

```text
172.16.50.30
```

#### `external: true`

Indica que la red `DMZ_Pub` no la crea este `docker-compose.yml`.  
Debe existir previamente en el stack principal del proyecto.

---

## 11. Dependencias externas

Este componente requiere que exista la red Docker:

```text
DMZ_Pub
```

También requiere que el firewall esté conectado a:

```text
DMZ_Pub:  172.16.50.1
DMZ_Priv: 192.168.100.1
LAN:      220.200.20.2
WAN:      10.38.32.2
```

El relay depende de que el firewall permita:

```text
WAN -> DMZ_Pub Mail Relay TCP/25
DMZ_Pub Mail Relay -> DMZ_Priv Mail Server TCP/25
DMZ_Priv Mail Server -> DMZ_Pub Mail Relay TCP/25
```

---

## 12. Construcción y ejecución

Desde la carpeta `mail-relay/`:

```bash
docker compose up -d --build
```

Verificar que el contenedor está activo:

```bash
docker ps
```

Ver logs:

```bash
docker logs mail-relay
```

Ver logs internos de Postfix:

```bash
docker exec -it mail-relay bash
cat /var/log/mail.log
```

---

## 13. Pruebas de conectividad

### Ver rutas del contenedor

```bash
docker exec -it mail-relay bash
ip route
```

Se espera ver rutas similares a:

```text
192.168.100.0/24 via 172.16.50.1
220.200.20.0/24 via 172.16.50.1
10.38.32.0/24 via 172.16.50.1
```

### Probar conectividad con el Mail Server

```bash
docker exec -it mail-relay bash
ping 192.168.100.40
```

### Probar SMTP hacia el Mail Server

```bash
docker exec -it mail-relay bash
telnet 192.168.100.40 25
```

Respuesta esperada:

```text
220 mail-server.empresa.local ESMTP Postfix
```

---

## 14. Prueba SMTP desde un PC

Desde PC1 o PC2:

```bash
telnet 172.16.50.30 25
```

Luego:

```text
HELO pc1.local
MAIL FROM:<pc1@empresa.local>
RCPT TO:<usuario1@empresa.local>
DATA
Subject: Prueba desde Mail Relay

Este correo debe pasar por el relay y llegar al servidor interno.
.
QUIT
```

El correo debe llegar al Mail Server y quedar en el buzón del usuario destino.

En el Mail Server se puede verificar con:

```bash
docker exec -it mail-server bash
find /home/usuario1/Maildir -type f
```

---

## 15. Pruebas esperadas del flujo completo

### Flujo SMTP entrante

```text
PC/WAN -> Firewall -> Mail Relay -> Firewall -> Mail Server
```

Debe funcionar si:

- El relay responde en `172.16.50.30:25`.
- El relay puede alcanzar `192.168.100.40:25`.
- El firewall permite `DMZ_Pub -> DMZ_Priv` en TCP/25.
- El Mail Server acepta correos para `empresa.local`.

### Flujo de lectura

```text
PC -> Firewall -> Mail Server IMAP 143
```

La lectura de correo no se hace en el relay, sino directamente contra el Mail Server interno mediante IMAP.

---

## 16. Troubleshooting

### Error: red externa no encontrada

Mensaje típico:

```text
network DMZ_Pub declared as external, but could not be found
```

Solución:

Verificar que el stack principal creó la red:

```bash
docker network ls
```

Si se necesita una prueba local aislada:

```bash
docker network create --subnet=172.16.50.0/24 --gateway=172.16.50.254 DMZ_Pub
```

### Error: no se puede agregar ruta

Verificar que el contenedor tenga:

```yaml
cap_add:
  - NET_ADMIN
```

### No conecta al Mail Server

Revisar desde el relay:

```bash
docker exec -it mail-relay bash
ip route
docker exec -it mail-relay bash
ping 192.168.100.40
docker exec -it mail-relay bash
telnet 192.168.100.40 25
```

Si no conecta, revisar:

- Que `mail-server` esté arriba.
- Que el firewall permita `172.16.50.30 -> 192.168.100.40 TCP/25`.
- Que la ruta hacia `192.168.100.0/24` use `172.16.50.1`.
- Que el firewall tenga forwarding activo.

### El correo no llega al usuario

Revisar logs del relay:

```bash
docker exec -it mail-relay bash
cat /var/log/mail.log
```

Revisar logs del servidor:

```bash
docker exec -it mail-server bash
cat /var/log/mail.log
```

Revisar buzón:

```bash
docker exec -it mail-server bash
find /home/usuario1/Maildir -type f
```

### Postfix no usa transport

Verificar que existe el mapa:

```bash
docker exec -it mail-relay bash
ls -l /etc/postfix/transport*
```

Debe existir algo como:

```text
/etc/postfix/transport
/etc/postfix/transport.db
```

---

## 17. Comandos útiles

Entrar al contenedor:

```bash
docker exec -it mail-relay bash
```

Reiniciar el contenedor:

```bash
docker restart mail-relay
```

Reconstruir:

```bash
docker compose down
docker compose up -d --build
```

Ver configuración activa de Postfix:

```bash
docker exec -it mail-relay bash
postconf -n
```

Ver cola de correo:

```bash
docker exec -it mail-relay bash
mailq
```

Forzar reintento de cola:

```bash
docker exec -it mail-relay bash
postqueue -f
```

---

## 18. Integración con el proyecto general

Este contenedor está diseñado para integrarse con el stack principal del proyecto de redes.

Requiere:

- Red `DMZ_Pub`.
- Firewall en `172.16.50.1`.
- Mail Server en `192.168.100.40`.
- Reglas de firewall que permitan SMTP.
- Políticas de routing que mantengan el tráfico pasando por el firewall.

No debe conectarse directamente a `DMZ_Priv`, porque eso rompería la segmentación de red.

---

## 19. Estado esperado

Al finalizar la integración, debe cumplirse:

```text
[OK] El contenedor mail-relay levanta correctamente.
[OK] Postfix escucha en el puerto 25.
[OK] El relay tiene IP 172.16.50.30.
[OK] El relay enruta hacia DMZ_Priv vía 172.16.50.1.
[OK] El relay reenvía empresa.local hacia 192.168.100.40.
[OK] El Mail Server recibe el correo.
[OK] El usuario destino puede leer el mensaje desde el Mail Server.
```

---

