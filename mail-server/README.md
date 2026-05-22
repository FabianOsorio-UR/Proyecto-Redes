# Mail Server Interno - Proyecto de Redes de Computadores

Este componente implementa un **servidor de correo interno seguro** usando **Postfix** y **Dovecot** dentro de un contenedor Docker.

Su función principal es recibir los correos entregados por el **Mail Relay** ubicado en la DMZ pública y almacenarlos en buzones locales para que los usuarios puedan consultarlos mediante **IMAP en el puerto 143/TCP con STARTTLS obligatorio**.

El Mail Server no se encarga de autenticar usuarios SMTP ni de validar spoofing de remitente. Esa función se realiza en el Mail Relay mediante SMTP Submission en el puerto 587/TCP con STARTTLS, autenticación SASL, anti-spoofing y controles sobre SMTP 25/TCP para tráfico proveniente desde WAN.

Este servidor forma parte de una infraestructura segmentada con firewall central, donde el tráfico entre zonas está controlado bajo una política restrictiva.

---

## 1. Rol del componente

El `mail-server` representa el servidor interno donde viven los buzones de correo.

Este servidor:

- Recibe correos por SMTP en el puerto `25/TCP`.
- Acepta correos para el dominio `empresa.local`.
- Almacena mensajes en buzones locales tipo Maildir.
- Expone IMAP en el puerto `143/TCP` para lectura de correo.
- Exige STARTTLS antes de permitir login IMAP.
- Autentica usuarios IMAP mediante usuarios Linux locales.
- Crea usuarios locales de prueba.
- Recibe correo únicamente desde el Mail Relay `172.16.50.30`.
- Guarda los buzones en un volumen Docker para que los correos sean persistentes.
- No está pensado para recibir tráfico SMTP directamente desde la LAN.
- No está pensado para recibir tráfico SMTP directamente desde la WAN.
- No expone SMTP Submission 587; ese servicio pertenece al Mail Relay.
- No implementa anti-spoofing SMTP; esa función pertenece al Mail Relay.
- No debe conectarse directamente a la DMZ pública, porque eso rompería la segmentación planteada.
- Se comunica con otras redes usando el firewall como gateway, no el gateway Docker `.254`.
- Trabaja junto con Thunderbird persistente y preconfigurado automáticamente en PC1 y PC2.

---

## 2. Ubicación en la topología

| Elemento | Valor |
|---|---|
| Componente | Mail Server Interno |
| Contenedor | `mail-server` |
| Imagen base | `debian:12` |
| Servicios principales | Postfix + Dovecot |
| Zona | DMZ privada |
| Red Docker | `firewall_dmz_priv_net` |
| IP asignada | `192.168.100.40` |
| Red lógica | `192.168.100.0/24` |
| Gateway lógico | `192.168.100.1` |
| Gateway Docker evitado | `192.168.100.254` |
| Dominio de correo | `empresa.local` |
| Puerto SMTP interno | `25/TCP` |
| Puerto IMAP | `143/TCP` |
| Seguridad IMAP | STARTTLS obligatorio |
| Buzones | Maildir |
| Persistencia | Volumen Docker sobre `/home` |

---

## 3. Arquitectura general de correo

La infraestructura de correo se divide en dos componentes:

```text
Mail Relay  -> DMZ pública
Mail Server -> DMZ privada
```

El Mail Relay concentra:

```text
SMTP Submission 587
STARTTLS para envío interno
Autenticación SMTP
Control anti-spoofing
Recepción externa por SMTP 25
Bloqueo de open relay
Reenvío hacia el servidor interno
```

El Mail Server concentra:

```text
Recepción final de correos
Almacenamiento en Maildir
Lectura por IMAP STARTTLS
Buzones de usuario
Persistencia de mensajes
```

---

## 4. Flujo esperado de correo

El servidor interno participa principalmente en dos flujos:

```text
1. Recepción de correos desde el Mail Relay.
2. Lectura de correos desde los PCs de los usuarios mediante IMAP STARTTLS.
```

---

## 4.1 Envío interno desde LAN

Los usuarios internos no envían correo directamente al Mail Server.

El flujo correcto es:

```text
PC1 / PC2
LAN
   |
   | SMTP Submission autenticado
   | TCP/587 + STARTTLS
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

Esto significa:

```text
PC1 / PC2 -> Mail Relay:587 STARTTLS + AUTH -> Mail Server:25
```

Los PCs no deben usar:

```text
PC1 / PC2 -> Mail Server:25
```

Ese flujo debe estar bloqueado por el firewall.

---

## 4.2 Recepción externa desde WAN

Los correos externos llegan primero al Mail Relay por SMTP 25.

El flujo correcto es:

```text
WAN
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
   |
   v
Buzón del usuario
```

Esto significa:

```text
WAN -> Mail Relay:25 -> Mail Server:25
```

La WAN no debe poder entregar correo directamente al Mail Server:

```text
WAN -X-> Mail Server:25
```

---

## 4.3 Lectura de correo desde PCs

Los usuarios leen el correo directamente desde el `mail-server` usando IMAP con STARTTLS.

```text
PC1 / PC2
LAN
   |
   | IMAP
   | TCP/143 + STARTTLS
   v
Mail Server
192.168.100.40
```

Flujo permitido:

```text
PC1 / PC2 -> Mail Server:143 STARTTLS
```

El login IMAP no debe realizarse en texto claro. Dovecot exige STARTTLS antes de aceptar autenticación.

---

## 5. Cambios de seguridad implementados

En la versión final se fortaleció el Mail Server con las siguientes mejoras:

```text
[OK] Se eliminaron contraseñas débiles tipo 1234.
[OK] Se agregaron contraseñas de mayor longitud.
[OK] IMAP 143 ahora exige STARTTLS.
[OK] Dovecot no acepta login plano sin cifrado.
[OK] Se genera certificado autofirmado para IMAP STARTTLS.
[OK] Se mantiene Maildir como formato de almacenamiento.
[OK] Se mantiene persistencia mediante volumen Docker.
[OK] El Mail Server solo confía en localhost y en el Mail Relay.
[OK] El Mail Server no expone SMTP Submission 587.
[OK] Los PCs no pueden enviar directamente al Mail Server por SMTP 25.
[OK] La WAN no puede llegar al Mail Server por SMTP 25.
[OK] La WAN no puede llegar al Mail Server por IMAP 143.
[OK] Las pruebas IMAP se migraron de Telnet a openssl s_client con STARTTLS.
[OK] Thunderbird puede leer buzones usando IMAP STARTTLS.
[OK] Thunderbird queda persistente en PC1 y PC2.
[OK] Thunderbird queda preconfigurado automáticamente en PC1 y PC2.
[OK] El tráfico del Mail Server sale por el firewall y no por el gateway Docker .254.
```

---

## 6. Elementos reemplazados

Durante el hardening se eliminaron o reemplazaron prácticas inseguras o menos adecuadas:

| Antes | Ahora |
|---|---|
| Contraseñas `1234` | Contraseñas `user1mail2026` y `user2mail2026` |
| IMAP 143 sin cifrado | IMAP 143 con STARTTLS obligatorio |
| `disable_plaintext_auth = no` | `disable_plaintext_auth = yes` |
| `ssl = no` | `ssl = required` |
| Login IMAP manual con Telnet | Prueba IMAP con `openssl s_client -starttls imap` |
| Documentación con credenciales antiguas | Documentación con credenciales actualizadas |
| Mail Server confiando en redes amplias | Mail Server confiando solo en `127.0.0.0/8` y `172.16.50.30/32` |
| Lectura IMAP sin cifrado | Lectura IMAP cifrada mediante STARTTLS |
| Pruebas manuales dispersas | Scripts automatizados en `tests/` |
| Configuración manual repetitiva de Thunderbird | Thunderbird persistente y preconfigurado automáticamente |

Telnet ya no se usa como prueba principal de IMAP porque no permite validar cómodamente STARTTLS. Se conserva solo como herramienta auxiliar de diagnóstico si se requiere observar banners o conectividad básica.

---

## 7. Justificación de seguridad

El Mail Server está ubicado en la DMZ privada porque almacena información sensible: los buzones de los usuarios.

La arquitectura separa funciones:

```text
Mail Relay  -> Autenticación SMTP, STARTTLS, anti-spoofing, recepción externa y reenvío
Mail Server -> Almacenamiento, buzones e IMAP STARTTLS
```

Esto permite:

- Evitar exponer directamente los buzones a la red pública.
- Mantener el servidor interno aislado en una zona privada.
- Permitir que el firewall controle qué zonas pueden acceder al servidor.
- Autorizar únicamente flujos necesarios.
- Separar la recepción y validación SMTP del almacenamiento.
- Evitar que los PCs se salten el Mail Relay.
- Evitar que la WAN entregue correos directamente al Mail Server.
- Cifrar credenciales IMAP mediante STARTTLS.
- Facilitar auditoría y diagnóstico por componente.
- Reducir la superficie de ataque del servidor interno.

Política esperada:

| Flujo | Estado |
|---|---|
| LAN -> Mail Relay TCP/587 | Permitido |
| LAN -> Mail Relay TCP/25 | Bloqueado |
| WAN -> Mail Relay TCP/25 | Permitido |
| WAN -> Mail Relay TCP/587 | Bloqueado |
| Mail Relay -> Mail Server TCP/25 | Permitido |
| LAN -> Mail Server TCP/143 | Permitido |
| LAN -> Mail Server TCP/25 | Bloqueado |
| WAN -> Mail Server TCP/25 | Bloqueado |
| WAN -> Mail Server TCP/143 | Bloqueado |

---

## 8. Relación con SMTP 587 y controles del Mail Relay

El Mail Server no expone SMTP 587.

El puerto 587/TCP pertenece al Mail Relay y se usa para que los PCs internos envíen correo autenticado con STARTTLS.

Flujo interno de envío:

```text
PC1 / PC2 -> Mail Relay:587 STARTTLS + AUTH -> Mail Server:25
```

El Mail Relay implementa:

```text
STARTTLS en 587
SMTP AUTH
SASL
sender_login_maps
reject_sender_login_mismatch
```

Esto evita que un usuario interno suplante a otro.

Ejemplos:

```text
usuario1@empresa.local autenticado -> MAIL FROM:<usuario1@empresa.local> permitido
usuario1@empresa.local autenticado -> MAIL FROM:<usuario2@empresa.local> rechazado

usuario2@empresa.local autenticado -> MAIL FROM:<usuario2@empresa.local> permitido
usuario2@empresa.local autenticado -> MAIL FROM:<usuario1@empresa.local> rechazado
```

El Mail Server solo recibe el resultado final:

```text
Mail Relay -> Mail Server:25
```

---

## 9. Relación con WAN y protección anti-spoofing externo

La WAN puede entregar correos al dominio interno únicamente a través del Mail Relay:

```text
WAN -> Mail Relay:25 -> Mail Server:25
```

El Mail Server no recibe conexiones directas desde WAN.

Además, en el Mail Relay se implementó una protección para impedir que un host externo finja ser un usuario interno mediante SMTP 25.

Ejemplo bloqueado en el relay:

```text
HELO atacante.com
MAIL FROM:<usuario1@empresa.local>
```

Resultado esperado:

```text
No se aceptan remitentes internos por SMTP 25 sin autenticacion
```

Ejemplo permitido desde WAN:

```text
HELO externo.com
MAIL FROM:<alguien@externo.com>
RCPT TO:<usuario1@empresa.local>
```

El Mail Relay también evita funcionar como open relay.

Ejemplo bloqueado:

```text
HELO atacante.com
MAIL FROM:<atacante@externo.com>
RCPT TO:<victima@gmail.com>
```

Resultado esperado:

```text
Relay access denied
```

El Mail Server no implementa directamente estos controles. Su protección depende de la segmentación y de que solo el Mail Relay pueda entregarle correo por SMTP 25.

---

## 10. Reglas de firewall relacionadas con Mail Server

En `firewall/nftables.conf.template`, las reglas de correo relevantes son:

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

Estas reglas permiten:

```text
LAN -> Mail Relay:587
WAN -> Mail Relay:25
Mail Relay -> Mail Server:25
LAN -> Mail Server:143
```

Y mantienen bloqueado:

```text
LAN -> Mail Relay:25
LAN -> Mail Server:25
WAN -> Mail Server:25
WAN -> Mail Server:143
WAN -> Mail Relay:587
```

La regla más importante para este componente es:

```nft
ip saddr $MAIL_RELAY ip daddr $MAIL_SRV tcp dport 25 accept
```

Esto garantiza que el Mail Server solo reciba SMTP desde el Mail Relay.

No se abren puertos adicionales para STARTTLS porque STARTTLS opera sobre el mismo puerto IMAP:

```text
IMAP STARTTLS -> 143/TCP
```

---

## 11. Estructura del componente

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
| `dovecot/dovecot.conf` | Configuración del servicio IMAP con STARTTLS |
| `scripts/start.sh` | Configura rutas, usuarios, certificados, buzones y arranca servicios |
| `README.md` | Documentación del componente |

---

## 12. Dockerfile

El contenedor se construye a partir de `debian:12`.

Paquetes instalados:

| Paquete | Uso |
|---|---|
| `postfix` | Servidor SMTP para recibir correo |
| `dovecot-core` | Núcleo del servidor Dovecot |
| `dovecot-imapd` | Servicio IMAP |
| `openssl` | Generación de certificados autofirmados y pruebas STARTTLS |
| `mailutils` | Herramientas básicas de correo |
| `net-tools` | Utilidades de red |
| `iputils-ping` | Pruebas ICMP |
| `telnet` | Diagnóstico manual básico |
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
    openssl \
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

## 13. Configuración de Postfix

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

mynetworks = 127.0.0.0/8 172.16.50.30/32

smtpd_relay_restrictions = permit_mynetworks, reject_unauth_destination

maillog_file = /var/log/mail.log
```

### 13.1 `myhostname`

```conf
myhostname = mail-server.empresa.local
```

Define el nombre completo del servidor.

### 13.2 `mydomain`

```conf
mydomain = empresa.local
```

Define el dominio de correo usado en el laboratorio.

### 13.3 `mydestination`

```conf
mydestination = $myhostname, localhost.$mydomain, localhost, $mydomain
```

Indica que este servidor sí debe aceptar y entregar localmente los correos dirigidos a `empresa.local`.

Esto es una diferencia importante con el relay. El relay no guarda correos; el Mail Server sí.

### 13.4 `home_mailbox`

```conf
home_mailbox = Maildir/
```

Indica que los mensajes se almacenan en formato Maildir dentro del directorio home de cada usuario.

Ejemplo:

```text
/home/usuario1/Maildir/new/
```

### 13.5 `mynetworks`

```conf
mynetworks = 127.0.0.0/8 172.16.50.30/32
```

Define qué origen es considerado confiable para entrega SMTP.

En esta arquitectura, el Mail Server solo debe confiar en:

```text
localhost
Mail Relay: 172.16.50.30
```

No es recomendable confiar en toda la LAN ni en toda la WAN, porque el envío SMTP de usuarios debe pasar por el Mail Relay autenticado.

### 13.6 `smtpd_relay_restrictions`

```conf
smtpd_relay_restrictions = permit_mynetworks, reject_unauth_destination
```

Permite tráfico desde redes confiables y rechaza destinos no autorizados.

En este caso, la red confiable relevante es el Mail Relay.

---

## 14. Configuración de Dovecot

Archivo:

```text
dovecot/dovecot.conf
```

Configuración esperada:

```conf
protocols = imap
listen = *

disable_plaintext_auth = yes
auth_mechanisms = plain login

mail_location = maildir:~/Maildir

ssl = required
ssl_cert = </etc/dovecot/certs/mailserver.crt
ssl_key = </etc/dovecot/certs/mailserver.key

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

### 14.1 `protocols`

```conf
protocols = imap
```

Activa el protocolo IMAP.

### 14.2 `listen`

```conf
listen = *
```

Permite escuchar en todas las interfaces del contenedor.

### 14.3 `disable_plaintext_auth`

```conf
disable_plaintext_auth = yes
```

Impide autenticación en texto claro cuando no hay TLS activo.

### 14.4 `auth_mechanisms`

```conf
auth_mechanisms = plain login
```

Permite mecanismos de autenticación `plain` y `login`, pero solo después de establecer STARTTLS.

### 14.5 `mail_location`

```conf
mail_location = maildir:~/Maildir
```

Le dice a Dovecot dónde están los correos de cada usuario.

### 14.6 `ssl = required`

```conf
ssl = required
```

Exige TLS para el servicio IMAP.

En este laboratorio se usa IMAP 143 con STARTTLS. En un despliegue productivo también podría evaluarse IMAPS 993.

### 14.7 `ssl_cert` y `ssl_key`

```conf
ssl_cert = </etc/dovecot/certs/mailserver.crt
ssl_key = </etc/dovecot/certs/mailserver.key
```

Indican el certificado y la llave privada usados por Dovecot para STARTTLS.

### 14.8 `passdb` y `userdb`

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

## 15. Usuarios y buzones

El servidor crea dos usuarios de prueba:

| Usuario | Contraseña | Correo |
|---|---|---|
| `usuario1` | `user1mail2026` | `usuario1@empresa.local` |
| `usuario2` | `user2mail2026` | `usuario2@empresa.local` |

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

## 16. Persistencia de correos

Los correos quedan guardados en los buzones Maildir de cada usuario:

```text
/home/usuario1/Maildir/
/home/usuario2/Maildir/
```

Para evitar que los correos se pierdan al recrear el contenedor, el `docker-compose.yml` monta un volumen Docker sobre `/home`.

Esto permite que los correos persistan después de ejecutar:

```bash
./stop-lab.sh
./desplegar-todo.sh
```

También persisten si se ejecuta desde `mail-server/`:

```bash
docker compose down
docker compose up -d --build
```

No se debe usar:

```bash
docker compose down -v
docker volume prune -f
docker system prune --volumes
```

porque estos comandos pueden eliminar los volúmenes y borrar los correos almacenados.

---

## 17. Persistencia de certificados IMAP

El Mail Server genera un certificado autofirmado para IMAP STARTTLS:

```text
/etc/dovecot/certs/mailserver.crt
/etc/dovecot/certs/mailserver.key
```

Para evitar que Thunderbird pida aceptar la excepción de certificado cada vez que se reconstruye el contenedor, se recomienda persistir:

```text
/etc/dovecot/certs
```

mediante un volumen Docker.

Si los certificados no son persistentes, Thunderbird puede volver a mostrar advertencias aunque la configuración de cuenta sí sea persistente.

---

## 18. Script de arranque

Archivo:

```text
scripts/start.sh
```

El script de arranque cumple las siguientes funciones:

1. Elimina la ruta default automática de Docker si aplica.
2. Fuerza salida hacia otras redes mediante el firewall `192.168.100.1`.
3. Prepara `/var/log/mail.log`.
4. Crea usuarios locales si no existen.
5. Actualiza contraseñas de usuarios locales.
6. Crea buzones Maildir.
7. Genera certificado autofirmado para IMAP STARTTLS.
8. Ajusta permisos del certificado.
9. Inicia `rsyslog`, `postfix` y `dovecot`.

Contenido esperado:

```bash
#!/bin/bash

ip route del default || true
ip route add default via 192.168.100.1 dev eth0 || true

touch /var/log/mail.log
chmod 666 /var/log/mail.log

if ! id usuario1 >/dev/null 2>&1; then
    useradd -m usuario1
fi

echo "usuario1:user1mail2026" | chpasswd
mkdir -p /home/usuario1/Maildir/{cur,new,tmp}
chown -R usuario1:usuario1 /home/usuario1/Maildir

if ! id usuario2 >/dev/null 2>&1; then
    useradd -m usuario2
fi

echo "usuario2:user2mail2026" | chpasswd
mkdir -p /home/usuario2/Maildir/{cur,new,tmp}
chown -R usuario2:usuario2 /home/usuario2/Maildir

# Certificado autofirmado para STARTTLS IMAP
mkdir -p /etc/dovecot/certs

if [ ! -f /etc/dovecot/certs/mailserver.crt ] || [ ! -f /etc/dovecot/certs/mailserver.key ]; then
    openssl req -x509 -nodes -newkey rsa:2048 \
      -keyout /etc/dovecot/certs/mailserver.key \
      -out /etc/dovecot/certs/mailserver.crt \
      -days 365 \
      -subj "/C=CO/ST=Bogota/L=Bogota/O=Empresa/OU=Redes/CN=mail-server.empresa.local"
fi

chmod 600 /etc/dovecot/certs/mailserver.key
chmod 644 /etc/dovecot/certs/mailserver.crt

service rsyslog start
service postfix start
service dovecot start

tail -f /var/log/mail.log
```

---

## 19. ¿Por qué se actualizan las contraseñas aunque el usuario ya exista?

Como `/home` se monta sobre un volumen persistente, los usuarios pueden existir de ejecuciones anteriores.

Por eso el script no solo crea el usuario si no existe, sino que también actualiza siempre la contraseña:

```bash
echo "usuario1:user1mail2026" | chpasswd
echo "usuario2:user2mail2026" | chpasswd
```

Esto evita que el contenedor conserve contraseñas antiguas como `1234` después de un rebuild.

---

## 20. ¿Por qué se modifica la ruta default?

Docker usa su propio gateway en la red DMZ privada:

```text
192.168.100.254
```

Pero en la arquitectura del laboratorio el gateway legítimo es el firewall:

```text
192.168.100.1
```

Por eso el contenedor elimina la ruta default automática y agrega:

```bash
ip route del default || true
ip route add default via 192.168.100.1 dev eth0 || true
```

Ruta esperada:

```text
default via 192.168.100.1 dev eth0
192.168.100.0/24 dev eth0 proto kernel scope link src 192.168.100.40
```

Para verificar que el tráfico hacia el Mail Relay pasa por el firewall:

```bash
docker exec -it mail-server bash -c "ip route get 172.16.50.30"
```

Respuesta esperada:

```text
172.16.50.30 via 192.168.100.1 dev eth0 src 192.168.100.40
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

## 22. Explicación del Docker Compose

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
ip route del default
ip route add default via 192.168.100.1 dev eth0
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

## 23. Dependencias externas

Este componente requiere que exista la red Docker:

```text
firewall_dmz_priv_net
```

También requiere que el firewall esté conectado a las redes correspondientes:

| Zona | IP del firewall |
|---|---|
| DMZ pública | `172.16.50.1` |
| DMZ privada | `192.168.100.1` |
| LAN | `220.200.20.10` |
| WAN | `10.38.32.2` |

El servidor depende de que el firewall permita:

| Flujo | Puerto |
|---|---|
| Mail Relay -> Mail Server | TCP/25 |
| LAN -> Mail Server | TCP/143 |

Y que bloquee:

| Flujo | Estado esperado |
|---|---|
| LAN -> Mail Server TCP/25 | Bloqueado |
| WAN -> Mail Server TCP/25 | Bloqueado |
| WAN -> Mail Server TCP/143 | Bloqueado |

---

## 24. Construcción y ejecución

Desde la raíz del proyecto se levanta toda la infraestructura con:

```bash
./desplegar-todo.sh
```

Para detener la infraestructura:

```bash
./stop-lab.sh
```

Desde la carpeta `mail-server/` también puede levantarse individualmente con:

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
docker exec -it mail-server bash -c "tail -n 100 /var/log/mail.log"
```

---

## 25. Orden correcto de arranque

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

Si estas redes no existen, el Mail Server no puede iniciar.

---

## 26. Configuración automática de Thunderbird

Aunque Thunderbird se ejecuta en PC1 y PC2, este componente es el servidor IMAP que entrega los buzones.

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

## 27. Persistencia de Thunderbird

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

## 28. Pruebas de conectividad

### Ver rutas del contenedor

```bash
docker exec -it mail-server bash -c "ip route"
```

Se espera ver una ruta como:

```text
default via 192.168.100.1 dev eth0
```

También se puede verificar la ruta específica hacia el relay:

```bash
docker exec -it mail-server bash -c "ip route get 172.16.50.30"
```

Respuesta esperada:

```text
172.16.50.30 via 192.168.100.1 dev eth0 src 192.168.100.40
```

### Ver servicios

```bash
docker exec -it mail-server bash -c "service postfix status || true"
docker exec -it mail-server bash -c "service dovecot status || true"
```

### Ver usuarios

```bash
docker exec -it mail-server bash -c "id usuario1"
docker exec -it mail-server bash -c "id usuario2"
```

### Ver buzones

```bash
docker exec -it mail-server bash -c "ls -R /home/usuario1/Maildir"
docker exec -it mail-server bash -c "ls -R /home/usuario2/Maildir"
```

### Ver puertos

```bash
docker exec -it mail-server bash -c "ss -tlnp | grep -E ':25|:143'"
```

Resultado esperado:

```text
0.0.0.0:25
0.0.0.0:143
```

---

## 29. Pruebas de firewall relacionadas con Mail Server

### 29.1 Mail Relay hacia Mail Server por SMTP 25 debe funcionar

```bash
docker exec -it mail-relay bash -c "timeout 5 nc -vz 192.168.100.40 25"
```

Resultado esperado:

```text
succeeded
```

### 29.2 PCs hacia Mail Server por IMAP 143 debe funcionar

Desde PC1:

```bash
docker exec -it PC1 bash -c "timeout 5 nc -vz 192.168.100.40 143"
```

Desde PC2:

```bash
docker exec -it PC2 bash -c "timeout 5 nc -vz 192.168.100.40 143"
```

Resultado esperado:

```text
succeeded
```

### 29.3 PCs hacia Mail Server por SMTP 25 debe fallar

Desde PC1:

```bash
docker exec -it PC1 bash -c "timeout 5 nc -vz 192.168.100.40 25"
```

Desde PC2:

```bash
docker exec -it PC2 bash -c "timeout 5 nc -vz 192.168.100.40 25"
```

Resultado esperado:

```text
timeout / failed
```

Esta prueba demuestra que los PCs no pueden saltarse el Mail Relay.

### 29.4 WAN no debe alcanzar directamente al Mail Server por SMTP 25

Con el script WAN:

```bash
./tests/test-wan-mail.sh
```

Se valida que:

```text
WAN -> Mail Server:25
```

falla.

### 29.5 WAN no debe alcanzar directamente al Mail Server por IMAP 143

Con el script WAN:

```bash
./tests/test-wan-mail.sh
```

Se valida que:

```text
WAN -> Mail Server:143
```

falla.

---

## 30. Pruebas automatizadas

Las pruebas principales están en la carpeta `tests/`.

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

## 31. Prueba IMAP STARTTLS con openssl

La lectura segura por IMAP se valida con `openssl`.

Para `usuario1` desde PC1:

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

Para `usuario2` desde PC2:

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

Resultado esperado:

```text
a OK Logged in
b OK [READ-WRITE] Select completed
FETCH ...
```

---

## 32. Configuración manual de Thunderbird

Aunque Thunderbird queda preconfigurado automáticamente, esta es la configuración manual de referencia.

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

Si Thunderbird muestra advertencia de certificado, se acepta la excepción porque se usan certificados autofirmados de laboratorio.

---

## 33. Sobre certificados autofirmados

El Mail Server genera un certificado autofirmado para IMAP STARTTLS:

```text
/etc/dovecot/certs/mailserver.crt
/etc/dovecot/certs/mailserver.key
```

Esto permite cifrar la conexión IMAP en el puerto 143.

Durante las pruebas puede aparecer una advertencia como:

```text
self-signed certificate
certificate failed CA verification
```

Esto es esperado en un laboratorio. La conexión se cifra correctamente, pero el cliente no puede verificar el certificado contra una autoridad certificadora pública.

En producción se usarían certificados válidos emitidos por una CA confiable.

---

## 34. Prueba de entrega final desde LAN

Desde PC1 se envía un correo autenticado a `usuario2`:

```text
PC1 -> Mail Relay:587 STARTTLS + AUTH -> Mail Server:25 -> usuario2 Maildir
```

Desde PC2 se envía un correo autenticado a `usuario1`:

```text
PC2 -> Mail Relay:587 STARTTLS + AUTH -> Mail Server:25 -> usuario1 Maildir
```

Estos envíos deben pasar porque los usuarios se autentican en el Mail Relay y usan su remitente correcto.

---

## 35. Prueba de correo externo válido desde WAN

Desde el contenedor temporal de prueba WAN:

```text
WAN -> Mail Relay:25 -> Mail Server:25 -> usuario1 Maildir
```

Ejemplo permitido:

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

Este correo debe llegar al Mail Server porque es correo externo dirigido a un usuario interno.

---

## 36. Spoofing desde WAN debe bloquearse en el relay

Desde el contenedor temporal WAN:

```text
HELO atacante.com
MAIL FROM:<usuario1@empresa.local>
```

Debe ser rechazado por el Mail Relay.

El Mail Server no debe recibir este mensaje.

---

## 37. Open relay debe bloquearse en el relay

Desde el contenedor temporal WAN:

```text
HELO atacante.com
MAIL FROM:<atacante@externo.com>
RCPT TO:<victima@gmail.com>
```

Debe ser rechazado por el Mail Relay.

El Mail Server no debe recibir este mensaje.

---

## 38. Ver correos almacenados

Listar todos los correos:

```bash
docker exec -it mail-server bash -c "find /home/usuario1/Maildir -type f"
docker exec -it mail-server bash -c "find /home/usuario2/Maildir -type f"
```

Leer correos nuevos:

```bash
docker exec -it mail-server bash -c "cat /home/usuario1/Maildir/new/*"
docker exec -it mail-server bash -c "cat /home/usuario2/Maildir/new/*"
```

Contar correos:

```bash
docker exec -it mail-server bash -c "find /home/usuario1/Maildir -type f | wc -l"
docker exec -it mail-server bash -c "find /home/usuario2/Maildir -type f | wc -l"
```

Ver asuntos:

```bash
docker exec -it mail-server bash -c "grep -R '^Subject:' /home/usuario1/Maildir /home/usuario2/Maildir"
```

---

## 39. Prueba de persistencia

Esta prueba verifica que los correos no se pierden después de detener y volver a levantar el laboratorio.

Primero, enviar correos a `usuario1` y `usuario2`.

Luego verificar que existen:

```bash
docker exec -it mail-server bash -c "find /home/usuario1/Maildir -type f"
docker exec -it mail-server bash -c "find /home/usuario2/Maildir -type f"
```

Después detener el laboratorio:

```bash
./stop-lab.sh
```

Levantarlo de nuevo:

```bash
./desplegar-todo.sh
```

Verificar nuevamente:

```bash
docker exec -it mail-server bash -c "find /home/usuario1/Maildir -type f"
docker exec -it mail-server bash -c "find /home/usuario2/Maildir -type f"
```

Si los archivos siguen apareciendo, el volumen funciona correctamente.

No usar:

```bash
docker compose down -v
docker system prune --volumes
docker volume prune -f
```

porque estos comandos pueden eliminar el volumen y borrar los correos.

---

## 40. Script de prueba WAN

Para simular un host externo en la WAN se agregó el script:

```text
tests/test-wan-mail.sh
```

Este script crea un contenedor temporal conectado a la red `firewall_wan_net`, instala herramientas de red y agrega rutas hacia la DMZ pública y privada mediante el firewall.

Ejecución desde la raíz del proyecto:

```bash
./tests/test-wan-mail.sh
```

El contenedor temporal usa:

```text
Red WAN Docker: firewall_wan_net
IP esperada: 10.38.32.x
Firewall WAN: 10.38.32.2
```

Esto permite probar:

```text
WAN test container -> Firewall -> Mail Relay:25
WAN test container -X-> Mail Relay:587
WAN test container -X-> Mail Server:25
WAN test container -X-> Mail Server:143
```

---

## 41. Sobre ping, telnet, nc, openssl y swaks

En esta infraestructura puede ocurrir que `ping` falle aunque SMTP o IMAP funcionen.

Esto puede pasar porque `ping` usa ICMP, y el firewall puede bloquear ICMP mientras permite los puertos TCP necesarios.

Por eso las pruebas relevantes para correo son:

```bash
nc -vz 192.168.100.40 143
openssl s_client -starttls imap -connect 192.168.100.40:143
swaks --server 172.16.50.30 --port 587 --tls ...
```

Telnet ya no es la herramienta principal para probar IMAP porque no valida cómodamente STARTTLS.

`openssl s_client -starttls imap` es la herramienta principal para validar IMAP STARTTLS.

---

## 42. Troubleshooting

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

---

### Error: no se puede agregar ruta

Verificar que el compose tenga:

```yaml
cap_add:
  - NET_ADMIN
```

---

### No se reciben correos desde el relay

Revisar en el Mail Server:

```bash
docker exec -it mail-server bash -c "ip route"
docker exec -it mail-server bash -c "tail -n 100 /var/log/mail.log"
docker exec -it mail-server bash -c "service postfix status || true"
```

Revisar desde el relay:

```bash
docker exec -it mail-relay bash -c "timeout 5 nc -vz 192.168.100.40 25"
```

Si falla, revisar:

```text
Mail Server encendido
Postfix escuchando en 25
Firewall permitiendo Relay -> Server:25
Rutas de retorno hacia 172.16.50.0/24
```

---

### Dovecot no responde

Revisar servicio:

```bash
docker exec -it mail-server bash -c "service dovecot status || true"
```

Revisar puerto:

```bash
docker exec -it mail-server bash -c "ss -tlnp | grep 143"
```

Debe aparecer el puerto:

```text
143
```

---

### Usuario no puede iniciar sesión IMAP

Verificar usuario:

```bash
docker exec -it mail-server bash -c "id usuario1"
docker exec -it mail-server bash -c "id usuario2"
```

Verificar que la contraseña actual sea la nueva:

```bash
docker exec -it mail-server bash -c "echo 'usuario1:user1mail2026' | chpasswd"
docker exec -it mail-server bash -c "echo 'usuario2:user2mail2026' | chpasswd"
```

Probar con STARTTLS:

```bash
docker exec -it PC1 bash -c "openssl s_client -starttls imap -connect 192.168.100.40:143"
```

Luego:

```text
a login usuario1 user1mail2026
```

---

### El login IMAP falla por texto claro

Esto es esperado si se intenta usar Telnet directo.

La configuración final exige STARTTLS:

```conf
disable_plaintext_auth = yes
ssl = required
```

Por eso debe usarse:

```bash
openssl s_client -starttls imap -connect 192.168.100.40:143
```

o un cliente gráfico como Thunderbird configurado con:

```text
Seguridad de conexión: STARTTLS
```

---

### Thunderbird no puede leer correo

Revisar configuración de entrada:

```text
Servidor: 192.168.100.40
Puerto: 143
Seguridad: STARTTLS
Autenticación: contraseña normal
Usuario: usuario1 o usuario2
```

Revisar contraseña:

```text
usuario1 -> user1mail2026
usuario2 -> user2mail2026
```

Si `openssl s_client -starttls imap` funciona pero Thunderbird no, el problema está en la configuración de Thunderbird, en la excepción del certificado o en el caché IMAP local.

Para limpiar caché IMAP local de Thunderbird:

```bash
docker exec -it PC1 bash -c "pkill thunderbird || true"
docker exec -it PC1 bash -c "rm -rf /root/.thunderbird/*/ImapMail"
```

Luego abrir Thunderbird nuevamente.

---

### Thunderbird no envía correo

El envío no depende del Mail Server, sino del Mail Relay.

Revisar en Thunderbird:

```text
Servidor SMTP: 172.16.50.30
Puerto: 587
Seguridad: STARTTLS
Autenticación: contraseña normal
Usuario SMTP: usuario1@empresa.local o usuario2@empresa.local
```

También revisar que el remitente sea correcto:

```text
From: usuario1@empresa.local
From: usuario2@empresa.local
```

No debe quedar como:

```text
usuario@empresa.local
```

---

### Buzón vacío

Revisar si hay archivos en:

```bash
docker exec -it mail-server bash -c "find /home/usuario1/Maildir -type f"
docker exec -it mail-server bash -c "find /home/usuario2/Maildir -type f"
```

Revisar logs:

```bash
docker exec -it mail-server bash -c "tail -n 100 /var/log/mail.log"
```

---

### Los correos no persisten

Verificar que el volumen esté montado:

```bash
docker inspect mail-server | grep -A 30 Mounts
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
docker volume prune -f
docker system prune --volumes
```

porque eliminan volúmenes.

---

## 43. Comandos útiles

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
cd mail-server
docker compose down
docker compose up -d --build
```

Ver configuración activa de Postfix:

```bash
docker exec -it mail-server bash -c "postconf -n"
```

Ver configuración activa de Dovecot:

```bash
docker exec -it mail-server bash -c "doveconf -n"
```

Ver configuración TLS de Dovecot:

```bash
docker exec -it mail-server bash -c "doveconf -n | grep -E 'ssl|disable_plaintext|mail_location|auth_mechanisms'"
```

Ver cola de correo:

```bash
docker exec -it mail-server bash -c "mailq"
```

Ver procesos:

```bash
docker exec -it mail-server bash -c "ps aux"
```

Ver puertos abiertos:

```bash
docker exec -it mail-server bash -c "ss -tlnp"
```

Ver logs:

```bash
docker exec -it mail-server bash -c "tail -n 80 /var/log/mail.log"
```

Ver buzones:

```bash
docker exec -it mail-server bash -c "find /home/usuario1/Maildir -type f"
docker exec -it mail-server bash -c "find /home/usuario2/Maildir -type f"
```

---

## 44. Integración con el proyecto general

Este contenedor está diseñado para integrarse con el stack principal del proyecto de redes.

Requiere:

- Red Docker `firewall_dmz_priv_net`.
- Firewall en `192.168.100.1`.
- Mail Relay en `172.16.50.30`.
- Reglas de firewall para SMTP e IMAP.
- PCs con rutas hacia el firewall.
- Política restrictiva con permisos explícitos.
- Thunderbird persistente y preconfigurado automáticamente en PC1 y PC2.

No debe conectarse directamente a la DMZ pública, porque eso rompería la segmentación de red.

El despliegue global se realiza desde la raíz del proyecto:

```bash
./desplegar-todo.sh
```

La detención global se realiza con:

```bash
./stop-lab.sh
```

---

## 45. Estado validado

Durante las pruebas se confirmó:

```text
[OK] El contenedor mail-server levanta correctamente.
[OK] Postfix escucha en el puerto 25.
[OK] Dovecot escucha en el puerto 143.
[OK] Dovecot exige STARTTLS para IMAP.
[OK] El servidor tiene IP 192.168.100.40.
[OK] El servidor enruta hacia otras redes vía 192.168.100.1.
[OK] El servidor no usa gateway Docker .254.
[OK] El Mail Relay alcanza al Mail Server por SMTP 25.
[OK] PC1 puede leer correo mediante IMAP 143 con STARTTLS.
[OK] PC2 puede leer correo mediante IMAP 143 con STARTTLS.
[OK] PC1 no puede enviar directamente al Mail Server por SMTP 25.
[OK] PC2 no puede enviar directamente al Mail Server por SMTP 25.
[OK] La WAN no puede entregar directamente al Mail Server por SMTP 25.
[OK] La WAN no puede acceder directamente al Mail Server por IMAP 143.
[OK] Los correos enviados correctamente por SMTP 587 STARTTLS llegan al Mail Server.
[OK] Los correos externos válidos recibidos por WAN en el Mail Relay llegan al Mail Server.
[OK] Los intentos de spoofing desde WAN son bloqueados en el Mail Relay.
[OK] Los intentos de open relay desde WAN son bloqueados en el Mail Relay.
[OK] Los correos se guardan en /home/usuario/Maildir/new/.
[OK] Los correos persisten después de detener y volver a levantar el contenedor.
[OK] Los correos pueden consultarse desde los PCs mediante IMAP STARTTLS.
[OK] Thunderbird puede leer correos desde el Mail Server usando IMAP STARTTLS.
[OK] Thunderbird queda persistente en PC1 y PC2.
[OK] Thunderbird queda preconfigurado automáticamente para usuario1 y usuario2.
```

---

## 46. Resumen de seguridad del Mail Server

El Mail Server queda protegido en la DMZ privada. No autentica usuarios SMTP ni recibe tráfico SMTP directo desde LAN o WAN.

La política final es:

```text
Mail Relay -> Mail Server:25 permitido
PCs -> Mail Server:143 STARTTLS permitido
PCs -> Mail Server:25 bloqueado
WAN -> Mail Server:25 bloqueado
WAN -> Mail Server:143 bloqueado
```

El Mail Relay concentra la seguridad del envío y recepción:

```text
SMTP 587 STARTTLS + AUTH
anti-spoofing de usuarios internos
bloqueo de remitentes @empresa.local desde WAN
protección contra open relay
reenvío controlado hacia Mail Server
```

El Mail Server se encarga únicamente de recibir correo desde el relay, almacenar los mensajes en Maildir y permitir lectura mediante IMAP STARTTLS.
