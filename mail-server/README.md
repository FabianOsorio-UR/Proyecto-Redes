# Mail Server Interno - Proyecto de Redes de Computadores

Este componente implementa un servidor de correo interno usando **Postfix** y **Dovecot** dentro de un contenedor Docker.

Su función principal es recibir los correos entregados por el **Mail Relay** ubicado en la DMZ pública y almacenarlos en buzones locales para que los usuarios puedan consultarlos mediante IMAP.

Este servidor forma parte de una infraestructura segmentada con firewall central, donde el tráfico entre zonas está controlado bajo una política restrictiva.

---

## 1. Rol del componente

El `mail-server` representa el servidor interno donde realmente viven los buzones de correo.

Este servidor:

- Recibe correos por SMTP en el puerto `25/TCP`.
- Acepta correos para el dominio `empresa.local`.
- Almacena mensajes en buzones locales tipo Maildir.
- Expone IMAP en el puerto `143/TCP` para lectura de correo.
- Crea usuarios locales de prueba.
- Recibe correo principalmente desde el Mail Relay `172.16.50.30`.
- Guarda los buzones en un volumen Docker para que los correos sean persistentes.
- No está pensado para recibir tráfico SMTP directamente desde la WAN.
- No debe conectarse directamente a la DMZ pública, porque eso rompería la segmentación planteada.

---

## 2. Ubicación en la topología

| Elemento | Valor |
|---|---|
| Componente | Mail Server Interno |
| Contenedor | `mail-server` |
| Imagen base | `debian:12` |
| Servicios principales | Postfix + Dovecot |
| Zona | DMZ Privada |
| Red Docker | `firewall_dmz_priv_net` |
| IP asignada | `192.168.100.40` |
| Red lógica | `192.168.100.0/24` |
| Gateway lógico | `192.168.100.1` |
| Gateway Docker | `192.168.100.254` |
| Dominio de correo | `empresa.local` |
| Puerto SMTP | `25/TCP` |
| Puerto IMAP | `143/TCP` |

---

## 3. Flujo esperado de correo

El servidor interno participa principalmente en dos flujos:

1. Recepción de correos desde el Mail Relay.
2. Lectura de correos desde los PCs de los usuarios mediante IMAP.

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
El Mail Relay reenvía el correo a 192.168.100.40:25.
        |
        v
Postfix en el Mail Server acepta el mensaje.
        |
        v
El mensaje se almacena en /home/usuario1/Maildir/new/.
```

Ejemplo para `usuario2`:

```text
Un correo dirigido a usuario2@empresa.local llega al Mail Relay.
        |
        v
El Mail Relay reenvía el correo a 192.168.100.40:25.
        |
        v
Postfix en el Mail Server acepta el mensaje.
        |
        v
El mensaje se almacena en /home/usuario2/Maildir/new/.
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

El Mail Server está ubicado en la DMZ privada porque almacena información sensible: los buzones de los usuarios.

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

| Flujo | Estado |
|---|---|
| WAN -> Mail Relay SMTP 25 | Permitido |
| Mail Relay -> Mail Server SMTP 25 | Permitido |
| LAN -> Mail Server IMAP 143 | Permitido |
| LAN -> Mail Server SMTP 25 directo | No recomendado |
| WAN -> Mail Server directo | Bloqueado |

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
| `docker-compose.yml` | Define el contenedor, red, IP fija y volumen persistente |
| `postfix/main.cf` | Configuración principal del servidor SMTP |
| `dovecot/dovecot.conf` | Configuración del servicio IMAP |
| `scripts/start.sh` | Configura rutas, crea usuarios, crea buzones y arranca servicios |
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

```dockerfile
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

```conf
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

### 7.1 `myhostname`

```conf
myhostname = mail-server.empresa.local
```

Define el nombre completo del servidor.

### 7.2 `mydomain`

```conf
mydomain = empresa.local
```

Define el dominio de correo usado en el laboratorio.

### 7.3 `mydestination`

```conf
mydestination = $myhostname, localhost.$mydomain, localhost, $mydomain
```

Indica que este servidor sí debe aceptar y entregar localmente los correos dirigidos a `empresa.local`.

Esto es una diferencia importante con el relay. El relay no guarda correos; el Mail Server sí.

### 7.4 `home_mailbox`

```conf
home_mailbox = Maildir/
```

Indica que los mensajes se almacenan en formato Maildir dentro del directorio home de cada usuario.

Ejemplo:

```text
/home/usuario1/Maildir/new/
```

### 7.5 `mynetworks`

```conf
mynetworks = 127.0.0.0/8 10.38.32.0/24 172.16.50.0/24 192.168.100.0/24 220.200.20.0/24
```

Define redes consideradas confiables dentro del laboratorio.

### 7.6 `smtpd_relay_restrictions`

```conf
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

### 8.1 `protocols`

```conf
protocols = imap
```

Activa el protocolo IMAP.

### 8.2 `listen`

```conf
listen = *
```

Permite escuchar en todas las interfaces del contenedor.

### 8.3 `mail_location`

```conf
mail_location = maildir:~/Maildir
```

Le dice a Dovecot dónde están los correos de cada usuario.

### 8.4 `ssl = no`

```conf
ssl = no
```

Desactiva TLS para simplificar el laboratorio.

En un entorno real, esto no sería recomendable. Para producción debería usarse IMAPS en el puerto `993`.

### 8.5 `passdb` y `userdb`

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

Cada usuario tiene un buzón tipo Maildir.

Para `usuario1`:

```text
/home/usuario1/Maildir/
├── cur/
├── new/
└── tmp/
```

Para `usuario2`:

```text
/home/usuario2/Maildir/
├── cur/
├── new/
└── tmp/
```

Cuando llega un correo nuevo, debe aparecer en:

```text
/home/usuario1/Maildir/new/
/home/usuario2/Maildir/new/
```

---

## 10. Persistencia de correos

Los correos quedan guardados en los buzones Maildir de cada usuario:

```text
/home/usuario1/Maildir/
/home/usuario2/Maildir/
```

Para evitar que los correos se pierdan al recrear el contenedor, el `docker-compose.yml` monta un volumen Docker sobre `/home`.

Esto permite que los correos persistan después de ejecutar:

```bash
docker compose down
docker compose up -d --build
```

No se debe usar:

```bash
docker compose down -v
```

porque `-v` elimina los volúmenes y borra los correos almacenados.

---

## 11. Script de arranque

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

---

## 12. ¿Por qué se agregan rutas manualmente?

Docker usa su propio gateway en la red DMZ privada:

```text
192.168.100.254
```

Pero en la arquitectura del laboratorio el gateway legítimo es el firewall:

```text
192.168.100.1
```

Por eso el contenedor agrega rutas explícitas para enviar tráfico a otras redes usando el firewall y no el gateway Docker.

| Destino | Siguiente salto | Motivo |
|---|---|---|
| `172.16.50.0/24` | `192.168.100.1` | Responder al Mail Relay en DMZ pública |
| `220.200.20.0/24` | `192.168.100.1` | Responder a PCs de LAN |
| `10.38.32.0/24` | `192.168.100.1` | Responder tráfico desde WAN |

---

## 13. Docker Compose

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
    volumes:
      - mail_data:/home
    networks:
      DMZ_Priv:
        ipv4_address: 192.168.100.40

volumes:
  mail_data:

networks:
  DMZ_Priv:
    external: true
    name: firewall_dmz_priv_net
```

---

## 14. Explicación del Docker Compose

### `build: .`

Construye la imagen usando el Dockerfile de esta carpeta.

### `container_name: mail-server`

Asigna un nombre fijo al contenedor.

### `hostname` y `domainname`

Permiten que el contenedor se identifique como:

```text
mail-server.empresa.local
```

### `cap_add: NET_ADMIN`

Es necesario para poder ejecutar:

```bash
ip route add ...
```

dentro del contenedor.

### `volumes`

```yaml
volumes:
  - mail_data:/home
```

Monta un volumen persistente sobre `/home`.

Como los buzones están en:

```text
/home/usuario1/Maildir/
/home/usuario2/Maildir/
```

este volumen permite que los correos persistan aunque el contenedor sea detenido y levantado nuevamente.

### `DMZ_Priv`

El contenedor se conecta a la red privada del firewall.

### `ipv4_address`

Asigna la IP oficial:

```text
192.168.100.40
```

### `external: true`

Indica que la red no la crea este `docker-compose.yml`.

Debe existir previamente en el stack principal del proyecto.

### `name: firewall_dmz_priv_net`

Indica el nombre real de la red Docker creada por el stack del firewall.

---

## 15. Dependencias externas

Este componente requiere que exista la red Docker:

```text
firewall_dmz_priv_net
```

También requiere que el firewall esté conectado a las redes correspondientes:

| Zona | IP del firewall |
|---|---|
| DMZ Pública | `172.16.50.1` |
| DMZ Privada | `192.168.100.1` |
| LAN | `220.200.20.2` |
| WAN | `10.38.32.2` |

El servidor depende de que el firewall permita:

| Flujo | Puerto |
|---|---|
| Mail Relay -> Mail Server | TCP/25 |
| LAN -> Mail Server | TCP/143 |

Opcionalmente, para correo saliente:

| Flujo | Puerto |
|---|---|
| Mail Server -> Mail Relay | TCP/25 |

---

## 16. Construcción y ejecución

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

También puede levantarse junto con el relay desde la raíz del proyecto:

```bash
./start-mail-infra.sh
```

Para detener la infraestructura de correo:

```bash
./stop-mail-infra.sh
```

---

## 17. Pruebas de conectividad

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
docker exec -it mail-server bash
ls -R /home/usuario2/Maildir
```

---

## 18. Prueba SMTP directa al servidor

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

## 19. Prueba desde el Mail Relay

Desde el contenedor `mail-relay`:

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

Verificar en el servidor:

```bash
docker exec -it mail-server bash
find /home/usuario1/Maildir -type f
find /home/usuario2/Maildir -type f
```

---

## 20. Ver correos almacenados

Listar todos los correos:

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

Contar correos:

```bash
docker exec -it mail-server bash
find /home/usuario1/Maildir -type f | wc -l
docker exec -it mail-server bash
find /home/usuario2/Maildir -type f | wc -l
```

Ver asuntos:

```bash
docker exec -it mail-server bash
grep -R "^Subject:" /home/usuario1/Maildir /home/usuario2/Maildir
```

---

## 21. Prueba de persistencia

Esta prueba verifica que los correos no se pierden después de detener y volver a levantar el contenedor.

Primero, enviar correos a `usuario1` y `usuario2`.

Luego verificar que existen:

```bash
docker exec -it mail-server bash
find /home/usuario1/Maildir -type f
find /home/usuario2/Maildir -type f
```

Después detener el contenedor:

```bash
cd mail-server
docker compose down
```

Levantarlo de nuevo:

```bash
docker compose up -d --build
```

Verificar nuevamente:

```bash
docker exec -it mail-server bash
find /home/usuario1/Maildir -type f
find /home/usuario2/Maildir -type f
```

Si los archivos siguen apareciendo, el volumen funciona correctamente.

No usar:

```bash
docker compose down -v
```

porque elimina el volumen y borra los correos.

---

## 22. Prueba IMAP desde PC

Desde un PC contenerizado de la LAN:

```bash
telnet 192.168.100.40 143
```

Respuesta esperada:

```text
* OK Dovecot ready.
```

Prueba de autenticación manual para `usuario1`:

```text
a login usuario1 1234
b select INBOX
c fetch 1:* body[]
d logout
```

Prueba de autenticación manual para `usuario2`:

```text
a login usuario2 1234
b select INBOX
c fetch 1:* body[]
d logout
```

---

## 23. Troubleshooting

### Error: red externa no encontrada

Mensaje típico:

```text
network firewall_dmz_priv_net declared as external, but could not be found
```

Solución:

```bash
docker network ls
```

La red debe existir antes de levantar el `mail-server`. Normalmente la crea el stack del firewall.

### Error: no se puede agregar ruta

Verificar que el compose tenga:

```yaml
cap_add:
  - NET_ADMIN
```

### No se reciben correos desde el relay

Revisar en el mail-server:

```bash
docker exec -it mail-server bash
ip route
docker exec -it mail-server bash
cat /var/log/mail.log
docker exec -it mail-server bash
service postfix status
```

Revisar desde el relay:

```bash
docker exec -it mail-relay bash
telnet 192.168.100.40 25
```

También puede probarse con:

```bash
docker exec -it mail-relay bash
nc -vz 192.168.100.40 25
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
docker exec -it mail-server bash
id usuario2
```

Verificar contraseña recreándola si es necesario:

```bash
docker exec -it mail-server bash
echo "usuario1:1234" | chpasswd
docker exec -it mail-server bash
echo "usuario2:1234" | chpasswd
```

### Buzón vacío

Revisar si hay archivos en:

```bash
docker exec -it mail-server bash
find /home/usuario1/Maildir -type f
docker exec -it mail-server bash
find /home/usuario2/Maildir -type f
```

Revisar logs:

```bash
docker exec -it mail-server bash
cat /var/log/mail.log
```

### Los correos no persisten

Verificar que el volumen esté montado:

```bash
docker inspect mail-server | grep -A 20 Mounts
```

Debe aparecer una entrada con destino:

```text
/home
```

Ver volúmenes:

```bash
docker volume ls
```

No usar:

```bash
docker compose down -v
```

porque elimina el volumen.

---

## 24. Comandos útiles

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

Ver logs:

```bash
docker exec -it mail-server bash
tail -n 80 /var/log/mail.log
```

---

## 25. Integración con el proyecto general

Este contenedor está diseñado para integrarse con el stack principal del proyecto de redes.

Requiere:

- Red Docker `firewall_dmz_priv_net`.
- Firewall en `192.168.100.1`.
- Mail Relay en `172.16.50.30`.
- Reglas de firewall para SMTP e IMAP.
- PCs con rutas hacia el firewall.
- Política restrictiva con permisos explícitos.

No debe conectarse directamente a la DMZ pública, porque eso rompería la segmentación de red.

---

## 26. Estado validado

Durante las pruebas se confirmó:

```text
[OK] El contenedor mail-server levanta correctamente.
[OK] Postfix escucha en el puerto 25.
[OK] Dovecot escucha en el puerto 143.
[OK] El servidor tiene IP 192.168.100.40.
[OK] El servidor enruta hacia otras redes vía 192.168.100.1.
[OK] El Mail Relay alcanza al Mail Server por SMTP.
[OK] Se pueden enviar correos a usuario1@empresa.local.
[OK] Se pueden enviar correos a usuario2@empresa.local.
[OK] Los correos se guardan en /home/usuario/Maildir/new/.
[OK] Los correos persisten después de detener y volver a levantar el contenedor.
```
