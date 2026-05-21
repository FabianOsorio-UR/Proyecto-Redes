# Mail Relay - Proyecto de Redes de Computadores

Este componente implementa el **relay de correo SMTP** del laboratorio usando Postfix dentro de un contenedor Docker.

Su función principal es recibir correos enviados desde los equipos de la LAN mediante **SMTP Submission autenticado en el puerto 587/TCP con STARTTLS obligatorio**, validar la identidad del remitente y reenviar los mensajes válidos hacia el Mail Server interno ubicado en la DMZ privada.

El relay también recibe correo externo desde la WAN por SMTP 25/TCP, pero bajo políticas restrictivas para evitar spoofing del dominio interno y evitar que el servidor funcione como open relay.

El relay **no almacena buzones de usuarios**. Su objetivo es actuar como intermediario seguro entre clientes internos, redes externas y el Mail Server interno.

Este componente forma parte de una infraestructura segmentada con firewall central, donde el tráfico entre zonas está controlado bajo una política restrictiva.

---

## 1. Rol del componente

El `mail-relay` representa el punto intermedio para el envío y recepción controlada de correo.

Este servidor:

- Recibe conexiones SMTP autenticadas en el puerto 587/TCP desde PC1 y PC2.
- Exige STARTTLS antes de permitir autenticación SMTP.
- Exige autenticación SMTP antes de aceptar correos de usuarios internos.
- Valida que cada usuario autenticado solo pueda enviar con su propio remitente.
- Recibe correo externo desde WAN por SMTP 25/TCP.
- Bloquea remitentes internos `@empresa.local` cuando llegan desde SMTP 25 sin autenticación.
- Evita funcionar como open relay hacia dominios externos no autorizados.
- Reenvía los correos dirigidos a `empresa.local` hacia el Mail Server interno.
- No almacena buzones locales de usuarios.
- No expone IMAP.
- No crea buzones finales.
- Se ubica en la DMZ pública.
- Se comunica con el Mail Server atravesando el firewall.
- Fuerza su ruta default para que el tráfico salga por el firewall y no por el gateway Docker `.254`.
- Trabaja junto con la configuración persistente y automática de Thunderbird en PC1 y PC2.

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
| Zona | DMZ pública |
| Red Docker | `firewall_dmz_pub_net` |
| IP asignada | `172.16.50.30` |
| Red lógica | `172.16.50.0/24` |
| Gateway lógico | `172.16.50.1` |
| Gateway Docker evitado | `172.16.50.254` |
| Dominio de correo | `empresa.local` |
| SMTP público | `25/TCP` |
| SMTP Submission | `587/TCP` |
| Mail Server destino | `192.168.100.40:25` |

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
DMZ pública
        |
        | SMTP interno
        | TCP/25
        v
Mail Server
192.168.100.40
DMZ privada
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

El relay permite recibir correo externo desde la WAN hacia usuarios internos del dominio `empresa.local`.

```text
WAN
10.38.32.0/24
        |
        | SMTP público
        | TCP/25
        v
Mail Relay
172.16.50.30
DMZ pública
        |
        | SMTP interno
        | TCP/25
        v
Mail Server
192.168.100.40
DMZ privada
```

Ejemplos permitidos:

```text
alguien@externo.com -> usuario1@empresa.local
alguien@externo.com -> usuario2@empresa.local
```

Ejemplos bloqueados:

```text
MAIL FROM:<usuario1@empresa.local> desde WAN
MAIL FROM:<usuario2@empresa.local> desde WAN
RCPT TO:<victima@gmail.com> desde WAN
```

Esto evita spoofing del dominio interno y evita open relay.

---

## 6. Usuarios SMTP autenticados

Usuarios configurados para autenticación SMTP en el relay:

| Usuario SMTP | Contraseña |
|---|---|
| `usuario1@empresa.local` | `user1mail2026` |
| `usuario2@empresa.local` | `user2mail2026` |

Política anti-spoofing aplicada:

```text
usuario1@empresa.local solo puede enviar como usuario1@empresa.local
usuario2@empresa.local solo puede enviar como usuario2@empresa.local
```

Comportamiento esperado:

```text
usuario1 autenticado + MAIL FROM:<usuario1@empresa.local> -> permitido
usuario1 autenticado + MAIL FROM:<usuario2@empresa.local> -> rechazado

usuario2 autenticado + MAIL FROM:<usuario2@empresa.local> -> permitido
usuario2 autenticado + MAIL FROM:<usuario1@empresa.local> -> rechazado
```

---

## 7. Cambios de seguridad implementados

En la versión final se fortaleció el relay con las siguientes mejoras:

```text
[OK] Se eliminaron contraseñas débiles tipo 1234.
[OK] Se agregaron contraseñas de mayor longitud.
[OK] SMTP Submission 587 exige STARTTLS.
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
[OK] Thunderbird queda persistente en PC1 y PC2.
[OK] Thunderbird queda preconfigurado automáticamente en PC1 y PC2.
[OK] El tráfico del relay sale por el firewall y no por el gateway Docker .254.
```

---

## 8. Elementos reemplazados

| Antes | Ahora |
|---|---|
| Contraseñas `1234` | Contraseñas `user1mail2026` y `user2mail2026` |
| SMTP AUTH por 587 sin cifrado | SMTP AUTH por 587 con STARTTLS obligatorio |
| `submission/inet/smtpd_tls_security_level=none` | `submission/inet/smtpd_tls_security_level=encrypt` |
| Pruebas SMTP manuales principales con Telnet | Pruebas automatizadas con swaks |
| `mynetworks` confiando en LAN/WAN | `mynetworks = 127.0.0.0/8` |
| AUTH visible antes de cifrar | AUTH solo disponible después de STARTTLS |
| WAN potencialmente abusando del relay | Bloqueo de spoofing y open relay |
| Configuración manual repetitiva de Thunderbird | Preconfiguración automática y persistente en PC1/PC2 |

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
│   ├── main.cf
│   └── transport
└── scripts/
    └── start.sh
```

| Archivo | Función |
|---|---|
| `Dockerfile` | Construye la imagen del relay |
| `docker-compose.yml` | Define el contenedor, red e IP fija |
| `postfix/main.cf` | Configuración principal de Postfix |
| `postfix/transport` | Tabla base de transporte del dominio |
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
| `netcat-openbsd` | Pruebas de puertos TCP con nc |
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
COPY postfix/transport /etc/postfix/transport
COPY scripts/start.sh /usr/local/bin/start.sh

RUN postmap /etc/postfix/transport && chmod +x /usr/local/bin/start.sh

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

---

## 15. Tabla de transporte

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

Después de crear o modificar esta tabla, debe ejecutarse:

```bash
postmap /etc/postfix/transport
```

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

## 17. Mapa anti-spoofing de remitentes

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

Este mapa es usado por Postfix para validar que el usuario autenticado coincida con el remitente declarado en `MAIL FROM`.

---

## 18. Bloqueo de spoofing desde WAN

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

## 19. Script de arranque

Archivo:

```text
scripts/start.sh
```

El script de arranque cumple las siguientes funciones:

- Elimina la ruta default automática de Docker.
- Configura la ruta default del relay por el firewall `172.16.50.1`.
- Prepara `/var/log/mail.log`.
- Crea la tabla de transporte hacia el Mail Server.
- Configura SASL para autenticación SMTP.
- Crea los usuarios SASL con contraseñas actualizadas.
- Configura `sender_login_maps`.
- Genera certificado autofirmado para STARTTLS.
- Configura TLS global en Postfix.
- Habilita el servicio Submission en el puerto 587.
- Exige STARTTLS en SMTP Submission.
- Activa restricciones anti-spoofing.
- Bloquea spoofing del dominio interno desde SMTP 25.
- Evita open relay.
- Inicia `rsyslog` y `postfix`.

Inicio esperado del script:

```bash
#!/bin/bash

ip route del default || true
ip route add default via 172.16.50.1 dev eth0 || true
```

Esta configuración reemplaza el uso del gateway Docker `.254` por el firewall real de la DMZ pública.

Final esperado del script:

```bash
service rsyslog start
service postfix start

tail -f /var/log/mail.log
```

---

## 20. ¿Por qué se modifica la ruta default?

Docker usa su propio gateway en la red DMZ pública:

```text
172.16.50.254
```

Pero en la arquitectura del laboratorio el gateway legítimo es el firewall:

```text
172.16.50.1
```

Por eso el contenedor elimina la ruta default automática y agrega:

```bash
ip route del default || true
ip route add default via 172.16.50.1 dev eth0 || true
```

Ruta esperada:

```text
default via 172.16.50.1 dev eth0
172.16.50.0/24 dev eth0 proto kernel scope link src 172.16.50.30
```

Para verificar que el tráfico hacia el Mail Server pasa por el firewall:

```bash
docker exec -it mail-relay bash -c "ip route get 192.168.100.40"
```

Respuesta esperada:

```text
192.168.100.40 via 172.16.50.1 dev eth0 src 172.16.50.30
```

---

## 21. Docker Compose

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

`cap_add: NET_ADMIN` es necesario para poder modificar rutas dentro del contenedor.

---

## 22. Dependencias externas

Este componente requiere que exista la red Docker:

```text
firewall_dmz_pub_net
```

También requiere que el firewall esté conectado a las redes correspondientes:

| Zona | IP del firewall |
|---|---|
| DMZ pública | `172.16.50.1` |
| DMZ privada | `192.168.100.1` |
| LAN | `220.200.20.10` |
| WAN | `10.38.32.2` |

El Mail Server interno esperado es:

| Elemento | Valor |
|---|---|
| Contenedor | `mail-server` |
| IP | `192.168.100.40` |
| Puerto SMTP | `25/TCP` |
| Puerto IMAP | `143/TCP` |
| Dominio | `empresa.local` |

---

## 23. Construcción y ejecución

Desde la raíz del proyecto se levanta toda la infraestructura con:

```bash
./desplegar-todo.sh
```

Para detener la infraestructura:

```bash
./stop-lab.sh
```

Desde la carpeta `mail-relay/` también puede levantarse individualmente con:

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
docker exec -it mail-relay bash -c "tail -n 100 /var/log/mail.log"
```

---

## 24. Orden correcto de arranque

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
lan_net
firewall_wan_net
```

Si estas redes no existen, el relay no puede iniciar.

---

## 25. Configuración automática de Thunderbird

Además de las pruebas por consola, la infraestructura permite usar Thunderbird como cliente gráfico desde PC1 y PC2.

La configuración de Thunderbird se hace automáticamente desde el despliegue de los PCs. El script detecta el perfil activo real de Thunderbird y escribe la configuración en el `prefs.js` correspondiente.

Esto evita que el profesor o un compañero tenga que llenar manualmente:

```text
servidor IMAP
servidor SMTP
puertos
STARTTLS
usuario SMTP
usuario IMAP
dirección de correo
```

La primera vez puede pedir:

```text
contraseña
excepción de certificado autofirmado
```

Luego esa información queda persistente en los volúmenes de Thunderbird.

### PC1 - usuario1

```text
Correo: usuario1@empresa.local
Contraseña: user1mail2026

IMAP:
Servidor: 192.168.100.40
Puerto: 143
Seguridad: STARTTLS
Usuario: usuario1

SMTP:
Servidor: 172.16.50.30
Puerto: 587
Seguridad: STARTTLS
Usuario: usuario1@empresa.local
```

### PC2 - usuario2

```text
Correo: usuario2@empresa.local
Contraseña: user2mail2026

IMAP:
Servidor: 192.168.100.40
Puerto: 143
Seguridad: STARTTLS
Usuario: usuario2

SMTP:
Servidor: 172.16.50.30
Puerto: 587
Seguridad: STARTTLS
Usuario: usuario2@empresa.local
```

Diferencia importante:

```text
IMAP user  = usuario1 / usuario2
SMTP user  = usuario1@empresa.local / usuario2@empresa.local
From email = usuario1@empresa.local / usuario2@empresa.local
```

---

## 26. Persistencia de Thunderbird

PC1 y PC2 montan volúmenes persistentes para Thunderbird:

```text
pc1_thunderbird        -> /root/.thunderbird
pc1_thunderbird_cache  -> /root/.cache/thunderbird
pc2_thunderbird        -> /root/.thunderbird
pc2_thunderbird_cache  -> /root/.cache/thunderbird
```

Esto permite conservar:

- Cuentas configuradas.
- Preferencias de Thunderbird.
- Certificados aceptados.
- Contraseñas guardadas si se marca la opción de recordarlas.
- Caché IMAP.

No se deben borrar estos volúmenes si se quiere conservar la configuración:

```bash
docker volume rm pc1_thunderbird pc1_thunderbird_cache
docker volume rm pc2_thunderbird pc2_thunderbird_cache
```

Estos comandos solo se usan si se quiere simular una primera ejecución limpia.

---

## 27. Pruebas automatizadas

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

## 28. Pruebas SMTP con swaks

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

### Prueba anti-spoofing

```bash
docker exec -it PC1 bash -c "swaks --server 172.16.50.30 --port 587 --tls --auth LOGIN --auth-user usuario1@empresa.local --auth-password user1mail2026 --from usuario2@empresa.local --to usuario1@empresa.local --header 'Subject: Spoofing bloqueado' --body 'Este correo debe ser rechazado.'"
```

Resultado esperado:

```text
553 5.7.1 Sender address rejected
```

---

## 29. Verificación de entrega en el relay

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

## 30. Verificación en el Mail Server

Después de enviar correos válidos desde el relay, verificar en el Mail Server:

```bash
docker exec -it mail-server bash -c "find /home/usuario1/Maildir -type f"
docker exec -it mail-server bash -c "find /home/usuario2/Maildir -type f"
```

Ver asuntos:

```bash
docker exec -it mail-server bash -c "grep -R '^Subject:' /home/usuario1/Maildir /home/usuario2/Maildir | tail -n 20"
```

---

## 31. Lectura por IMAP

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

Para usuario2:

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

## 32. Sobre certificados autofirmados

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

Para evitar que Thunderbird pida la excepción cada vez que se reconstruye el relay, se recomienda persistir:

```text
/etc/postfix/certs
```

mediante un volumen Docker.

---

## 33. Sobre ping, telnet, nc y swaks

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

## 34. Troubleshooting

### Error: red externa no encontrada

Mensaje típico:

```text
network firewall_dmz_pub_net declared as external, but could not be found
```

Solución:

```bash
docker network ls
```

La red debe existir antes de levantar el `mail-relay`. Normalmente la crea el stack del firewall.

### El relay no aparece en docker ps

Revisar contenedores detenidos:

```bash
docker ps -a
```

Ver logs:

```bash
docker logs mail-relay --tail=100
```

### Error: no se puede agregar ruta

Verificar que el compose tenga:

```yaml
cap_add:
  - NET_ADMIN
```

### No se puede conectar al Mail Server

Revisar rutas en el relay:

```bash
docker exec -it mail-relay bash -c "ip route"
```

Debe existir:

```text
default via 172.16.50.1 dev eth0
```

Probar puerto SMTP:

```bash
docker exec -it mail-relay bash -c "timeout 5 nc -vz 192.168.100.40 25"
```

Si falla, revisar:

- Que el Mail Server esté corriendo.
- Que Postfix esté escuchando en el puerto 25.
- Que el firewall permita `172.16.50.30 -> 192.168.100.40 TCP/25`.
- Que la ruta de retorno del Mail Server apunte hacia `192.168.100.1`.

### SMTP AUTH no aparece en EHLO

En la configuración final, AUTH no debe aparecer antes de STARTTLS.

Esto es correcto por seguridad.

Con `swaks --tls`, después de STARTTLS sí debe aparecer AUTH.

### Falla la autenticación

Revisar usuarios SASL:

```bash
docker exec -it mail-relay bash -c "sasldblistusers2"
```

Resultado esperado:

```text
usuario1@empresa.local: userPassword
usuario2@empresa.local: userPassword
```

Revisar permisos:

```bash
docker exec -it mail-relay bash -c "ls -l /etc/sasldb2"
```

Permisos esperados:

```text
-rw-r----- root postfix /etc/sasldb2
```

### Thunderbird no envía correo

Revisar que la cuenta tenga:

```text
From: usuario1@empresa.local
From: usuario2@empresa.local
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

### Thunderbird no carga buzones

Si la cuenta está creada pero no aparecen correos, puede ser caché IMAP local.

Solución para PC1:

```bash
docker exec -it PC1 bash -c "pkill thunderbird || true"
docker exec -it PC1 bash -c "rm -rf /root/.thunderbird/*/ImapMail"
```

Luego abrir Thunderbird otra vez y recibir mensajes.

---

## 35. Comandos útiles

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
docker exec -it mail-relay bash -c "postconf -n"
```

Ver configuración específica del servicio submission:

```bash
docker exec -it mail-relay bash -c "postconf -P | grep submission"
```

Ver cola de correo:

```bash
docker exec -it mail-relay bash -c "mailq"
```

Ver usuarios SASL:

```bash
docker exec -it mail-relay bash -c "sasldblistusers2"
```

Ver procesos:

```bash
docker exec -it mail-relay bash -c "ps aux"
```

Ver puertos abiertos:

```bash
docker exec -it mail-relay bash -c "ss -tlnp"
```

Ver rutas:

```bash
docker exec -it mail-relay bash -c "ip route"
```

Ver logs:

```bash
docker exec -it mail-relay bash -c "tail -n 100 /var/log/mail.log"
```

---

## 36. Integración con el proyecto general

Este contenedor está diseñado para integrarse con el stack principal del proyecto de redes.

Requiere:

- Red Docker `firewall_dmz_pub_net`.
- Firewall en `172.16.50.1`.
- Mail Server en `192.168.100.40`.
- Reglas de firewall para SMTP Submission 587.
- Reglas de firewall para SMTP público 25 desde WAN.
- Reglas de firewall para SMTP interno 25 entre relay y Mail Server.
- Política restrictiva con permisos explícitos.
- PCs con Thunderbird persistente y preconfigurado automáticamente.

El relay debe estar en la DMZ pública y el Mail Server debe permanecer en la DMZ privada.

---

## 37. Estado final validado

Durante las pruebas se confirmó:

```text
[OK] El contenedor mail-relay levanta correctamente.
[OK] El relay tiene IP 172.16.50.30.
[OK] El relay usa default gateway 172.16.50.1.
[OK] El relay no usa gateway Docker .254.
[OK] El relay alcanza al Mail Server en 192.168.100.40:25.
[OK] El relay escucha en el puerto 25/TCP.
[OK] El relay escucha en el puerto 587/TCP.
[OK] SMTP Submission 587 exige STARTTLS.
[OK] SMTP AUTH solo aparece después de STARTTLS.
[OK] Los PCs alcanzan al relay por el puerto 587/TCP.
[OK] Los PCs no usan el puerto 25/TCP del relay para envío interno.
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
[OK] Thunderbird queda persistente en PC1 y PC2.
[OK] Thunderbird queda preconfigurado automáticamente para usuario1 y usuario2.
```

Con esto, el Mail Server permanece protegido en la DMZ privada y el Mail Relay concentra la autenticación, cifrado, validación y reenvío de correo.
