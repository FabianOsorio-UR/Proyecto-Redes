# Mail Relay - Proyecto de Redes de Computadores

Este componente implementa un **relay de correo SMTP** usando **Postfix** dentro de un contenedor Docker.

Su función principal es recibir tráfico SMTP en la DMZ pública y reenviar los correos dirigidos al dominio `empresa.local` hacia el servidor de correo interno ubicado en la DMZ privada.

El relay no almacena buzones de usuarios. Su objetivo es actuar como intermediario entre redes externas o de entrada y el `mail-server`, evitando que el servidor interno quede expuesto directamente.

Este componente forma parte de una infraestructura segmentada con firewall central, donde el tráfico entre zonas está controlado bajo una política restrictiva.

---

## 1. Rol del componente

El `mail-relay` representa el punto intermedio de recepción y reenvío SMTP.

Este servidor:

- Recibe conexiones SMTP en el puerto `25/TCP`.
- Acepta correos dirigidos al dominio `empresa.local`.
- Reenvía los correos hacia el Mail Server interno `192.168.100.40:25`.
- No almacena buzones locales de usuarios.
- No expone IMAP.
- No crea usuarios de correo finales.
- Se ubica en la DMZ pública.
- Se comunica con el Mail Server atravesando el firewall.
- Usa rutas explícitas para enviar tráfico hacia otras redes mediante el firewall.

---

## 2. Ubicación en la topología

| Elemento | Valor |
|---|---|
| Componente | Mail Relay |
| Contenedor | `mail-relay` |
| Imagen base | `debian:12` |
| Servicio principal | Postfix |
| Zona | DMZ Pública |
| Red Docker | `firewall_dmz_pub_net` |
| IP asignada | `172.16.50.30` |
| Red lógica | `172.16.50.0/24` |
| Gateway lógico | `172.16.50.1` |
| Gateway Docker | `172.16.50.254` |
| Dominio de correo | `empresa.local` |
| Puerto SMTP | `25/TCP` |
| Servidor destino | `192.168.100.40:25` |

---

## 3. Flujo esperado de correo

El relay participa principalmente en el flujo de recepción y reenvío de correo.

```text
WAN / LAN
   |
   v
Firewall
   |
   v
Mail Relay
172.16.50.30
DMZ Pública
   |
   v
Firewall
   |
   v
Mail Server
192.168.100.40
DMZ Privada
   |
   v
Buzón del usuario
```

Ejemplo para `usuario1`:

```text
Un correo dirigido a usuario1@empresa.local llega al Mail Relay.
        |
        v
Postfix en el relay acepta el mensaje.
        |
        v
El relay consulta su configuración de transporte.
        |
        v
El relay reenvía el mensaje a 192.168.100.40:25.
        |
        v
El Mail Server interno almacena el mensaje en /home/usuario1/Maildir/new/.
```

Ejemplo para `usuario2`:

```text
Un correo dirigido a usuario2@empresa.local llega al Mail Relay.
        |
        v
Postfix en el relay acepta el mensaje.
        |
        v
El relay reenvía el mensaje a 192.168.100.40:25.
        |
        v
El Mail Server interno almacena el mensaje en /home/usuario2/Maildir/new/.
```

---

## 4. Justificación de seguridad

El Mail Relay está ubicado en la DMZ pública porque es el componente encargado de recibir tráfico SMTP antes de que este llegue al servidor interno.

La arquitectura separa funciones:

```text
Mail Relay  -> Recepción y reenvío SMTP
Mail Server -> Almacenamiento y lectura de buzones
```

Esto permite:

- Evitar exponer directamente los buzones internos.
- Separar la recepción SMTP del almacenamiento de correos.
- Controlar mediante firewall qué tráfico puede cruzar entre zonas.
- Reducir la superficie de exposición del Mail Server.
- Facilitar diagnóstico por capas.
- Mantener el Mail Server en una zona más protegida.

Política esperada:

| Flujo | Estado |
|---|---|
| WAN -> Mail Relay SMTP 25 | Permitido |
| Mail Relay -> Mail Server SMTP 25 | Permitido |
| WAN -> Mail Server directo | Bloqueado |
| LAN -> Mail Server IMAP 143 | Permitido |
| Mail Relay -> Mail Server IMAP 143 | No necesario |

---

## 5. Estructura del componente

```text
mail-relay/
├── Dockerfile
├── docker-compose.yml
├── README.md
├── postfix/
│   └── main.cf
└── scripts/
    └── start.sh
```

| Archivo | Función |
|---|---|
| `Dockerfile` | Construye la imagen del relay |
| `docker-compose.yml` | Define el contenedor, red e IP fija |
| `postfix/main.cf` | Configuración principal de Postfix |
| `scripts/start.sh` | Configura rutas y arranca servicios |
| `README.md` | Documentación del componente |

---

## 6. Dockerfile

El contenedor se construye a partir de `debian:12`.

Paquetes instalados:

| Paquete | Uso |
|---|---|
| `postfix` | Servidor SMTP para recibir y reenviar correo |
| `iputils-ping` | Pruebas ICMP |
| `telnet` | Pruebas manuales SMTP |
| `netcat-openbsd` | Pruebas de puertos TCP con `nc` |
| `iproute2` | Configuración y revisión de rutas |
| `procps` | Inspección de procesos |
| `rsyslog` | Logs en `/var/log/mail.log` |

Contenido esperado:

```dockerfile
FROM debian:12

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    postfix \
    iputils-ping \
    telnet \
    netcat-openbsd \
    iproute2 \
    procps \
    rsyslog \
    && apt-get clean

COPY postfix/main.cf /etc/postfix/main.cf
COPY scripts/start.sh /usr/local/bin/start.sh

RUN chmod +x /usr/local/bin/start.sh

EXPOSE 25

CMD ["/usr/local/bin/start.sh"]
```

---

## 7. Configuración de Postfix

Archivo:

```text
postfix/main.cf
```

Configuración esperada:

```conf
myhostname = mail-relay.empresa.local
mydomain = empresa.local
myorigin = $mydomain

inet_interfaces = all
inet_protocols = ipv4

mydestination = localhost

relay_domains = empresa.local
transport_maps = hash:/etc/postfix/transport

mynetworks = 127.0.0.0/8 10.38.32.0/24 172.16.50.0/24 192.168.100.0/24 220.200.20.0/24

smtpd_relay_restrictions = permit_mynetworks, reject_unauth_destination

maillog_file = /var/log/mail.log
```

---

## 8. Parámetros relevantes de Postfix

### 8.1 `myhostname`

```conf
myhostname = mail-relay.empresa.local
```

Define el nombre completo del relay.

---

### 8.2 `mydomain`

```conf
mydomain = empresa.local
```

Define el dominio usado en el laboratorio.

---

### 8.3 `mydestination`

```conf
mydestination = localhost
```

Indica que el relay no debe tratar `empresa.local` como dominio local.

Esto es importante porque el relay no almacena buzones. Solo reenvía correos hacia el servidor interno.

---

### 8.4 `relay_domains`

```conf
relay_domains = empresa.local
```

Indica que el relay está autorizado para reenviar correos destinados al dominio `empresa.local`.

---

### 8.5 `transport_maps`

```conf
transport_maps = hash:/etc/postfix/transport
```

Indica que Postfix debe usar una tabla de transporte para saber a dónde reenviar los correos.

La tabla de transporte debe apuntar el dominio `empresa.local` hacia el Mail Server interno:

```text
empresa.local smtp:[192.168.100.40]:25
```

Después de crear o modificar esta tabla, debe ejecutarse:

```bash
postmap /etc/postfix/transport
```

---

### 8.6 `mynetworks`

```conf
mynetworks = 127.0.0.0/8 10.38.32.0/24 172.16.50.0/24 192.168.100.0/24 220.200.20.0/24
```

Define redes consideradas confiables dentro del laboratorio.

---

### 8.7 `smtpd_relay_restrictions`

```conf
smtpd_relay_restrictions = permit_mynetworks, reject_unauth_destination
```

Permite el reenvío desde redes confiables y rechaza destinos no autorizados.

---

## 9. Tabla de transporte

Archivo esperado:

```text
/etc/postfix/transport
```

Contenido esperado:

```text
empresa.local smtp:[192.168.100.40]:25
```

Esta regla significa:

```text
Todo correo dirigido a empresa.local debe reenviarse por SMTP al servidor 192.168.100.40 en el puerto 25.
```

Después de crear el archivo, se debe generar la base de datos correspondiente:

```bash
postmap /etc/postfix/transport
```

Esto crea:

```text
/etc/postfix/transport.db
```

Postfix usa esta base para hacer el enrutamiento del correo.

---

## 10. Script de arranque

Archivo:

```text
scripts/start.sh
```

Contenido esperado:

```bash
#!/bin/bash

ip route add 192.168.100.0/24 via 172.16.50.1 || true
ip route add 220.200.20.0/24 via 172.16.50.1 || true
ip route add 10.38.32.0/24 via 172.16.50.1 || true

touch /var/log/mail.log
chmod 666 /var/log/mail.log

echo "empresa.local smtp:[192.168.100.40]:25" > /etc/postfix/transport
postmap /etc/postfix/transport

service rsyslog start
service postfix start

tail -f /var/log/mail.log
```

---

## 11. ¿Por qué se agregan rutas manualmente?

Docker usa su propio gateway en la red DMZ pública:

```text
172.16.50.254
```

Pero en la arquitectura del laboratorio el gateway legítimo es el firewall:

```text
172.16.50.1
```

Por eso el contenedor agrega rutas explícitas para enviar tráfico a otras redes usando el firewall y no el gateway Docker.

| Destino | Siguiente salto | Motivo |
|---|---|---|
| `192.168.100.0/24` | `172.16.50.1` | Llegar al Mail Server en DMZ privada |
| `220.200.20.0/24` | `172.16.50.1` | Comunicación con PCs de LAN |
| `10.38.32.0/24` | `172.16.50.1` | Comunicación con WAN |

Durante las pruebas se verificó que el relay tiene una ruta como:

```text
192.168.100.0/24 via 172.16.50.1 dev eth0
```

Esto permite que el tráfico hacia `192.168.100.40` pase por el firewall.

---

## 12. Docker Compose

Archivo:

```text
docker-compose.yml
```

Contenido esperado:

```yaml
services:
  mail-relay:
    build: .
    container_name: mail-relay
    hostname: mail-relay
    domainname: empresa.local
    cap_add:
      - NET_ADMIN
    networks:
      DMZ_Pub:
        ipv4_address: 172.16.50.30

networks:
  DMZ_Pub:
    external: true
    name: firewall_dmz_pub_net
```

---

## 13. Explicación del Docker Compose

### `build: .`

Construye la imagen usando el Dockerfile de esta carpeta.

---

### `container_name: mail-relay`

Asigna un nombre fijo al contenedor.

---

### `hostname` y `domainname`

Permiten que el contenedor se identifique como:

```text
mail-relay.empresa.local
```

---

### `cap_add: NET_ADMIN`

Es necesario para poder ejecutar:

```bash
ip route add ...
```

dentro del contenedor.

---

### `DMZ_Pub`

El contenedor se conecta a la red pública del firewall.

---

### `ipv4_address`

Asigna la IP oficial:

```text
172.16.50.30
```

---

### `external: true`

Indica que la red no la crea este `docker-compose.yml`.

Debe existir previamente en el stack principal del proyecto.

---

### `name: firewall_dmz_pub_net`

Indica el nombre real de la red Docker creada por el stack del firewall.

---

## 14. Dependencias externas

Este componente requiere que exista la red Docker:

```text
firewall_dmz_pub_net
```

También requiere que el firewall esté conectado a las redes correspondientes:

| Zona | IP del firewall |
|---|---|
| DMZ Pública | `172.16.50.1` |
| DMZ Privada | `192.168.100.1` |
| LAN | `220.200.20.2` |
| WAN | `10.38.32.2` |

El relay depende de que el firewall permita:

| Flujo | Puerto |
|---|---|
| WAN -> Mail Relay | TCP/25 |
| Mail Relay -> Mail Server | TCP/25 |

El Mail Server interno esperado es:

| Elemento | Valor |
|---|---|
| Contenedor | `mail-server` |
| IP | `192.168.100.40` |
| Puerto SMTP | `25/TCP` |
| Dominio | `empresa.local` |

---

## 15. Construcción y ejecución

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

Ver logs internos:

```bash
docker exec -it mail-relay bash
cat /var/log/mail.log
```

También puede levantarse junto con el mail-server desde la raíz del proyecto:

```bash
./start-mail-infra.sh
```

Para detener la infraestructura de correo:

```bash
./stop-mail-infra.sh
```

---

## 16. Orden correcto de arranque

El orden recomendado es:

```text
1. Firewall
2. Mail Server
3. Mail Relay
```

El firewall debe levantarse primero porque crea las redes Docker externas:

```text
firewall_dmz_pub_net
firewall_dmz_priv_net
```

Si estas redes no existen, el relay no puede iniciar.

---

## 17. Pruebas de conectividad

### Ver rutas del relay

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

También se puede verificar la ruta específica al Mail Server:

```bash
docker exec -it mail-relay bash
ip route get 192.168.100.40
```

Respuesta esperada:

```text
192.168.100.40 via 172.16.50.1 dev eth0 src 172.16.50.30
```

---

### Probar puerto SMTP del Mail Server

Desde el relay:

```bash
docker exec -it mail-relay bash
nc -vz 192.168.100.40 25
```

Respuesta esperada:

```text
Connection to 192.168.100.40 25 port [tcp/smtp] succeeded!
```

También puede probarse con Telnet:

```bash
docker exec -it mail-relay bash
telnet 192.168.100.40 25
```

Respuesta esperada:

```text
220 mail-server.empresa.local ESMTP Postfix
```

Cerrar Telnet:

```text
QUIT
```

Si la conexión queda trabada:

```text
Ctrl + ]
telnet> quit
```

---

## 18. Prueba SMTP desde el relay hacia el Mail Server

Desde el relay:

```bash
docker exec -it mail-relay bash
telnet 192.168.100.40 25
```

Enviar correo a `usuario1`:

```text
HELO relay.empresa.local
MAIL FROM:<relay@empresa.local>
RCPT TO:<usuario1@empresa.local>
DATA
Subject: Prueba desde el Mail Relay

Este correo fue enviado desde el relay hacia el servidor interno.
.
QUIT
```

Enviar correo a `usuario2`:

```text
HELO relay.empresa.local
MAIL FROM:<relay@empresa.local>
RCPT TO:<usuario2@empresa.local>
DATA
Subject: Prueba desde el Mail Relay para usuario2

Este correo fue enviado desde el relay hacia el buzón de usuario2.
.
QUIT
```

Una entrega correcta debe mostrar respuestas similares a:

```text
250 2.1.0 Ok
250 2.1.5 Ok
354 End data with <CR><LF>.<CR><LF>
250 2.0.0 Ok: queued
```

---

## 19. Verificación en el Mail Server

Después de enviar correos desde el relay, verificar en el `mail-server`:

```bash
docker exec -it mail-server bash
find /home/usuario1/Maildir -type f
find /home/usuario2/Maildir -type f
```

Leer correos nuevos:

```bash
docker exec -it mail-server bash
cat /home/usuario1/Maildir/new/*
cat /home/usuario2/Maildir/new/*
```

Ver asuntos:

```bash
docker exec -it mail-server bash
grep -R "^Subject:" /home/usuario1/Maildir /home/usuario2/Maildir
```

---

## 20. Sobre `ping`, `telnet` y `nc`

En esta infraestructura puede ocurrir que `ping` falle aunque SMTP funcione.

Esto puede pasar porque `ping` usa ICMP, y el firewall puede bloquear ICMP mientras permite TCP/25.

Por eso la prueba relevante para correo es:

```bash
nc -vz 192.168.100.40 25
```

o:

```bash
telnet 192.168.100.40 25
```

Si `nc` muestra conexión exitosa o `telnet` muestra el banner de Postfix, entonces la conectividad SMTP está funcionando aunque `ping` no responda.

---

## 21. Troubleshooting

### Error: red externa no encontrada

Mensaje típico:

```text
network firewall_dmz_pub_net declared as external, but could not be found
```

Solución:

```bash
docker network ls
```

La red debe existir antes de levantar el `mail-relay`.

Normalmente la crea el stack del firewall, por lo que primero debe levantarse el firewall.

---

### El relay no aparece en `docker ps`

Revisar contenedores detenidos:

```bash
docker ps -a
```

Revisar estado del compose:

```bash
cd mail-relay
docker compose ps
```

Ver logs:

```bash
docker compose logs --tail=100
```

---

### Error: no se puede agregar ruta

Verificar que el compose tenga:

```yaml
cap_add:
  - NET_ADMIN
```

---

### No se puede conectar al Mail Server

Revisar rutas en el relay:

```bash
docker exec -it mail-relay bash
ip route
```

Debe existir:

```text
192.168.100.0/24 via 172.16.50.1
```

Probar puerto SMTP:

```bash
docker exec -it mail-relay bash
nc -vz 192.168.100.40 25
```

Si falla, revisar:

- Que el Mail Server esté corriendo.
- Que Postfix esté escuchando en el puerto 25.
- Que el firewall permita `172.16.50.30 -> 192.168.100.40 TCP/25`.
- Que la ruta de retorno del Mail Server apunte hacia `192.168.100.1`.

---

### Postfix no reenvía al Mail Server

Revisar configuración activa:

```bash
docker exec -it mail-relay bash
postconf -n
```

Revisar tabla de transporte:

```bash
docker exec -it mail-relay bash
cat /etc/postfix/transport
```

Debe aparecer:

```text
empresa.local smtp:[192.168.100.40]:25
```

Verificar que existe la base generada:

```bash
docker exec -it mail-relay bash
ls -l /etc/postfix/transport.db
```

Si no existe, ejecutar:

```bash
docker exec -it mail-relay bash
postmap /etc/postfix/transport
service postfix restart
```

---

### Revisar logs del relay

```bash
docker exec -it mail-relay bash
tail -n 80 /var/log/mail.log
```

También desde el host:

```bash
docker logs mail-relay
```

---

## 22. Comandos útiles

Entrar al contenedor:

```bash
docker exec -it mail-relay bash
```

Reiniciar:

```bash
docker restart mail-relay
```

Reconstruir:

```bash
cd mail-relay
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

Ver procesos:

```bash
docker exec -it mail-relay bash
ps aux
```

Ver puertos abiertos:

```bash
docker exec -it mail-relay bash
ss -tlnp
```

o:

```bash
docker exec -it mail-relay bash
netstat -tulpn
```

Ver rutas:

```bash
docker exec -it mail-relay bash
ip route
```

Ver logs:

```bash
docker exec -it mail-relay bash
tail -n 80 /var/log/mail.log
```

---

## 23. Integración con el proyecto general

Este contenedor está diseñado para integrarse con el stack principal del proyecto de redes.

Requiere:

- Red Docker `firewall_dmz_pub_net`.
- Firewall en `172.16.50.1`.
- Mail Server en `192.168.100.40`.
- Reglas de firewall para SMTP.
- Política restrictiva con permisos explícitos.

El relay debe estar en la DMZ pública y el Mail Server debe permanecer en la DMZ privada.

---

## 24. Estado validado

Durante las pruebas se confirmó:

```text
[OK] El contenedor mail-relay levanta correctamente.
[OK] El relay tiene IP 172.16.50.30.
[OK] El relay tiene ruta hacia 192.168.100.0/24 vía 172.16.50.1.
[OK] El relay alcanza al Mail Server en 192.168.100.40:25.
[OK] El Mail Server responde con banner SMTP de Postfix.
[OK] Se pueden enviar correos desde el relay a usuario1@empresa.local.
[OK] Se pueden enviar correos desde el relay a usuario2@empresa.local.
[OK] Los correos llegan y se almacenan en los buzones Maildir del Mail Server.
```
