# Mail Relay - Proyecto de Redes de Computadores

Este componente implementa un relay de correo SMTP usando Postfix dentro de un contenedor Docker.

Su función principal es recibir correos enviados desde los equipos de la LAN mediante SMTP autenticado en el puerto 587/TCP y reenviarlos hacia el servidor de correo interno ubicado en la DMZ privada.

El relay no almacena buzones de usuarios. Su objetivo es actuar como intermediario entre los clientes internos y el Mail Server, evitando que el servidor interno quede expuesto directamente para envío SMTP desde la LAN.

Este componente forma parte de una infraestructura segmentada con firewall central, donde el tráfico entre zonas está controlado bajo una política restrictiva.

---

## 1. Rol del componente

El `mail-relay` representa el punto intermedio para el envío y reenvío de correo.

Este servidor:

- Recibe conexiones SMTP autenticadas en el puerto 587/TCP desde los PCs de la LAN.
- Exige autenticación SMTP antes de aceptar correos de usuarios.
- Valida que cada usuario autenticado solo pueda enviar con su propio remitente.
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
| Zona | DMZ Pública |
| Red Docker | `firewall_dmz_pub_net` |
| IP asignada | `172.16.50.30` |
| Red lógica | `172.16.50.0/24` |
| Gateway lógico | `172.16.50.1` |
| Gateway Docker | `172.16.50.254` |
| Dominio de correo | `empresa.local` |
| Puerto SMTP Submission | `587/TCP` |
| Puerto SMTP interno | `25/TCP` |
| Servidor destino | `192.168.100.40:25` |

---

## 3. Flujo esperado de correo

El relay participa en el flujo seguro de envío de correo desde la LAN hacia el servidor interno.

```text
PC1 / PC2
LAN: 220.200.20.0/24
        |
        | SMTP autenticado
        | TCP/587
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

El envío de correo desde los PCs debe hacerse por el puerto 587/TCP usando autenticación SMTP.

El puerto 25/TCP queda reservado para la comunicación interna entre servidores:

```text
Mail Relay ---> Mail Server:25
```

Los PCs no deben enviar directamente al puerto 25 del relay ni al puerto 25 del Mail Server.

---

## 4. Usuarios SMTP autenticados

Usuarios configurados para autenticación SMTP en el relay:

```text
usuario1@empresa.local / 1234
usuario2@empresa.local / 1234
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

## 5. Justificación de seguridad

El Mail Relay está ubicado en la DMZ pública porque es el componente encargado de recibir tráfico SMTP controlado antes de que este llegue al servidor interno.

La arquitectura separa funciones:

```text
Mail Relay  -> Autenticación SMTP, control anti-spoofing y reenvío
Mail Server -> Almacenamiento y lectura de buzones
```

Esto permite:

- Evitar exponer directamente los buzones internos.
- Separar el envío SMTP del almacenamiento de correos.
- Obligar a que los usuarios se autentiquen antes de enviar.
- Evitar que un usuario autenticado suplante el remitente de otro usuario.
- Controlar mediante firewall qué tráfico puede cruzar entre zonas.
- Reducir la superficie de exposición del Mail Server.
- Facilitar diagnóstico por capas.
- Mantener el Mail Server en una zona más protegida.

Política esperada:

| Flujo | Estado |
|---|---|
| LAN -> Mail Relay TCP/587 | Permitido |
| LAN -> Mail Relay TCP/25 | Bloqueado |
| Mail Relay -> Mail Server TCP/25 | Permitido |
| LAN -> Mail Server TCP/25 | Bloqueado |
| LAN -> Mail Server TCP/143 | Permitido |
| Mail Relay -> Mail Server TCP/143 | No necesario |
| WAN -> Mail Server directo | Bloqueado |

---

## 6. Reglas de firewall agregadas

Para soportar el flujo seguro de correo, el firewall debe permitir únicamente los flujos necesarios.

En `firewall/nftables.conf.template`, dentro de `chain forward`, se agregan las reglas de correo:

```nft
# --- Correo interno controlado ---

# PCs de la LAN envian correo autenticado al Mail Relay
ip saddr $LAN_NET ip daddr $MAIL_RELAY tcp dport 587 accept

# Mail Relay entrega correos al Mail Server interno
ip saddr $MAIL_RELAY ip daddr $MAIL_SRV tcp dport 25 accept

# PCs de la LAN leen correo por IMAP desde el Mail Server
ip saddr $LAN_NET ip daddr $MAIL_SRV tcp dport 143 accept
```

Además, debe eliminarse o comentarse cualquier regla que permita SMTP 25 directo desde la LAN hacia el relay:

```nft
# ip saddr $LAN_NET ip daddr $MAIL_RELAY tcp dport 25 accept
```

También debe mantenerse bloqueado el flujo directo desde los PCs hacia el Mail Server por SMTP:

```text
PC1 / PC2 -X-> Mail Server:25
```

Con esta política, el envío queda obligado a pasar por:

```text
PCs -> Mail Relay:587 autenticado
Mail Relay -> Mail Server:25
```

---

## 7. Estructura del componente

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
| `scripts/start.sh` | Configura rutas, SASL, submission y arranca servicios |
| `README.md` | Documentación del componente |

---

## 8. Dockerfile

El contenedor se construye a partir de `debian:12`.

Paquetes instalados:

| Paquete | Uso |
|---|---|
| `postfix` | Servidor SMTP para recibir y reenviar correo |
| `sasl2-bin` | Herramientas SASL para crear usuarios de autenticación SMTP |
| `libsasl2-modules` | Módulos SASL necesarios para AUTH LOGIN/PLAIN |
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
    sasl2-bin \
    libsasl2-modules \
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

## 9. Configuración de Postfix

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

mynetworks = 127.0.0.0/8 10.38.32.0/24 172.16.50.0/24 192.168.100.0/24 220.200.20.0/24

smtpd_relay_restrictions = permit_mynetworks, reject_unauth_destination

maillog_file = /var/log/mail.log
```

Configuración relevante para SMTP autenticado:

```conf
smtpd_sasl_type = cyrus
smtpd_sasl_path = smtpd
smtpd_sasl_security_options = noanonymous
broken_sasl_auth_clients = yes

smtpd_sender_login_maps = hash:/etc/postfix/sender_login_maps
smtpd_sender_restrictions = reject_sender_login_mismatch
smtpd_delay_reject = no
```

---

## 10. Parámetros relevantes de Postfix

### 10.1 `myhostname`

```conf
myhostname = relay.empresa.local
```

Define el nombre completo del relay.

### 10.2 `mydomain`

```conf
mydomain = empresa.local
```

Define el dominio usado en el laboratorio.

### 10.3 `mydestination`

```conf
mydestination = localhost
```

Indica que el relay no debe tratar `empresa.local` como dominio local.

Esto es importante porque el relay no almacena buzones. Solo reenvía correos hacia el servidor interno.

### 10.4 `relay_domains`

```conf
relay_domains = empresa.local
```

Indica que el relay está autorizado para reenviar correos destinados al dominio `empresa.local`.

### 10.5 `transport_maps`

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

### 10.6 `smtpd_sender_login_maps`

```conf
smtpd_sender_login_maps = hash:/etc/postfix/sender_login_maps
```

Asocia cada dirección de remitente con el usuario autenticado que tiene permiso de usarla.

Contenido esperado:

```text
usuario1@empresa.local usuario1@empresa.local
usuario2@empresa.local usuario2@empresa.local
```

### 10.7 `reject_sender_login_mismatch`

```conf
smtpd_sender_restrictions = reject_sender_login_mismatch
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

### 10.8 `smtpd_delay_reject`

```conf
smtpd_delay_reject = no
```

Hace que el rechazo por remitente incorrecto ocurra inmediatamente en el comando `MAIL FROM`, en lugar de esperar hasta `RCPT TO`.

---

## 11. Tabla de transporte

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

## 12. Mapa anti-spoofing de remitentes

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

## 13. Script de arranque

Archivo:

```text
scripts/start.sh
```

El script de arranque cumple las siguientes funciones:

1. Agrega rutas hacia las demás redes mediante el firewall.
2. Prepara `/var/log/mail.log`.
3. Crea la tabla de transporte hacia el Mail Server.
4. Configura SASL para autenticación SMTP.
5. Crea los usuarios SASL.
6. Configura `sender_login_maps`.
7. Habilita el servicio `submission` en el puerto 587.
8. Activa restricciones anti-spoofing.
9. Inicia `rsyslog` y `postfix`.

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

mkdir -p /etc/sasl2

cat > /etc/sasl2/smtpd.conf <<EOF
pwcheck_method: auxprop
auxprop_plugin: sasldb
mech_list: PLAIN LOGIN
sasldb_path: /etc/sasldb2
EOF

rm -f /etc/sasldb2

echo "1234" | saslpasswd2 -p -c -u empresa.local usuario1
echo "1234" | saslpasswd2 -p -c -u empresa.local usuario2

chown root:postfix /etc/sasldb2
chmod 640 /etc/sasldb2

cat > /etc/postfix/sender_login_maps <<EOF
usuario1@empresa.local usuario1@empresa.local
usuario2@empresa.local usuario2@empresa.local
EOF

postmap /etc/postfix/sender_login_maps

postconf -e "smtpd_sasl_local_domain = empresa.local"
postconf -e "smtpd_sender_login_maps = hash:/etc/postfix/sender_login_maps"
postconf -e "smtpd_sender_restrictions = reject_sender_login_mismatch"
postconf -e "smtpd_delay_reject = no"

postconf -M submission/inet="submission inet n - n - - smtpd"
postconf -P "submission/inet/syslog_name=postfix/submission"
postconf -P "submission/inet/smtpd_sasl_auth_enable=yes"
postconf -P "submission/inet/smtpd_sasl_type=cyrus"
postconf -P "submission/inet/smtpd_sasl_path=smtpd"
postconf -P "submission/inet/smtpd_sasl_security_options=noanonymous"
postconf -P "submission/inet/broken_sasl_auth_clients=yes"
postconf -P "submission/inet/smtpd_sender_login_maps=hash:/etc/postfix/sender_login_maps"
postconf -P "submission/inet/smtpd_sender_restrictions=reject_sender_login_mismatch"
postconf -P "submission/inet/smtpd_recipient_restrictions=permit_sasl_authenticated,reject"
postconf -P "submission/inet/smtpd_delay_reject=no"
postconf -P "submission/inet/smtpd_tls_security_level=none"

service rsyslog start
service postfix start

tail -f /var/log/mail.log
```

---

## 14. ¿Por qué se agregan rutas manualmente?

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

## 15. Docker Compose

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

## 16. Explicación del Docker Compose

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

## 17. Dependencias externas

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
| Mail Relay -> Mail Server | TCP/25 |
| LAN -> Mail Server | TCP/143 |

Y que el firewall bloquee:

| Flujo | Estado esperado |
|---|---|
| LAN -> Mail Relay TCP/25 | Bloqueado |
| LAN -> Mail Server TCP/25 | Bloqueado |

El Mail Server interno esperado es:

| Elemento | Valor |
|---|---|
| Contenedor | `mail-server` |
| IP | `192.168.100.40` |
| Puerto SMTP | `25/TCP` |
| Dominio | `empresa.local` |

---

## 18. Construcción y ejecución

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

## 19. Orden correcto de arranque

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

## 20. Pruebas de conectividad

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

## 21. Pruebas de SMTP autenticado en puerto 587

### Verificar que el relay escucha en 587

```bash
docker exec -it mail-relay bash -c "ss -tlnp | grep -E ':25|:587'"
```

Resultado esperado:

```text
0.0.0.0:25
0.0.0.0:587
```

### Verificar conectividad desde PC1

```bash
docker exec -it PC1 bash -c "timeout 5 nc -vz 172.16.50.30 587"
```

Resultado esperado:

```text
Connection to 172.16.50.30 587 port [tcp/submission] succeeded!
```

### Verificar conectividad desde PC2

```bash
docker exec -it PC2 bash -c "timeout 5 nc -vz 172.16.50.30 587"
```

Resultado esperado:

```text
Connection to 172.16.50.30 587 port [tcp/submission] succeeded!
```

### Verificar que el puerto 25 desde PCs esté bloqueado

Desde PC1:

```bash
docker exec -it PC1 bash -c "timeout 5 nc -vz 172.16.50.30 25"
```

Desde PC2:

```bash
docker exec -it PC2 bash -c "timeout 5 nc -vz 172.16.50.30 25"
```

Resultado esperado:

```text
fallo de conexión o timeout
```

---

## 22. Valores Base64 para AUTH LOGIN

Para probar SMTP AUTH manualmente con Telnet se usan estos valores:

```text
usuario1@empresa.local = dXN1YXJpbzFAZW1wcmVzYS5sb2NhbA==
usuario2@empresa.local = dXN1YXJpbzJAZW1wcmVzYS5sb2NhbA==
1234                   = MTIzNA==
```

Es importante escribirlos completos. Por ejemplo, para `usuario1@empresa.local` la cadena termina en:

```text
==
```

Si se omiten esos caracteres, la autenticación falla.

---

## 23. Prueba válida: usuario1 envía como usuario1

Desde PC1:

```bash
docker exec -it PC1 bash
telnet 172.16.50.30 587
```

Ejecutar línea por línea:

```text
EHLO pc1.empresa.local
AUTH LOGIN
dXN1YXJpbzFAZW1wcmVzYS5sb2NhbA==
MTIzNA==
MAIL FROM:<usuario1@empresa.local>
RCPT TO:<usuario2@empresa.local>
DATA
Subject: Prueba buena usuario1

Este correo debe pasar porque usuario1 se autentico y envia como usuario1.
.
QUIT
```

Resultado esperado:

```text
235 2.7.0 Authentication successful
250 2.1.0 Ok
250 2.1.5 Ok
250 2.0.0 Ok: queued as ...
```

---

## 24. Prueba anti-spoofing: usuario1 intenta enviar como usuario2

Desde PC1:

```bash
docker exec -it PC1 bash
telnet 172.16.50.30 587
```

Ejecutar línea por línea:

```text
EHLO pc1.empresa.local
AUTH LOGIN
dXN1YXJpbzFAZW1wcmVzYS5sb2NhbA==
MTIzNA==
MAIL FROM:<usuario2@empresa.local>
```

Resultado esperado:

```text
553 5.7.1 Sender address rejected: not owned by user usuario1@empresa.local
```

Esta prueba valida que `usuario1@empresa.local` no puede suplantar a `usuario2@empresa.local`.

---

## 25. Prueba válida: usuario2 envía como usuario2

Desde PC2:

```bash
docker exec -it PC2 bash
telnet 172.16.50.30 587
```

Ejecutar línea por línea:

```text
EHLO pc2.empresa.local
AUTH LOGIN
dXN1YXJpbzJAZW1wcmVzYS5sb2NhbA==
MTIzNA==
MAIL FROM:<usuario2@empresa.local>
RCPT TO:<usuario1@empresa.local>
DATA
Subject: Prueba buena usuario2

Este correo debe pasar porque usuario2 se autentico y envia como usuario2.
.
QUIT
```

Resultado esperado:

```text
235 2.7.0 Authentication successful
250 2.1.0 Ok
250 2.1.5 Ok
250 2.0.0 Ok: queued as ...
```

---

## 26. Prueba anti-spoofing: usuario2 intenta enviar como usuario1

Desde PC2:

```bash
docker exec -it PC2 bash
telnet 172.16.50.30 587
```

Ejecutar línea por línea:

```text
EHLO pc2.empresa.local
AUTH LOGIN
dXN1YXJpbzJAZW1wcmVzYS5sb2NhbA==
MTIzNA==
MAIL FROM:<usuario1@empresa.local>
```

Resultado esperado:

```text
553 5.7.1 Sender address rejected: not owned by user usuario2@empresa.local
```

Esta prueba valida que `usuario2@empresa.local` no puede suplantar a `usuario1@empresa.local`.

---

## 27. Verificación de entrega en el relay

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

---

## 28. Verificación en el Mail Server

Después de enviar correos válidos desde el relay, verificar en el Mail Server:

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

## 29. Lectura por IMAP desde los PCs

El relay no expone IMAP. La lectura de correos se realiza directamente desde los PCs hacia el Mail Server interno usando IMAP en el puerto 143/TCP.

Leer buzón de `usuario1` desde PC1:

```bash
docker exec -it PC1 bash
telnet 192.168.100.40 143
```

Comandos IMAP:

```text
a login usuario1 1234
b select INBOX
c fetch 1:* envelope
d logout
```

Leer buzón de `usuario2` desde PC2:

```bash
docker exec -it PC2 bash
telnet 192.168.100.40 143
```

Comandos IMAP:

```text
a login usuario2 1234
b select INBOX
c fetch 1:* envelope
d logout
```

Para ver el contenido completo:

```text
a login usuario1 1234
b select INBOX
c fetch 1:* body[]
d logout
```

o:

```text
a login usuario2 1234
b select INBOX
c fetch 1:* body[]
d logout
```

---

## 30. Sobre ping, telnet y nc

En esta infraestructura puede ocurrir que `ping` falle aunque SMTP funcione.

Esto puede pasar porque `ping` usa ICMP, y el firewall puede bloquear ICMP mientras permite los puertos TCP necesarios.

Por eso las pruebas relevantes para correo son:

```bash
nc -vz 172.16.50.30 587
nc -vz 192.168.100.40 25
telnet 172.16.50.30 587
telnet 192.168.100.40 25
```

Si `nc` muestra conexión exitosa o `telnet` muestra el banner de Postfix, entonces la conectividad SMTP está funcionando aunque `ping` no responda.

---

## 31. Troubleshooting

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

Probar:

```bash
docker exec -it PC1 bash
telnet 172.16.50.30 587
```

Enviar:

```text
EHLO pc1.empresa.local
```

Debe aparecer una línea similar a:

```text
250-AUTH PLAIN LOGIN
```

Si no aparece, revisar dentro del relay:

```bash
docker exec -it mail-relay bash -c "postconf -P | grep submission"
docker exec -it mail-relay bash -c "postconf -n | grep sasl"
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
smtpd_sender_restrictions = reject_sender_login_mismatch
smtpd_delay_reject = no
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

## 32. Comandos útiles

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

## 33. Integración con el proyecto general

Este contenedor está diseñado para integrarse con el stack principal del proyecto de redes.

Requiere:

- Red Docker `firewall_dmz_pub_net`.
- Firewall en `172.16.50.1`.
- Mail Server en `192.168.100.40`.
- Reglas de firewall para SMTP Submission 587.
- Reglas de firewall para SMTP interno 25 entre relay y Mail Server.
- Política restrictiva con permisos explícitos.

El relay debe estar en la DMZ pública y el Mail Server debe permanecer en la DMZ privada.

---
## Seguridad final implementada en el Mail Relay

El Mail Relay implementa dos modos de operación diferenciados:

```text
1. Envío interno desde la LAN:
   PC1 / PC2 -> Mail Relay:587

2. Recepción externa desde WAN:
   WAN -> Mail Relay:25
```

Estos dos flujos tienen reglas de seguridad distintas.

### Envío interno por SMTP Submission 587

Los usuarios internos no envían correo por SMTP 25. En su lugar, los PCs de la LAN deben usar SMTP Submission en el puerto 587/TCP con autenticación SASL.

Flujo permitido:

```text
PC1 / PC2 -> Mail Relay:587 -> Mail Server:25
```

Usuarios configurados:

```text
usuario1@empresa.local / 1234
usuario2@empresa.local / 1234
```

Además, el relay valida que el usuario autenticado coincida con el remitente declarado en `MAIL FROM`.

Política aplicada:

```text
usuario1@empresa.local solo puede enviar como usuario1@empresa.local
usuario2@empresa.local solo puede enviar como usuario2@empresa.local
```

Esto evita que un usuario interno suplante a otro.

Ejemplos:

```text
AUTH usuario1@empresa.local + MAIL FROM:<usuario1@empresa.local> -> permitido
AUTH usuario1@empresa.local + MAIL FROM:<usuario2@empresa.local> -> rechazado

AUTH usuario2@empresa.local + MAIL FROM:<usuario2@empresa.local> -> permitido
AUTH usuario2@empresa.local + MAIL FROM:<usuario1@empresa.local> -> rechazado
```

La protección se implementa mediante:

```text
smtpd_sender_login_maps = hash:/etc/postfix/sender_login_maps
submission/inet/smtpd_sender_restrictions=reject_sender_login_mismatch
submission/inet/smtpd_recipient_restrictions=permit_sasl_authenticated,reject
submission/inet/smtpd_delay_reject=no
```

El archivo de asociación de remitentes es:

```text
/etc/postfix/sender_login_maps
```

Contenido:

```text
usuario1@empresa.local usuario1@empresa.local
usuario2@empresa.local usuario2@empresa.local
```

---

### Recepción externa desde WAN por SMTP 25

El puerto 25/TCP se conserva para recibir correos desde la WAN hacia usuarios internos del dominio `empresa.local`.

Flujo permitido:

```text
WAN -> Mail Relay:25 -> Mail Server:25
```

Este flujo no usa autenticación SMTP, porque representa correo entrante desde servidores externos. Sin embargo, se agregaron controles para evitar abuso:

```text
1. El relay no funciona como open relay.
2. La WAN no puede usar MAIL FROM con dominio interno empresa.local.
3. Solo se aceptan correos entrantes dirigidos al dominio empresa.local.
```

Ejemplo permitido:

```text
HELO externo.com
MAIL FROM:<alguien@externo.com>
RCPT TO:<usuario1@empresa.local>
```

Ejemplo rechazado por spoofing del dominio interno:

```text
HELO atacante.com
MAIL FROM:<usuario1@empresa.local>
```

Resultado esperado:

```text
554/553 No se aceptan remitentes internos por SMTP 25 sin autenticacion
```

Ejemplo rechazado por intento de open relay:

```text
HELO atacante.com
MAIL FROM:<atacante@externo.com>
RCPT TO:<victima@gmail.com>
```

Resultado esperado:

```text
Relay access denied
```

La protección contra spoofing del dominio interno desde WAN se implementa con:

```text
/etc/postfix/reject_internal_senders.regexp
```

Contenido:

```text
/^.*@empresa\.local$/ REJECT No se aceptan remitentes internos por SMTP 25 sin autenticacion
```

Configuración relevante:

```text
mynetworks = 127.0.0.0/8
smtpd_relay_restrictions = permit_sasl_authenticated, reject_unauth_destination
smtpd_sender_restrictions = check_sender_access regexp:/etc/postfix/reject_internal_senders.regexp,reject_non_fqdn_sender,reject_unknown_sender_domain
smtpd_recipient_restrictions = reject_unauth_destination
smtpd_delay_reject = no
```

La decisión importante es que el relay no considera confiables ni la LAN ni la WAN mediante `mynetworks`. Los usuarios internos deben autenticarse por 587, y la WAN solo puede entregar correo entrante válido por 25.

---

## Reglas de firewall agregadas para correo

En `firewall/nftables.conf.template`, dentro de `chain forward`, se agregaron las siguientes reglas:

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

Flujos permitidos:

```text
LAN -> Mail Relay:587
WAN -> Mail Relay:25
Mail Relay -> Mail Server:25
LAN -> Mail Server:143
```

Flujos bloqueados:

```text
LAN -> Mail Relay:25
LAN -> Mail Server:25
WAN -> Mail Server:25
WAN -> Mail Server:143
```

Esto obliga a que los usuarios internos usen SMTP autenticado por 587 y evita que el Mail Server interno quede expuesto directamente.

---

## Script de prueba WAN

Para simular un host externo en la WAN se agregó el script:

```text
tests/test-wan-mail.sh
```

Este script crea un contenedor temporal conectado a la red `firewall_wan_net`, instala herramientas de red y agrega una ruta hacia la DMZ pública mediante el firewall.

Ejecución:

```bash
./tests/test-wan-mail.sh
```

El contenedor temporal usa:

```text
Red WAN Docker: firewall_wan_net
IP esperada: 10.38.32.x
Firewall WAN: 10.38.32.2
Ruta agregada: 172.16.50.0/24 via 10.38.32.2
```

Esto permite probar el flujo:

```text
WAN test container -> Firewall -> Mail Relay:25
```

---

## Pruebas de validación

### 1. LAN hacia Mail Relay por 587 debe funcionar

```bash
docker exec -it PC1 bash -c "timeout 5 nc -vz 172.16.50.30 587"
docker exec -it PC2 bash -c "timeout 5 nc -vz 172.16.50.30 587"
```

Resultado esperado:

```text
succeeded
```

---

### 2. LAN hacia Mail Relay por 25 debe fallar

```bash
docker exec -it PC1 bash -c "timeout 5 nc -vz 172.16.50.30 25"
docker exec -it PC2 bash -c "timeout 5 nc -vz 172.16.50.30 25"
```

Resultado esperado:

```text
timeout / failed
```

---

### 3. Relay hacia Mail Server por 25 debe funcionar

```bash
docker exec -it mail-relay bash -c "timeout 5 bash -c '</dev/tcp/192.168.100.40/25' && echo OK || echo FAIL"
```

Resultado esperado:

```text
OK
```

---

### 4. Envío válido por 587 con usuario1

Desde PC1:

```bash
docker exec -it PC1 bash
telnet 172.16.50.30 587
```

Comandos SMTP:

```text
EHLO pc1.empresa.local
AUTH LOGIN
dXN1YXJpbzFAZW1wcmVzYS5sb2NhbA==
MTIzNA==
MAIL FROM:<usuario1@empresa.local>
RCPT TO:<usuario2@empresa.local>
DATA
Subject: Prueba buena usuario1 587

Este correo debe pasar porque usuario1 se autentico y envia como usuario1.
.
QUIT
```

Resultado esperado:

```text
235 2.7.0 Authentication successful
250 2.0.0 Ok: queued as ...
```

---

### 5. Spoofing interno por 587 debe fallar

Desde PC1, autenticado como `usuario1@empresa.local`, intentar enviar como `usuario2@empresa.local`:

```text
EHLO pc1.empresa.local
AUTH LOGIN
dXN1YXJpbzFAZW1wcmVzYS5sb2NhbA==
MTIzNA==
MAIL FROM:<usuario2@empresa.local>
```

Resultado esperado:

```text
553 5.7.1 Sender address rejected
```

---

### 6. Envío válido por 587 con usuario2

Desde PC2:

```bash
docker exec -it PC2 bash
telnet 172.16.50.30 587
```

Comandos SMTP:

```text
EHLO pc2.empresa.local
AUTH LOGIN
dXN1YXJpbzJAZW1wcmVzYS5sb2NhbA==
MTIzNA==
MAIL FROM:<usuario2@empresa.local>
RCPT TO:<usuario1@empresa.local>
DATA
Subject: Prueba buena usuario2 587

Este correo debe pasar porque usuario2 se autentico y envia como usuario2.
.
QUIT
```

Resultado esperado:

```text
235 2.7.0 Authentication successful
250 2.0.0 Ok: queued as ...
```

---

### 7. Spoofing interno por 587 con usuario2 debe fallar

Desde PC2, autenticado como `usuario2@empresa.local`, intentar enviar como `usuario1@empresa.local`:

```text
EHLO pc2.empresa.local
AUTH LOGIN
dXN1YXJpbzJAZW1wcmVzYS5sb2NhbA==
MTIzNA==
MAIL FROM:<usuario1@empresa.local>
```

Resultado esperado:

```text
553 5.7.1 Sender address rejected
```

---

### 8. WAN hacia Mail Relay por 25 debe funcionar

Ejecutar:

```bash
./tests/test-wan-mail.sh
```

Dentro del contenedor `wan-test`:

```bash
nc -vz 172.16.50.30 25
```

Resultado esperado:

```text
succeeded
```

---

### 9. WAN con remitente externo hacia usuario interno debe pasar

Dentro del contenedor `wan-test`:

```bash
telnet 172.16.50.30 25
```

Comandos SMTP:

```text
HELO externo.com
MAIL FROM:<alguien@externo.com>
RCPT TO:<usuario1@empresa.local>
DATA
Subject: Prueba WAN valida

Correo externo hacia usuario interno.
.
QUIT
```

Resultado esperado:

```text
250 2.0.0 Ok: queued as ...
```

---

### 10. WAN intentando fingir ser usuario interno debe fallar

Dentro del contenedor `wan-test`:

```bash
telnet 172.16.50.30 25
```

Comandos SMTP:

```text
HELO atacante.com
MAIL FROM:<usuario1@empresa.local>
```

Resultado esperado:

```text
554/553 No se aceptan remitentes internos por SMTP 25 sin autenticacion
```

También debe fallar con:

```text
MAIL FROM:<usuario2@empresa.local>
```

---

### 11. WAN no debe poder usar el relay como open relay

Dentro del contenedor `wan-test`:

```bash
telnet 172.16.50.30 25
```

Comandos SMTP:

```text
HELO atacante.com
MAIL FROM:<atacante@externo.com>
RCPT TO:<victima@gmail.com>
```

Resultado esperado:

```text
Relay access denied
```

---

## Estado validado actualizado

Durante las pruebas se confirmó:

```text
[OK] El contenedor mail-relay levanta correctamente.
[OK] El relay tiene IP 172.16.50.30.
[OK] El relay tiene ruta hacia 192.168.100.0/24 vía 172.16.50.1.
[OK] El relay alcanza al Mail Server en 192.168.100.40:25.
[OK] El Mail Server responde con banner SMTP de Postfix.
[OK] El relay escucha en el puerto 587/TCP para SMTP Submission.
[OK] Los PCs alcanzan al relay por el puerto 587/TCP.
[OK] Los PCs no pueden usar el puerto 25/TCP del relay.
[OK] Postfix anuncia AUTH LOGIN/PLAIN en el puerto 587.
[OK] usuario1@empresa.local puede autenticarse con contraseña.
[OK] usuario2@empresa.local puede autenticarse con contraseña.
[OK] usuario1@empresa.local puede enviar correos como usuario1@empresa.local.
[OK] usuario2@empresa.local puede enviar correos como usuario2@empresa.local.
[OK] usuario1@empresa.local no puede suplantar a usuario2@empresa.local.
[OK] usuario2@empresa.local no puede suplantar a usuario1@empresa.local.
[OK] La WAN puede entregar correo externo hacia usuarios internos por SMTP 25.
[OK] La WAN no puede usar remitentes del dominio empresa.local por SMTP 25 sin autenticación.
[OK] La WAN no puede usar el relay como open relay hacia dominios externos.
[OK] Los correos válidos son reenviados desde el relay hacia el Mail Server.
[OK] Los correos llegan y se almacenan en los buzones Maildir del Mail Server.
[OK] La cola del relay queda vacía después de la entrega.
[OK] La lectura de correos se realiza mediante IMAP 143 directamente contra el Mail Server.
```
```

Con esto, el Mail Server permanece protegido en la DMZ privada y el Mail Relay concentra la autenticación, validación y reenvío de correo.
