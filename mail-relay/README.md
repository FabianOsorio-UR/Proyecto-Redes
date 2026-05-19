# Mail Relay - Proyecto de Redes de Computadores

Este componente implementa un **relay de correo SMTP seguro** usando Postfix dentro de un contenedor Docker.

Su función principal es recibir correos enviados desde los equipos de la LAN mediante **SMTP Submission autenticado en el puerto 587/TCP con STARTTLS obligatorio**, validar la identidad del remitente y reenviar los mensajes hacia el servidor de correo interno ubicado en la DMZ privada.

El relay también recibe correo externo desde la WAN por SMTP 25/TCP, pero bajo políticas restrictivas para evitar spoofing del dominio interno y evitar que el servidor funcione como open relay.

El relay no almacena buzones de usuarios. Su objetivo es actuar como intermediario seguro entre clientes internos, redes externas y el Mail Server interno.

Este componente forma parte de una infraestructura segmentada con firewall central, donde el tráfico entre zonas está controlado bajo una política restrictiva.

---

## 1. Rol del componente

El `mail-relay` representa el punto intermedio para el envío y recepción controlada de correo.

Este servidor:

- Recibe conexiones SMTP autenticadas en el puerto 587/TCP desde los PCs de la LAN.
- Exige STARTTLS antes de permitir autenticación SMTP.
- Exige autenticación SMTP antes de aceptar correos de usuarios internos.
- Valida que cada usuario autenticado solo pueda enviar con su propio remitente.
- Recibe correo externo desde WAN por SMTP 25/TCP.
- Bloquea remitentes internos `@empresa.local` cuando llegan desde SMTP 25 sin autenticación.
- Evita funcionar como open relay hacia dominios externos no autorizados.
- Reenvía los correos dirigidos al dominio `empresa.local` hacia el Mail Server interno `192.168.100.40:25`.
- No almacena buzones locales de usuarios.
- No expone IMAP.
- No crea buzones finales.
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
| Autenticación SMTP | SASL |
| Cifrado SMTP Submission | STARTTLS |
| Zona | DMZ Pública |
| Red Docker | `firewall_dmz_pub_net` |
| IP asignada | `172.16.50.30` |
| Red lógica | `172.16.50.0/24` |
| Gateway lógico | `172.16.50.1` |
| Gateway Docker | `172.16.50.254` |
| Dominio de correo | `empresa.local` |
| Puerto SMTP público | `25/TCP` |
| Puerto SMTP Submission | `587/TCP` |
| Servidor destino | `192.168.100.40:25` |

---

## 3. Arquitectura general de correo

La infraestructura de correo se divide en dos componentes:

```text
Mail Relay  -> DMZ pública
Mail Server -> DMZ privada
```

El Mail Relay concentra:

```text
Autenticación SMTP
STARTTLS para envío interno
Control anti-spoofing
Recepción externa controlada
Bloqueo de open relay
Reenvío hacia el servidor interno
```

El Mail Server concentra:

```text
Recepción final de correos
Almacenamiento en Maildir
Lectura por IMAP STARTTLS
Buzones de usuario
```

---

## 4. Flujo esperado de correo interno

El envío de correo desde los PCs de la LAN debe hacerse mediante SMTP Submission en el puerto 587/TCP usando STARTTLS y autenticación.

```text
PC1 / PC2
LAN: 220.200.20.0/24
        |
        | SMTP Submission
        | TCP/587 + STARTTLS + AUTH
        v
Mail Relay
172.16.50.30
DMZ Pública
        |
        | SMTP interno
        | TCP/25
        v
Mail Server
192.168.100.40
DMZ Privada
        |
        v
Buzón del usuario
```

El puerto 25/TCP no debe ser usado por los PCs de la LAN para enviar correo.

El puerto 25/TCP queda reservado para:

```text
WAN -> Mail Relay:25
Mail Relay -> Mail Server:25
```

---

## 5. Flujo esperado de correo externo

El relay también permite recibir correo externo desde la WAN hacia usuarios internos del dominio `empresa.local`.

```text
WAN
10.38.32.0/24
        |
        | SMTP público
        | TCP/25
        v
Mail Relay
172.16.50.30
DMZ Pública
        |
        | SMTP interno
        | TCP/25
        v
Mail Server
192.168.100.40
DMZ Privada
```

Este flujo permite que un remitente externo envíe correo hacia usuarios internos:

```text
alguien@externo.com -> usuario1@empresa.local
alguien@externo.com -> usuario2@empresa.local
```

Sin embargo, el relay bloquea:

```text
MAIL FROM:<usuario1@empresa.local> desde WAN
MAIL FROM:<usuario2@empresa.local> desde WAN
RCPT TO:<victima@gmail.com> desde WAN
```

Esto evita spoofing del dominio interno y evita open relay.

---

## 6. Usuarios SMTP autenticados

Usuarios configurados para autenticación SMTP en el relay:

```text
usuario1@empresa.local / user1mail2026
usuario2@empresa.local / user2mail2026
```

Política anti-spoofing aplicada:

```text
usuario1@empresa.local solo puede enviar como usuario1@empresa.local
usuario2@empresa.local solo puede enviar como usuario2@empresa.local
```

Comportamiento esperado:

```text
usuario1 autenticado + MAIL FROM:<usuario1@empresa.local>  -> permitido
usuario1 autenticado + MAIL FROM:<usuario2@empresa.local>  -> rechazado

usuario2 autenticado + MAIL FROM:<usuario2@empresa.local>  -> permitido
usuario2 autenticado + MAIL FROM:<usuario1@empresa.local>  -> rechazado
```

---

## 7. Cambios de seguridad implementados

En la versión final se fortaleció el relay con las siguientes mejoras:

```text
[OK] Se eliminaron contraseñas débiles tipo 1234.
[OK] Se agregaron contraseñas de mayor longitud.
[OK] SMTP Submission 587 ahora exige STARTTLS.
[OK] SMTP AUTH solo aparece después de activar STARTTLS.
[OK] Se mantiene SASL para autenticación.
[OK] Se mantiene anti-spoofing entre usuarios internos.
[OK] Se redujo mynetworks a localhost.
[OK] La LAN ya no es una red confiable para SMTP 25.
[OK] La WAN no es una red confiable para SMTP 25.
[OK] Se bloquean remitentes internos por SMTP 25 sin autenticación.
[OK] Se bloquea open relay.
[OK] Las pruebas SMTP principales se migraron de Telnet a swaks.
[OK] Thunderbird puede usarse como cliente gráfico.
```

---

## 8. Elementos que se quitaron o reemplazaron

Durante el hardening se eliminaron o reemplazaron prácticas inseguras o menos adecuadas:

| Antes | Ahora |
|---|---|
| Contraseñas `1234` | Contraseñas `user1mail2026` y `user2mail2026` |
| SMTP AUTH por 587 sin cifrado | SMTP AUTH por 587 con STARTTLS obligatorio |
| `submission/inet/smtpd_tls_security_level=none` | `submission/inet/smtpd_tls_security_level=encrypt` |
| Pruebas SMTP manuales principales con Telnet | Pruebas automatizadas con `swaks` |
| `mynetworks` confiando en LAN/WAN | `mynetworks = 127.0.0.0/8` |
| AUTH visible antes de cifrar | AUTH solo disponible después de STARTTLS |
| WAN potencialmente abusando del relay | Bloqueo de spoofing y open relay |
| Documentación con credenciales antiguas | Documentación con credenciales actualizadas |

Telnet ya no se usa como prueba principal de SMTP porque no valida cómodamente STARTTLS y autenticación moderna. Se conserva solo como herramienta auxiliar de diagnóstico si se requiere observar banners o conectividad básica.

---

## 9. Justificación de seguridad

El Mail Relay está ubicado en la DMZ pública porque es el componente encargado de recibir tráfico SMTP controlado antes de que este llegue al servidor interno.

La arquitectura separa funciones:

```text
Mail Relay  -> Autenticación SMTP, STARTTLS, anti-spoofing, recepción externa y reenvío
Mail Server -> Almacenamiento, buzones e IMAP
```

Esto permite:

- Evitar exponer directamente los buzones internos.
- Separar el envío SMTP del almacenamiento de correos.
- Obligar a que los usuarios se autentiquen antes de enviar.
- Cifrar credenciales SMTP mediante STARTTLS.
- Evitar que un usuario autenticado suplante el remitente de otro usuario.
- Evitar que la WAN suplante remitentes del dominio interno.
- Evitar que el relay sea usado como open relay.
- Controlar mediante firewall qué tráfico puede cruzar entre zonas.
- Reducir la superficie de exposición del Mail Server.
- Facilitar diagnóstico por capas.
- Mantener el Mail Server en una zona más protegida.

---

## 10. Política de red esperada

| Flujo | Estado |
|---|---|
| LAN -> Mail Relay TCP/587 | Permitido |
| LAN -> Mail Relay TCP/25 | Bloqueado |
| WAN -> Mail Relay TCP/25 | Permitido |
| WAN -> Mail Relay TCP/587 | Bloqueado |
| Mail Relay -> Mail Server TCP/25 | Permitido |
| LAN -> Mail Server TCP/25 | Bloqueado |
| LAN -> Mail Server TCP/143 | Permitido |
| WAN -> Mail Server TCP/25 | Bloqueado |
| WAN -> Mail Server TCP/143 | Bloqueado |
| Mail Relay -> Mail Server TCP/143 | No necesario |

---

## 11. Reglas de firewall necesarias

Para soportar el flujo seguro de correo, el firewall debe permitir únicamente los flujos necesarios.

En `firewall/nftables.conf.template`, dentro de `chain forward`, se agregan las reglas de correo:

```nft
# --- Correo interno y externo controlado ---

# PCs de la LAN envian correo autenticado al Mail Relay
ip saddr $LAN_NET ip daddr $MAIL_RELAY tcp dport 587 accept

# WAN puede entregar correo entrante al Mail Relay por SMTP publico
ip saddr 10.38.32.0/24 ip daddr $MAIL_RELAY tcp dport 25 accept

# Mail Relay entrega correos al Mail Server interno
ip saddr $MAIL_RELAY ip daddr $MAIL_SRV tcp dport 25 accept

# PCs de la LAN leen correo por IMAP desde el Mail Server
ip saddr $LAN_NET ip daddr $MAIL_SRV tcp dport 143 accept
```

No se abren puertos adicionales para STARTTLS porque STARTTLS opera sobre los mismos puertos:

```text
SMTP Submission STARTTLS -> 587/TCP
IMAP STARTTLS            -> 143/TCP
```

Debe eliminarse o comentarse cualquier regla que permita SMTP 25 directo desde la LAN hacia el relay:

```nft
# ip saddr $LAN_NET ip daddr $MAIL_RELAY tcp dport 25 accept
```

También debe mantenerse bloqueado el flujo directo desde los PCs hacia el Mail Server por SMTP:

```text
PC1 / PC2 -X-> Mail Server:25
```

Con esta política, el envío queda obligado a pasar por:

```text
PCs -> Mail Relay:587 STARTTLS + AUTH
Mail Relay -> Mail Server:25
```

---

## 12. Estructura del componente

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
| `scripts/start.sh` | Configura rutas, SASL, STARTTLS, submission, anti-spoofing y arranca servicios |
| `README.md` | Documentación del componente |

---

## 13. Dockerfile

El contenedor se construye a partir de `debian:12`.

Paquetes instalados:

| Paquete | Uso |
|---|---|
| `postfix` | Servidor SMTP para recibir y reenviar correo |
| `sasl2-bin` | Herramientas SASL para crear usuarios de autenticación SMTP |
| `libsasl2-modules` | Módulos SASL necesarios para AUTH LOGIN/PLAIN |
| `openssl` | Generación de certificados autofirmados para STARTTLS |
| `iputils-ping` | Pruebas ICMP |
| `telnet` | Diagnóstico manual básico |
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
    sasl2-bin \
    libsasl2-modules \
    openssl \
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

EXPOSE 25 587

CMD ["/usr/local/bin/start.sh"]
```

---

## 14. Configuración base de Postfix

Archivo:

```text
postfix/main.cf
```

Configuración base esperada:

```conf
myhostname = relay.empresa.local
mydomain = empresa.local
myorigin = $mydomain

inet_interfaces = all
inet_protocols = ipv4

mydestination = localhost

relay_domains = empresa.local
transport_maps = hash:/etc/postfix/transport

maillog_file = /var/log/mail.log
```

El relay no debe tratar `empresa.local` como destino local, porque no almacena buzones. Solo reenvía hacia el Mail Server.

La configuración de seguridad crítica se aplica en tiempo de arranque desde `scripts/start.sh`, para garantizar que las tablas, certificados y usuarios SASL existan dentro del contenedor.

---

## 15. Parámetros principales de Postfix

### 15.1 `myhostname`

```conf
myhostname = relay.empresa.local
```

Define el nombre completo del relay.

### 15.2 `mydomain`

```conf
mydomain = empresa.local
```

Define el dominio usado en el laboratorio.

### 15.3 `mydestination`

```conf
mydestination = localhost
```

Indica que el relay no debe tratar `empresa.local` como dominio local.

Esto es importante porque el relay no almacena buzones. Solo reenvía correos hacia el servidor interno.

### 15.4 `relay_domains`

```conf
relay_domains = empresa.local
```

Indica que el relay está autorizado para reenviar correos destinados al dominio `empresa.local`.

### 15.5 `transport_maps`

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

### 15.6 `mynetworks`

Configuración final:

```conf
mynetworks = 127.0.0.0/8
```

El relay no debe confiar automáticamente en LAN ni WAN.

Esto obliga a que los usuarios internos usen SMTP Submission 587 con autenticación, y evita que hosts no autenticados puedan abusar del puerto 25.

### 15.7 `smtpd_relay_restrictions`

Configuración final:

```conf
smtpd_relay_restrictions = permit_sasl_authenticated, reject_unauth_destination
```

Permite relay únicamente a usuarios autenticados o hacia destinos autorizados.

### 15.8 `smtpd_sender_login_maps`

```conf
smtpd_sender_login_maps = hash:/etc/postfix/sender_login_maps
```

Asocia cada dirección de remitente con el usuario autenticado que tiene permiso de usarla.

Contenido esperado:

```text
usuario1@empresa.local usuario1@empresa.local
usuario2@empresa.local usuario2@empresa.local
```

### 15.9 `reject_sender_login_mismatch`

```conf
submission/inet/smtpd_sender_restrictions=reject_sender_login_mismatch
```

Evita que un usuario autenticado use una dirección de remitente que no le pertenece.

Ejemplo:

```text
AUTH usuario1@empresa.local
MAIL FROM:<usuario2@empresa.local>
```

Resultado esperado:

```text
553 5.7.1 Sender address rejected: not owned by user usuario1@empresa.local
```

### 15.10 `smtpd_delay_reject`

```conf
smtpd_delay_reject = no
submission/inet/smtpd_delay_reject=no
```

Hace que el rechazo por remitente incorrecto ocurra inmediatamente en el comando `MAIL FROM`, en lugar de esperar hasta `RCPT TO`.

---

## 16. STARTTLS en SMTP Submission 587

El puerto 587/TCP se usa para envío autenticado desde la LAN.

En la versión final, este puerto exige STARTTLS antes de permitir autenticación.

Configuración relevante:

```conf
smtpd_tls_cert_file = /etc/postfix/certs/relay.crt
smtpd_tls_key_file = /etc/postfix/certs/relay.key
smtpd_tls_security_level = may
smtpd_tls_auth_only = yes
smtpd_tls_loglevel = 1

submission/inet/smtpd_tls_security_level=encrypt
submission/inet/smtpd_tls_auth_only=yes
```

Esto significa:

```text
STARTTLS es obligatorio en el puerto 587.
AUTH no se anuncia antes de activar STARTTLS.
Las credenciales SMTP no viajan en texto claro.
```

El certificado usado es autofirmado porque se trata de un laboratorio:

```text
/etc/postfix/certs/relay.crt
/etc/postfix/certs/relay.key
```

En producción se recomienda usar certificados emitidos por una autoridad certificadora confiable.

---

## 17. Tabla de transporte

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

## 18. Mapa anti-spoofing de remitentes

Archivo esperado:

```text
/etc/postfix/sender_login_maps
```

Contenido esperado:

```text
usuario1@empresa.local usuario1@empresa.local
usuario2@empresa.local usuario2@empresa.local
```

Después de crear el archivo, se debe generar la base de datos correspondiente:

```bash
postmap /etc/postfix/sender_login_maps
```

Esto crea:

```text
/etc/postfix/sender_login_maps.db
```

Este mapa es usado por Postfix para validar que el usuario autenticado coincida con el remitente declarado en `MAIL FROM`.

---

## 19. Bloqueo de spoofing desde WAN

El puerto 25/TCP permite recibir correo externo hacia usuarios internos, pero no debe permitir que un host externo finja ser del dominio interno.

Para esto se usa:

```text
/etc/postfix/reject_internal_senders.regexp
```

Contenido:

```text
/^.*@empresa\.local$/ REJECT No se aceptan remitentes internos por SMTP 25 sin autenticacion
```

Configuración relevante:

```conf
smtpd_sender_restrictions = check_sender_access regexp:/etc/postfix/reject_internal_senders.regexp,reject_non_fqdn_sender,reject_unknown_sender_domain
```

Ejemplo rechazado:

```text
MAIL FROM:<usuario1@empresa.local>
```

Resultado esperado:

```text
No se aceptan remitentes internos por SMTP 25 sin autenticacion
```

---

## 20. Script de arranque

Archivo:

```text
scripts/start.sh
```

El script de arranque cumple las siguientes funciones:

1. Agrega rutas hacia las demás redes mediante el firewall.
2. Prepara `/var/log/mail.log`.
3. Crea la tabla de transporte hacia el Mail Server.
4. Configura SASL para autenticación SMTP.
5. Crea los usuarios SASL con contraseñas actualizadas.
6. Configura `sender_login_maps`.
7. Genera certificado autofirmado para STARTTLS.
8. Configura TLS global en Postfix.
9. Habilita el servicio `submission` en el puerto 587.
10. Exige STARTTLS en SMTP Submission.
11. Activa restricciones anti-spoofing.
12. Bloquea spoofing del dominio interno desde SMTP 25.
13. Evita open relay.
14. Inicia `rsyslog` y `postfix`.

Contenido esperado:

```bash
#!/bin/bash

ip route add 192.168.100.0/24 via 172.16.50.1 || true
ip route add 220.200.20.0/24 via 172.16.50.1 || true
ip route add 10.38.32.0/24 via 172.16.50.1 || true

touch /var/log/mail.log
chmod 666 /var/log/mail.log

# Transporte hacia el Mail Server interno
echo "empresa.local smtp:[192.168.100.40]:25" > /etc/postfix/transport
postmap /etc/postfix/transport

# Configuracion SASL para SMTP autenticado
mkdir -p /etc/sasl2

cat > /etc/sasl2/smtpd.conf <<EOF
pwcheck_method: auxprop
auxprop_plugin: sasldb
mech_list: PLAIN LOGIN
sasldb_path: /etc/sasldb2
EOF

rm -f /etc/sasldb2

echo "user1mail2026" | saslpasswd2 -p -c -u empresa.local usuario1
echo "user2mail2026" | saslpasswd2 -p -c -u empresa.local usuario2

chown root:postfix /etc/sasldb2
chmod 640 /etc/sasldb2

# Mapa usuario autenticado -> remitente permitido
cat > /etc/postfix/sender_login_maps <<EOF
usuario1@empresa.local usuario1@empresa.local
usuario2@empresa.local usuario2@empresa.local
EOF

postmap /etc/postfix/sender_login_maps

# Certificado autofirmado para STARTTLS SMTP
mkdir -p /etc/postfix/certs

if [ ! -f /etc/postfix/certs/relay.crt ] || [ ! -f /etc/postfix/certs/relay.key ]; then
    openssl req -x509 -nodes -newkey rsa:2048 \
      -keyout /etc/postfix/certs/relay.key \
      -out /etc/postfix/certs/relay.crt \
      -days 365 \
      -subj "/C=CO/ST=Bogota/L=Bogota/O=Empresa/OU=Redes/CN=relay.empresa.local"
fi

chmod 600 /etc/postfix/certs/relay.key
chmod 644 /etc/postfix/certs/relay.crt

# Configuracion TLS global de Postfix
postconf -e "smtpd_tls_cert_file = /etc/postfix/certs/relay.crt"
postconf -e "smtpd_tls_key_file = /etc/postfix/certs/relay.key"
postconf -e "smtpd_tls_security_level = may"
postconf -e "smtpd_tls_auth_only = yes"
postconf -e "smtpd_tls_loglevel = 1"

# Dominio SASL y control de remitentes
postconf -e "smtpd_sasl_local_domain = empresa.local"
postconf -e "smtpd_sender_login_maps = hash:/etc/postfix/sender_login_maps"
postconf -e "smtpd_delay_reject = no"

# Bloqueo de spoofing del dominio interno desde SMTP 25 sin autenticacion
cat > /etc/postfix/reject_internal_senders.regexp <<'EOF'
/^.*@empresa\.local$/ REJECT No se aceptan remitentes internos por SMTP 25 sin autenticacion
EOF

# El relay no debe confiar en LAN ni WAN para SMTP 25
postconf -e 'mynetworks = 127.0.0.0/8'

# Evita open relay: solo permite destinos autorizados o usuarios autenticados
postconf -e 'smtpd_relay_restrictions = permit_sasl_authenticated, reject_unauth_destination'

# Reglas globales para SMTP 25:
# - bloquea remitentes @empresa.local sin autenticacion
# - rechaza remitentes mal formados
# - rechaza dominios de remitente desconocidos
postconf -e 'smtpd_sender_restrictions = check_sender_access regexp:/etc/postfix/reject_internal_senders.regexp,reject_non_fqdn_sender,reject_unknown_sender_domain'
postconf -e 'smtpd_recipient_restrictions = reject_unauth_destination'
postconf -e 'smtpd_delay_reject = no'

# Habilitar SMTP Submission 587
postconf -M submission/inet="submission inet n - n - - smtpd"

# Reglas especificas para SMTP Submission 587:
# - exige STARTTLS
# - exige autenticacion
# - valida que el usuario autenticado coincida con el MAIL FROM
# - permite enviar solo si esta autenticado
postconf -P "submission/inet/syslog_name=postfix/submission"
postconf -P "submission/inet/smtpd_tls_security_level=encrypt"
postconf -P "submission/inet/smtpd_tls_auth_only=yes"
postconf -P "submission/inet/smtpd_sasl_auth_enable=yes"
postconf -P "submission/inet/smtpd_sasl_type=cyrus"
postconf -P "submission/inet/smtpd_sasl_path=smtpd"
postconf -P "submission/inet/smtpd_sasl_security_options=noanonymous"
postconf -P "submission/inet/broken_sasl_auth_clients=yes"
postconf -P "submission/inet/smtpd_sender_login_maps=hash:/etc/postfix/sender_login_maps"
postconf -P "submission/inet/smtpd_sender_restrictions=reject_sender_login_mismatch"
postconf -P "submission/inet/smtpd_recipient_restrictions=permit_sasl_authenticated,reject"
postconf -P "submission/inet/smtpd_delay_reject=no"

service rsyslog start
service postfix start

tail -f /var/log/mail.log
```

---

## 21. ¿Por qué se agregan rutas manualmente?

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

## 22. Docker Compose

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
    name: firewall_dmz_pub_net
```

---

## 23. Explicación del Docker Compose

### `build: .`

Construye la imagen usando el Dockerfile de esta carpeta.

### `container_name: mail-relay`

Asigna un nombre fijo al contenedor.

### `hostname` y `domainname`

Permiten que el contenedor se identifique como:

```text
relay.empresa.local
```

### `cap_add: NET_ADMIN`

Es necesario para poder ejecutar:

```bash
ip route add ...
```

dentro del contenedor.

### `DMZ_Pub`

El contenedor se conecta a la red pública del firewall.

### `ipv4_address`

Asigna la IP oficial:

```text
172.16.50.30
```

### `external: true`

Indica que la red no la crea este `docker-compose.yml`.

Debe existir previamente en el stack principal del proyecto.

### `name: firewall_dmz_pub_net`

Indica el nombre real de la red Docker creada por el stack del firewall.

---

## 24. Dependencias externas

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
| LAN -> Mail Relay | TCP/587 |
| WAN -> Mail Relay | TCP/25 |
| Mail Relay -> Mail Server | TCP/25 |
| LAN -> Mail Server | TCP/143 |

Y que el firewall bloquee:

| Flujo | Estado esperado |
|---|---|
| LAN -> Mail Relay TCP/25 | Bloqueado |
| WAN -> Mail Relay TCP/587 | Bloqueado |
| LAN -> Mail Server TCP/25 | Bloqueado |
| WAN -> Mail Server TCP/25 | Bloqueado |
| WAN -> Mail Server TCP/143 | Bloqueado |

El Mail Server interno esperado es:

| Elemento | Valor |
|---|---|
| Contenedor | `mail-server` |
| IP | `192.168.100.40` |
| Puerto SMTP | `25/TCP` |
| Puerto IMAP | `143/TCP` |
| Dominio | `empresa.local` |

---

## 25. Construcción y ejecución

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

También puede levantarse junto con toda la infraestructura desde la raíz del proyecto:

```bash
./desplegartodo.sh
```

Para detener la infraestructura:

```bash
./detener-lab.sh
```

---

## 26. Orden correcto de arranque

El orden recomendado es:

```text
1. Firewall
2. Mail Server
3. Mail Relay
4. PCs
```

El firewall debe levantarse primero porque crea las redes Docker externas:

```text
firewall_dmz_pub_net
firewall_dmz_priv_net
```

Si estas redes no existen, el relay no puede iniciar.

---

## 27. Pruebas de conectividad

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

### Probar puerto SMTP del Mail Server desde el relay

Desde el relay:

```bash
docker exec -it mail-relay bash -c "timeout 5 bash -c '</dev/tcp/192.168.100.40/25' && echo OK || echo FAIL"
```

Respuesta esperada:

```text
OK
```

---

## 28. Pruebas automatizadas

Las pruebas principales ya no se hacen con Telnet, sino con scripts automatizados.

Desde la raíz del proyecto:

```bash
./tests/test-smtp-starttls.sh
./tests/test-imap-starttls.sh
./tests/test-wan-mail.sh
```

### `test-smtp-starttls.sh`

Valida:

```text
PC1 -> Relay:587 STARTTLS + AUTH
PC2 -> Relay:587 STARTTLS + AUTH
Bloqueo de autenticación sin STARTTLS
Bloqueo de spoofing entre usuarios internos
```

### `test-imap-starttls.sh`

Valida:

```text
PC1 lee usuario1 por IMAP STARTTLS
PC2 lee usuario2 por IMAP STARTTLS
Los correos enviados llegan al Mail Server
```

### `test-wan-mail.sh`

Valida:

```text
WAN -> Relay:25 permitido
WAN -> Relay:587 bloqueado
WAN -> Mail Server:25 bloqueado
WAN -> Mail Server:143 bloqueado
WAN puede entregar correo externo válido
WAN no puede hacer spoofing @empresa.local
WAN no puede usar el relay como open relay
```

---

## 29. Pruebas SMTP con swaks

`swaks` permite probar SMTP sin usar Telnet manualmente.

### Envío válido desde PC1

```bash
docker exec -it PC1 bash -c "swaks --server 172.16.50.30 --port 587 --tls --auth LOGIN --auth-user usuario1@empresa.local --auth-password user1mail2026 --from usuario1@empresa.local --to usuario2@empresa.local --header 'Subject: Prueba SMTP STARTTLS usuario1' --body 'Correo enviado desde PC1 usando swaks, SMTP AUTH y STARTTLS.'"
```

Resultado esperado:

```text
250 2.0.0 Ok: queued as ...
```

### Envío válido desde PC2

```bash
docker exec -it PC2 bash -c "swaks --server 172.16.50.30 --port 587 --tls --auth LOGIN --auth-user usuario2@empresa.local --auth-password user2mail2026 --from usuario2@empresa.local --to usuario1@empresa.local --header 'Subject: Prueba SMTP STARTTLS usuario2' --body 'Correo enviado desde PC2 usando swaks, SMTP AUTH y STARTTLS.'"
```

Resultado esperado:

```text
250 2.0.0 Ok: queued as ...
```

### Prueba sin STARTTLS

```bash
docker exec -it PC1 bash -c "swaks --server 172.16.50.30 --port 587 --auth LOGIN --auth-user usuario1@empresa.local --auth-password user1mail2026 --from usuario1@empresa.local --to usuario2@empresa.local --header 'Subject: Sin TLS' --body 'Este correo debe fallar porque no usa STARTTLS.'"
```

Resultado esperado:

```text
Host did not advertise authentication
```

Esto prueba que el relay no permite autenticación sin cifrado.

### Prueba anti-spoofing

```bash
docker exec -it PC1 bash -c "swaks --server 172.16.50.30 --port 587 --tls --auth LOGIN --auth-user usuario1@empresa.local --auth-password user1mail2026 --from usuario2@empresa.local --to usuario1@empresa.local --header 'Subject: Spoofing bloqueado' --body 'Este correo debe ser rechazado.'"
```

Resultado esperado:

```text
553 5.7.1 Sender address rejected
```

---

## 30. Verificación de entrega en el relay

Después de enviar correos válidos, revisar la cola del relay:

```bash
docker exec -it mail-relay postqueue -p
```

Resultado ideal:

```text
Mail queue is empty
```

Si hay mensajes en cola, forzar reintento:

```bash
docker exec -it mail-relay postqueue -f
docker exec -it mail-relay postqueue -p
```

Revisar logs del relay:

```bash
docker exec -it mail-relay bash -c "tail -n 100 /var/log/mail.log"
```

Para envíos correctos se espera ver:

```text
status=sent
```

Para intentos de spoofing se espera ver:

```text
Sender address rejected
```

Para conexiones TLS se espera ver referencias a:

```text
TLS connection established
```

---

## 31. Verificación en el Mail Server

Después de enviar correos válidos desde el relay, verificar en el Mail Server:

```bash
docker exec -it mail-server bash
find /home/usuario1/Maildir -type f
find /home/usuario2/Maildir -type f
```

Ver asuntos:

```bash
docker exec -it mail-server bash
grep -R "^Subject:" /home/usuario1/Maildir /home/usuario2/Maildir
```

---

## 32. Lectura por IMAP

El relay no expone IMAP. La lectura de correos se realiza directamente desde los PCs hacia el Mail Server interno usando IMAP en el puerto 143/TCP con STARTTLS.

Para validar desde consola:

```bash
docker exec -it PC1 bash -c "openssl s_client -starttls imap -connect 192.168.100.40:143"
```

Comandos IMAP:

```text
a login usuario1 user1mail2026
b select INBOX
c fetch 1:* envelope
d logout
```

Para `usuario2`:

```bash
docker exec -it PC2 bash -c "openssl s_client -starttls imap -connect 192.168.100.40:143"
```

Comandos IMAP:

```text
a login usuario2 user2mail2026
b select INBOX
c fetch 1:* envelope
d logout
```

---

## 33. Configuración de Thunderbird

Además de las pruebas por consola, la infraestructura permite usar Thunderbird como cliente gráfico desde PC1 y PC2.

### PC1 - usuario1

Datos de cuenta:

```text
Nombre: usuario1
Correo: usuario1@empresa.local
Contraseña: user1mail2026
```

Servidor entrante:

```text
Protocolo: IMAP
Servidor: 192.168.100.40
Puerto: 143
Seguridad: STARTTLS
Autenticación: Contraseña normal
Usuario: usuario1
```

Servidor saliente:

```text
Servidor SMTP: 172.16.50.30
Puerto: 587
Seguridad: STARTTLS
Autenticación: Contraseña normal
Usuario: usuario1@empresa.local
```

### PC2 - usuario2

Datos de cuenta:

```text
Nombre: usuario2
Correo: usuario2@empresa.local
Contraseña: user2mail2026
```

Servidor entrante:

```text
Protocolo: IMAP
Servidor: 192.168.100.40
Puerto: 143
Seguridad: STARTTLS
Autenticación: Contraseña normal
Usuario: usuario2
```

Servidor saliente:

```text
Servidor SMTP: 172.16.50.30
Puerto: 587
Seguridad: STARTTLS
Autenticación: Contraseña normal
Usuario: usuario2@empresa.local
```

Diferencia importante:

```text
IMAP user  = usuario1 / usuario2
SMTP user  = usuario1@empresa.local / usuario2@empresa.local
From email = usuario1@empresa.local / usuario2@empresa.local
```

Si Thunderbird muestra advertencia de certificado, se acepta la excepción porque se usan certificados autofirmados de laboratorio.

En producción se recomienda usar certificados emitidos por una autoridad certificadora confiable.

---

## 34. Sobre certificados autofirmados

El relay genera un certificado autofirmado para STARTTLS:

```text
/etc/postfix/certs/relay.crt
/etc/postfix/certs/relay.key
```

Esto permite cifrar la conexión SMTP Submission 587.

Durante las pruebas puede aparecer una advertencia como:

```text
self-signed certificate
certificate failed CA verification
```

Esto es esperado en un laboratorio. La conexión se cifra correctamente, pero el cliente no puede verificar el certificado contra una autoridad certificadora pública.

En producción se usarían certificados válidos emitidos por una CA confiable.

---

## 35. Sobre ping, telnet, nc y swaks

En esta infraestructura puede ocurrir que `ping` falle aunque SMTP funcione.

Esto puede pasar porque `ping` usa ICMP, y el firewall puede bloquear ICMP mientras permite los puertos TCP necesarios.

Por eso las pruebas relevantes para correo son:

```bash
nc -vz 172.16.50.30 587
nc -vz 192.168.100.40 25
swaks --server 172.16.50.30 --port 587 --tls ...
openssl s_client -starttls imap -connect 192.168.100.40:143
```

Telnet ya no es la herramienta principal para probar SMTP autenticado porque no valida cómodamente STARTTLS y autenticación segura.

`swaks` es la herramienta principal para pruebas SMTP.

---

## 36. Troubleshooting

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
docker exec -it mail-relay bash -c "timeout 5 bash -c '</dev/tcp/192.168.100.40/25' && echo OK || echo FAIL"
```

Si falla, revisar:

- Que el Mail Server esté corriendo.
- Que Postfix esté escuchando en el puerto 25.
- Que el firewall permita `172.16.50.30 -> 192.168.100.40 TCP/25`.
- Que la ruta de retorno del Mail Server apunte hacia `192.168.100.1`.

---

### SMTP AUTH no aparece en EHLO

En la configuración final, AUTH no debe aparecer antes de STARTTLS.

Esto es correcto por seguridad.

Con `swaks --tls`, después de STARTTLS sí debe aparecer AUTH.

Verificar:

```bash
docker exec -it PC1 bash -c "swaks --server 172.16.50.30 --port 587 --tls --auth LOGIN --auth-user usuario1@empresa.local --auth-password user1mail2026 --from usuario1@empresa.local --to usuario2@empresa.local"
```

---

### Falla la autenticación

Revisar usuarios SASL:

```bash
docker exec -it mail-relay bash
sasldblistusers2
```

Resultado esperado:

```text
usuario1@empresa.local: userPassword
usuario2@empresa.local: userPassword
```

Revisar permisos:

```bash
ls -l /etc/sasldb2
```

Permisos esperados:

```text
-rw-r----- root postfix /etc/sasldb2
```

Revisar configuración SASL:

```bash
cat /etc/sasl2/smtpd.conf
```

Contenido esperado:

```text
pwcheck_method: auxprop
auxprop_plugin: sasldb
mech_list: PLAIN LOGIN
sasldb_path: /etc/sasldb2
```

---

### El anti-spoofing no rechaza en MAIL FROM

Revisar configuración:

```bash
docker exec -it mail-relay bash -c "postconf -n | grep -E 'sender_login|sender_restrictions|delay_reject'"
docker exec -it mail-relay bash -c "postconf -P | grep -E 'submission.*sender|submission.*recipient|submission.*delay'"
```

Debe aparecer:

```text
smtpd_sender_login_maps = hash:/etc/postfix/sender_login_maps
submission/inet/smtpd_sender_login_maps=hash:/etc/postfix/sender_login_maps
submission/inet/smtpd_sender_restrictions=reject_sender_login_mismatch
submission/inet/smtpd_delay_reject=no
```

Revisar mapa:

```bash
docker exec -it mail-relay bash
cat /etc/postfix/sender_login_maps
```

Debe contener:

```text
usuario1@empresa.local usuario1@empresa.local
usuario2@empresa.local usuario2@empresa.local
```

---

### Thunderbird no envía correo

Revisar que la cuenta tenga:

```text
From: usuario1@empresa.local o usuario2@empresa.local
```

No debe quedar como:

```text
usuario@empresa.local
```

Revisar SMTP saliente:

```text
Servidor: 172.16.50.30
Puerto: 587
Seguridad: STARTTLS
Autenticación: contraseña normal
Usuario: usuario1@empresa.local o usuario2@empresa.local
```

Si `swaks` funciona pero Thunderbird no, el problema está en la configuración de Thunderbird, no en el relay.

---

## 37. Comandos útiles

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

Ver configuración específica del servicio submission:

```bash
docker exec -it mail-relay bash
postconf -P | grep submission
```

Ver cola de correo:

```bash
docker exec -it mail-relay bash
mailq
```

Ver usuarios SASL:

```bash
docker exec -it mail-relay bash
sasldblistusers2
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

Ver rutas:

```bash
docker exec -it mail-relay bash
ip route
```

Ver logs:

```bash
docker exec -it mail-relay bash
tail -n 100 /var/log/mail.log
```

---

## 38. Integración con el proyecto general

Este contenedor está diseñado para integrarse con el stack principal del proyecto de redes.

Requiere:

- Red Docker `firewall_dmz_pub_net`.
- Firewall en `172.16.50.1`.
- Mail Server en `192.168.100.40`.
- Reglas de firewall para SMTP Submission 587.
- Reglas de firewall para SMTP público 25 desde WAN.
- Reglas de firewall para SMTP interno 25 entre relay y Mail Server.
- Política restrictiva con permisos explícitos.

El relay debe estar en la DMZ pública y el Mail Server debe permanecer en la DMZ privada.

---

## 39. Estado final validado

Durante las pruebas se confirmó:

```text
[OK] El contenedor mail-relay levanta correctamente.
[OK] El relay tiene IP 172.16.50.30.
[OK] El relay tiene ruta hacia 192.168.100.0/24 vía 172.16.50.1.
[OK] El relay alcanza al Mail Server en 192.168.100.40:25.
[OK] El Mail Server responde con banner SMTP de Postfix.
[OK] El relay escucha en el puerto 25/TCP.
[OK] El relay escucha en el puerto 587/TCP.
[OK] SMTP Submission 587 exige STARTTLS.
[OK] SMTP AUTH solo aparece después de STARTTLS.
[OK] Los PCs alcanzan al relay por el puerto 587/TCP.
[OK] Los PCs no pueden usar el puerto 25/TCP del relay.
[OK] usuario1@empresa.local puede autenticarse con contraseña.
[OK] usuario2@empresa.local puede autenticarse con contraseña.
[OK] usuario1@empresa.local puede enviar correos como usuario1@empresa.local.
[OK] usuario2@empresa.local puede enviar correos como usuario2@empresa.local.
[OK] usuario1@empresa.local no puede suplantar a usuario2@empresa.local.
[OK] usuario2@empresa.local no puede suplantar a usuario1@empresa.local.
[OK] La WAN puede entregar correo externo hacia usuarios internos por SMTP 25.
[OK] La WAN no puede usar remitentes del dominio empresa.local por SMTP 25 sin autenticación.
[OK] La WAN no puede usar el relay como open relay hacia dominios externos.
[OK] La WAN no puede acceder al Mail Server por SMTP 25.
[OK] La WAN no puede acceder al Mail Server por IMAP 143.
[OK] Los correos válidos son reenviados desde el relay hacia el Mail Server.
[OK] Los correos llegan y se almacenan en los buzones Maildir del Mail Server.
[OK] La cola del relay queda vacía después de la entrega.
[OK] Thunderbird puede enviar correo usando SMTP 587 STARTTLS.
```

Con esto, el Mail Server permanece protegido en la DMZ privada y el Mail Relay concentra la autenticación, cifrado, validación y reenvío de correo.
