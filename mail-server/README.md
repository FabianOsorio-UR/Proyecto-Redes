# Mail Server Interno - Proyecto de Redes de Computadores

Este componente implementa un **servidor de correo interno** usando **Postfix** y **Dovecot** dentro de un contenedor Docker.

Su función principal es recibir los correos entregados por el **Mail Relay** ubicado en la DMZ pública y almacenarlos en buzones locales para que los usuarios puedan consultarlos mediante IMAP.

Este servidor forma parte de una infraestructura segmentada con firewall central basado en `nftables`, donde el tráfico entre zonas está controlado bajo una política de **default drop**.

---

## 1. Rol del componente

El `mail-server` representa el servidor interno donde realmente viven los buzones de correo.

Este servidor:

- Recibe correos por SMTP en el puerto `25`.
- Acepta correos para el dominio `empresa.local`.
- Almacena mensajes en buzones locales tipo `Maildir`.
- Expone IMAP en el puerto `143` para lectura de correo.
- Crea usuarios locales de prueba.
- No está pensado para recibir tráfico SMTP directamente desde la LAN o WAN.
- Recibe correo principalmente desde el Mail Relay `172.16.50.30`.

---

## 2. Ubicación en la topología

| Elemento | Valor |
|---|---|
| Componente | Mail Server Interno |
| Contenedor | `mail-server` |
| Imagen base | `debian:12` |
| Servicios principales | Postfix + Dovecot |
| Zona | `DMZ_Priv` |
| IP asignada | `192.168.100.40` |
| Red lógica | `192.168.100.0/24` |
| Gateway lógico | `192.168.100.1` |
| Gateway Docker | `192.168.100.254` |
| Dominio de correo | `empresa.local` |
| Puerto SMTP | `25/TCP` |
| Puerto IMAP | `143/TCP` |

---

## 3. Flujo esperado de correo

El servidor interno participa en dos flujos principales.

### 3.1 Recepción de correo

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
Un correo dirigido a usuario1@empresa.local llega al Mail Relay.
        |
        v
El Mail Relay consulta su tabla transport.
        |
        v
El Relay reenvía el correo a 192.168.100.40:25.
        |
        v
Postfix en el Mail Server acepta el mensaje.
        |
        v
El mensaje se almacena en /home/usuario1/Maildir/new/.
```

### 3.2 Lectura de correo desde PCs

```text
PC1 / PC2
LAN
   |
   v
Firewall
   |
   v
Mail Server
192.168.100.40:143
```

Los usuarios leen el correo directamente desde el `mail-server` usando IMAP.

---

## 4. Justificación de seguridad

El Mail Server está ubicado en `DMZ_Priv` porque almacena información sensible: los buzones de los usuarios.

La arquitectura separa funciones:

```text
Mail Relay  -> Recepción y reenvío SMTP
Mail Server -> Almacenamiento y lectura de buzones
```

Esto permite:

- Evitar exponer directamente los buzones a la red pública.
- Mantener el servidor interno aislado en una zona privada.
- Permitir que el firewall controle qué zonas pueden acceder al servidor.
- Autorizar únicamente flujos necesarios.
- Separar la recepción de correo del almacenamiento.
- Facilitar auditoría y diagnóstico por componente.

Política esperada:

```text
WAN -> Mail Relay SMTP 25                  Permitido
Mail Relay -> Mail Server SMTP 25          Permitido
LAN -> Mail Server IMAP 143                Permitido
LAN -> Mail Server SMTP 25 directo         No recomendado
WAN -> Mail Server directo                 Bloqueado
```

---

## 5. Estructura del componente

```text
mail-server/
├── Dockerfile
├── docker-compose.yml
├── README.md
├── postfix/
│   └── main.cf
├── dovecot/
│   └── dovecot.conf
└── scripts/
    └── start.sh
```

| Archivo | Función |
|---|---|
| `Dockerfile` | Construye la imagen del servidor interno |
| `docker-compose.yml` | Define el contenedor, red e IP fija |
| `postfix/main.cf` | Configuración principal del servidor SMTP |
| `dovecot/dovecot.conf` | Configuración del servicio IMAP |
| `scripts/start.sh` | Configura rutas, crea usuarios y arranca servicios |
| `README.md` | Documentación del componente |

---

## 6. Dockerfile

El contenedor se construye a partir de `debian:12`.

Paquetes instalados:

| Paquete | Uso |
|---|---|
| `postfix` | Servidor SMTP para recibir correo |
| `dovecot-core` | Núcleo del servidor Dovecot |
| `dovecot-imapd` | Servicio IMAP |
| `mailutils` | Herramientas básicas de correo |
| `net-tools` | Utilidades de red |
| `iputils-ping` | Pruebas ICMP |
| `telnet` | Pruebas manuales SMTP/IMAP |
| `procps` | Inspección de procesos |
| `rsyslog` | Logs en `/var/log/mail.log` |
| `iproute2` | Configuración de rutas |

Contenido esperado:

```Dockerfile
FROM debian:12

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    postfix \
    dovecot-core \
    dovecot-imapd \
    mailutils \
    net-tools \
    iputils-ping \
    telnet \
    procps \
    rsyslog \
    iproute2 \
    && apt-get clean

COPY postfix/main.cf /etc/postfix/main.cf
COPY dovecot/dovecot.conf /etc/dovecot/dovecot.conf
COPY scripts/start.sh /usr/local/bin/start.sh

RUN chmod +x /usr/local/bin/start.sh

EXPOSE 25 143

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
myhostname = mail-server.empresa.local
mydomain = empresa.local
myorigin = $mydomain

inet_interfaces = all
inet_protocols = ipv4

mydestination = $myhostname, localhost.$mydomain, localhost, $mydomain

home_mailbox = Maildir/

mynetworks = 127.0.0.0/8 10.38.32.0/24 172.16.50.0/24 192.168.100.0/24 220.200.20.0/24

smtpd_relay_restrictions = permit_mynetworks, reject_unauth_destination

maillog_file = /var/log/mail.log
```

### Parámetros relevantes

#### `myhostname`

```ini
myhostname = mail-server.empresa.local
```

Define el nombre completo del servidor.

#### `mydomain`

```ini
mydomain = empresa.local
```

Define el dominio de correo usado en el laboratorio.

#### `mydestination`

```ini
mydestination = $myhostname, localhost.$mydomain, localhost, $mydomain
```

Indica que este servidor sí debe aceptar y entregar localmente los correos dirigidos a `empresa.local`.

Esto es una diferencia importante con el relay.  
El relay no guarda correos; el Mail Server sí.

#### `home_mailbox`

```ini
home_mailbox = Maildir/
```

Indica que los mensajes se almacenan en formato `Maildir` dentro del directorio home de cada usuario.

Ejemplo:

```text
/home/usuario1/Maildir/new/
```

#### `mynetworks`

```ini
mynetworks = 127.0.0.0/8 10.38.32.0/24 172.16.50.0/24 192.168.100.0/24 220.200.20.0/24
```

Define redes consideradas confiables dentro del laboratorio.

#### `smtpd_relay_restrictions`

```ini
smtpd_relay_restrictions = permit_mynetworks, reject_unauth_destination
```

Permite tráfico desde redes confiables y rechaza destinos no autorizados.

---

## 8. Configuración de Dovecot

Archivo:

```text
dovecot/dovecot.conf
```

Configuración esperada:

```conf
protocols = imap
listen = *

disable_plaintext_auth = no
auth_mechanisms = plain login

mail_location = maildir:~/Maildir

ssl = no

passdb {
  driver = pam
}

userdb {
  driver = passwd
}

service imap-login {
  inet_listener imap {
    port = 143
  }
}
```

### Parámetros relevantes

#### `protocols`

```conf
protocols = imap
```

Activa el protocolo IMAP.

#### `listen`

```conf
listen = *
```

Permite escuchar en todas las interfaces del contenedor.

#### `mail_location`

```conf
mail_location = maildir:~/Maildir
```

Le dice a Dovecot dónde están los correos de cada usuario.

#### `ssl = no`

Desactiva TLS para simplificar el laboratorio.

En un entorno real, esto no sería recomendable. Para producción debería usarse IMAPS en el puerto `993`.

#### `passdb` y `userdb`

```conf
passdb {
  driver = pam
}

userdb {
  driver = passwd
}
```

Dovecot usa usuarios del sistema Linux para autenticación.

---

## 9. Usuarios y buzones

El servidor crea dos usuarios de prueba:

| Usuario | Contraseña | Correo |
|---|---|---|
| `usuario1` | `1234` | `usuario1@empresa.local` |
| `usuario2` | `1234` | `usuario2@empresa.local` |

Cada usuario tiene un buzón tipo Maildir:

```text
/home/usuario1/Maildir/
├── cur/
├── new/
└── tmp/
```

Cuando llega un correo nuevo, debe aparecer en:

```text
/home/usuario1/Maildir/new/
```

---

## 10. Script de arranque

Archivo:

```text
scripts/start.sh
```

Contenido esperado:

```bash
#!/bin/bash

ip route add 172.16.50.0/24 via 192.168.100.1 || true
ip route add 220.200.20.0/24 via 192.168.100.1 || true
ip route add 10.38.32.0/24 via 192.168.100.1 || true

touch /var/log/mail.log
chmod 666 /var/log/mail.log

if ! id usuario1 >/dev/null 2>&1; then
    useradd -m usuario1
    echo "usuario1:1234" | chpasswd
    mkdir -p /home/usuario1/Maildir/{cur,new,tmp}
    chown -R usuario1:usuario1 /home/usuario1/Maildir
fi

if ! id usuario2 >/dev/null 2>&1; then
    useradd -m usuario2
    echo "usuario2:1234" | chpasswd
    mkdir -p /home/usuario2/Maildir/{cur,new,tmp}
    chown -R usuario2:usuario2 /home/usuario2/Maildir
fi

service rsyslog start
service postfix start
service dovecot start

tail -f /var/log/mail.log
```

### ¿Por qué se agregan rutas manualmente?

Docker usa su propio gateway en la red `DMZ_Priv`:

```text
192.168.100.254
```

Pero en la arquitectura del laboratorio el gateway legítimo es el firewall:

```text
192.168.100.1
```

Por eso el contenedor agrega rutas explícitas para enviar tráfico a otras redes usando el firewall y no el gateway Docker.

### Rutas agregadas

| Destino | Siguiente salto | Motivo |
|---|---|---|
| `172.16.50.0/24` | `192.168.100.1` | Responder al Mail Relay en DMZ_Pub |
| `220.200.20.0/24` | `192.168.100.1` | Responder a PCs de LAN |
| `10.38.32.0/24` | `192.168.100.1` | Responder tráfico desde WAN |

---

## 11. Docker Compose

Archivo:

```text
docker-compose.yml
```

Contenido esperado:

```yaml
services:
  mail-server:
    build: .
    container_name: mail-server
    hostname: mail-server
    domainname: empresa.local
    cap_add:
      - NET_ADMIN
    networks:
      DMZ_Priv:
        ipv4_address: 192.168.100.40

networks:
  DMZ_Priv:
    external: true
```

### Explicación

#### `build: .`

Construye la imagen usando el `Dockerfile` de esta carpeta.

#### `container_name: mail-server`

Asigna un nombre fijo al contenedor.

#### `hostname` y `domainname`

Permiten que el contenedor se identifique como:

```text
mail-server.empresa.local
```

#### `cap_add: NET_ADMIN`

Necesario para poder ejecutar:

```bash
ip route add ...
```

dentro del contenedor.

#### `DMZ_Priv`

El contenedor se conecta a la red oficial `DMZ_Priv`.

#### `ipv4_address`

Asigna la IP oficial:

```text
192.168.100.40
```

#### `external: true`

Indica que la red `DMZ_Priv` no la crea este `docker-compose.yml`.  
Debe existir previamente en el stack principal del proyecto.

---

## 12. Dependencias externas

Este componente requiere que exista la red Docker:

```text
DMZ_Priv
```

También requiere que el firewall esté conectado a:

```text
DMZ_Pub:  172.16.50.1
DMZ_Priv: 192.168.100.1
LAN:      220.200.20.2
WAN:      10.38.32.2
```

El servidor depende de que el firewall permita:

```text
DMZ_Pub Mail Relay -> DMZ_Priv Mail Server TCP/25
LAN -> DMZ_Priv Mail Server TCP/143
```

Opcionalmente, para correo saliente:

```text
DMZ_Priv Mail Server -> DMZ_Pub Mail Relay TCP/25
```

---

## 13. Construcción y ejecución

Desde la carpeta `mail-server/`:

```bash
docker compose up -d --build
```

Verificar que el contenedor está activo:

```bash
docker ps
```

Ver logs:

```bash
docker logs mail-server
```

Ver logs internos:

```bash
docker exec -it mail-server bash
cat /var/log/mail.log
```

---

## 14. Pruebas de conectividad

### Ver rutas del contenedor

```bash
docker exec -it mail-server bash
ip route
```

Se espera ver rutas similares a:

```text
172.16.50.0/24 via 192.168.100.1
220.200.20.0/24 via 192.168.100.1
10.38.32.0/24 via 192.168.100.1
```

### Ver servicios

```bash
docker exec -it mail-server bash
service postfix status
docker exec -it mail-server bash
service dovecot status
```

### Ver usuarios

```bash
docker exec -it mail-server bash
id usuario1
docker exec -it mail-server bash
id usuario2
```

### Ver buzones

```bash
docker exec -it mail-server bash
ls -R /home/usuario1/Maildir
```

---

## 15. Prueba SMTP directa al servidor

Esta prueba verifica que Postfix recibe correo y lo almacena.

Desde dentro del contenedor:

```bash
docker exec -it mail-server bash
telnet localhost 25
```

Luego escribir:

```text
HELO test.local
MAIL FROM:<test@empresa.local>
RCPT TO:<usuario1@empresa.local>
DATA
Subject: Prueba directa al Mail Server

Este correo fue entregado directamente al servidor interno.
.
QUIT
```

Verificar buzón:

```bash
docker exec -it mail-server bash
find /home/usuario1/Maildir -type f
```

Leer correo:

```bash
docker exec -it mail-server bash
cat /home/usuario1/Maildir/new/*
```

---

## 16. Prueba desde el Mail Relay

Desde el contenedor `mail-relay`:

```bash
docker exec -it mail-relay bash
telnet 192.168.100.40 25
```

Luego:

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

Verificar en el servidor:

```bash
docker exec -it mail-server bash
find /home/usuario1/Maildir -type f
```

---

## 17. Prueba IMAP desde PC

Desde PC1 o PC2:

```bash
telnet 192.168.100.40 143
```

Respuesta esperada:

```text
* OK Dovecot ready.
```

Prueba de autenticación manual:

```text
a login usuario1 1234
b select INBOX
c logout
```

---

## 18. Troubleshooting

### Error: red externa no encontrada

Mensaje típico:

```text
network DMZ_Priv declared as external, but could not be found
```

Solución:

Verificar redes:

```bash
docker network ls
```

Para prueba local aislada:

```bash
docker network create --subnet=192.168.100.0/24 --gateway=192.168.100.254 DMZ_Priv
```

### Error: no se puede agregar ruta

Verificar que el compose tenga:

```yaml
cap_add:
  - NET_ADMIN
```

### No se reciben correos desde el relay

Revisar:

```bash
docker exec -it mail-server bash
ip route
docker exec -it mail-server bash
cat /var/log/mail.log
docker exec -it mail-server bash
service postfix status
```

También revisar desde el relay:

```bash
docker exec -it mail-relay bash
telnet 192.168.100.40 25
```

### Dovecot no responde

Revisar servicio:

```bash
docker exec -it mail-server bash
service dovecot status
```

Revisar puerto:

```bash
docker exec -it mail-server bash
netstat -tulpn
```

### Usuario no puede iniciar sesión IMAP

Verificar usuario:

```bash
docker exec -it mail-server bash
id usuario1
```

Verificar contraseña recreando el usuario si es necesario:

```bash
docker exec -it mail-server bash
echo "usuario1:1234" | chpasswd
```

### Buzón vacío

Revisar si hay archivos en:

```bash
docker exec -it mail-server bash
find /home/usuario1/Maildir -type f
```

Revisar logs:

```bash
docker exec -it mail-server bash
cat /var/log/mail.log
```

---

## 19. Comandos útiles

Entrar al contenedor:

```bash
docker exec -it mail-server bash
```

Reiniciar:

```bash
docker restart mail-server
```

Reconstruir:

```bash
docker compose down
docker compose up -d --build
```

Ver configuración activa de Postfix:

```bash
docker exec -it mail-server bash
postconf -n
```

Ver cola de correo:

```bash
docker exec -it mail-server bash
mailq
```

Ver procesos:

```bash
docker exec -it mail-server bash
ps aux
```

Ver puertos abiertos:

```bash
docker exec -it mail-server bash
netstat -tulpn
```

---

## 20. Integración con el proyecto general

Este contenedor está diseñado para integrarse con el stack principal del proyecto de redes.

Requiere:

- Red `DMZ_Priv`.
- Firewall en `192.168.100.1`.
- Mail Relay en `172.16.50.30`.
- Reglas de firewall para SMTP e IMAP.
- PCs con rutas hacia el firewall.
- Política de `default drop` con permisos explícitos.

No debe conectarse directamente a `DMZ_Pub`, porque eso rompería la segmentación de red.

---

## 21. Estado esperado

Al finalizar la integración, debe cumplirse:

```text
[OK] El contenedor mail-server levanta correctamente.
[OK] Postfix escucha en el puerto 25.
[OK] Dovecot escucha en el puerto 143.
[OK] El servidor tiene IP 192.168.100.40.
[OK] El servidor enruta hacia otras redes vía 192.168.100.1.
[OK] El servidor recibe correo desde el Mail Relay.
[OK] Los correos se guardan en /home/usuario/Maildir/new/.
[OK] Los usuarios pueden leer correo mediante IMAP.
```


