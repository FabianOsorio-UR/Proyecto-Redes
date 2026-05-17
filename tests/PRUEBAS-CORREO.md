
# Pruebas de validación de la infraestructura de correo

Este documento resume las pruebas realizadas para validar el funcionamiento del sistema de correo implementado en la infraestructura Docker del proyecto.

La arquitectura final contempla un Mail Relay ubicado en la DMZ pública y un Mail Server ubicado en la DMZ privada. Los usuarios internos envían correo mediante SMTP autenticado en el puerto 587 del relay, mientras que los correos externos desde WAN ingresan por SMTP 25 al relay. El Mail Server interno solo recibe correos desde el Mail Relay y permite lectura de buzones mediante IMAP 143 desde la LAN.

---

## 1. Topología validada

```text
LAN:          220.200.20.0/24
PC1:          220.200.20.20
PC2:          220.200.20.30

DMZ Pública:  172.16.50.0/24
Mail Relay:   172.16.50.30

DMZ Privada:  192.168.100.0/24
Mail Server:  192.168.100.40

WAN:          10.38.32.0/24
Firewall WAN: 10.38.32.2
```

Flujos permitidos:

```text
PC1 / PC2 -> Mail Relay:587
WAN -> Mail Relay:25
Mail Relay -> Mail Server:25
PC1 / PC2 -> Mail Server:143
```

Flujos bloqueados:

```text
PC1 / PC2 -> Mail Relay:25
PC1 / PC2 -> Mail Server:25
WAN -> Mail Server:25
WAN -> Mail Server:143
WAN -> Mail Relay:587
```

---

## 2. Reglas de firewall validadas

En `firewall/nftables.conf.template` se agregaron reglas específicas para permitir únicamente los flujos necesarios de correo:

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

Se validó que no exista una regla activa que permita:

```nft
ip saddr $LAN_NET ip daddr $MAIL_RELAY tcp dport 25 accept
```

Esto obliga a los usuarios internos a enviar correo únicamente por SMTP autenticado en el puerto 587.

---

## 3. Prueba de despliegue general

Desde la raíz del proyecto:

```bash
cd /home/samuel/redes/Proyecto-Redes

./detener-lab.sh
./desplegartodo.sh
docker ps
```

Resultado esperado:

```text
fw-ubuntu
mail-relay
mail-server
PC1
PC2
```

Esta prueba confirma que los componentes principales de la infraestructura levantan correctamente desde los scripts globales del proyecto.

---

## 4. Verificación de reglas cargadas en el firewall

Comando:

```bash
docker exec -it fw-ubuntu nft list ruleset | grep -E "172.16.50.30|192.168.100.40|dport 587|dport 25|dport 143"
```

Resultado esperado:

```text
ip saddr 220.200.20.0/24 ip daddr 172.16.50.30 tcp dport 587 accept
ip saddr 10.38.32.0/24 ip daddr 172.16.50.30 tcp dport 25 accept
ip saddr 172.16.50.30 ip daddr 192.168.100.40 tcp dport 25 accept
ip saddr 220.200.20.0/24 ip daddr 192.168.100.40 tcp dport 143 accept
```

Esta prueba confirma que las reglas persistentes de correo fueron cargadas correctamente por el firewall.

---

## 5. Verificación del Mail Relay

### 5.1 Verificar puertos activos

```bash
docker exec -it mail-relay bash -c "ss -tlnp | grep -E ':25|:587'"
```

Resultado esperado:

```text
0.0.0.0:25
0.0.0.0:587
```

El puerto `25/TCP` se usa para recepción SMTP desde WAN y comunicación entre servidores.  
El puerto `587/TCP` se usa para SMTP Submission autenticado desde la LAN.

---

### 5.2 Verificar configuración activa de Postfix

```bash
docker exec -it mail-relay bash -c "postconf -n | grep -E 'mynetworks|smtpd_sender|smtpd_recipient|smtpd_relay|delay|transport'"
```

Resultado esperado:

```text
mynetworks = 127.0.0.0/8
smtpd_delay_reject = no
smtpd_recipient_restrictions = reject_unauth_destination
smtpd_relay_restrictions = permit_sasl_authenticated, reject_unauth_destination
smtpd_sender_restrictions = check_sender_access regexp:/etc/postfix/reject_internal_senders.regexp,reject_non_fqdn_sender,reject_unknown_sender_domain
transport_maps = hash:/etc/postfix/transport
```

---

### 5.3 Verificar configuración específica del puerto 587

```bash
docker exec -it mail-relay bash -c "postconf -P | grep -E 'submission/inet/smtpd_sasl|submission/inet/smtpd_sender|submission/inet/smtpd_recipient|submission/inet/smtpd_delay'"
```

Resultado esperado:

```text
submission/inet/smtpd_sasl_auth_enable=yes
submission/inet/smtpd_sender_login_maps=hash:/etc/postfix/sender_login_maps
submission/inet/smtpd_sender_restrictions=reject_sender_login_mismatch
submission/inet/smtpd_recipient_restrictions=permit_sasl_authenticated,reject
submission/inet/smtpd_delay_reject=no
```

---

### 5.4 Verificar usuarios SASL

```bash
docker exec -it mail-relay bash -c "sasldblistusers2"
```

Resultado esperado:

```text
usuario1@empresa.local: userPassword
usuario2@empresa.local: userPassword
```

---

### 5.5 Verificar mapas de Postfix

```bash
docker exec -it mail-relay bash -c "cat /etc/postfix/sender_login_maps"
```

Resultado esperado:

```text
usuario1@empresa.local usuario1@empresa.local
usuario2@empresa.local usuario2@empresa.local
```

```bash
docker exec -it mail-relay bash -c "cat /etc/postfix/reject_internal_senders.regexp"
```

Resultado esperado:

```text
/^.*@empresa\.local$/ REJECT No se aceptan remitentes internos por SMTP 25 sin autenticacion
```

```bash
docker exec -it mail-relay bash -c "cat /etc/postfix/transport"
```

Resultado esperado:

```text
empresa.local smtp:[192.168.100.40]:25
```

---

## 6. Verificación del Mail Server

### 6.1 Verificar puertos activos

```bash
docker exec -it mail-server bash -c "ss -tlnp | grep -E ':25|:143'"
```

Resultado esperado:

```text
0.0.0.0:25
0.0.0.0:143
```

El puerto `25/TCP` recibe correo desde el Mail Relay.  
El puerto `143/TCP` permite lectura IMAP desde los PCs de la LAN.

---

### 6.2 Verificar usuarios locales

```bash
docker exec -it mail-server bash -c "id usuario1 && id usuario2"
```

Resultado esperado:

```text
uid=...
uid=...
```

---

### 6.3 Verificar buzones Maildir

```bash
docker exec -it mail-server bash -c "ls -R /home/usuario1/Maildir | head"
docker exec -it mail-server bash -c "ls -R /home/usuario2/Maildir | head"
```

Resultado esperado:

```text
cur
new
tmp
```

---

## 7. Pruebas de conectividad permitida

### 7.1 LAN hacia Mail Relay por 587

```bash
docker exec -it PC1 bash -c "timeout 5 nc -vz 172.16.50.30 587"
docker exec -it PC2 bash -c "timeout 5 nc -vz 172.16.50.30 587"
```

Resultado esperado:

```text
succeeded
```

Esta prueba confirma que los PCs internos pueden acceder al servicio SMTP Submission autenticado.

---

### 7.2 Mail Relay hacia Mail Server por 25

```bash
docker exec -it mail-relay bash -c "timeout 5 bash -c '</dev/tcp/192.168.100.40/25' && echo OK || echo FAIL"
```

Resultado esperado:

```text
OK
```

Esta prueba confirma que el relay puede entregar correo al servidor interno.

---

### 7.3 LAN hacia Mail Server por IMAP 143

```bash
docker exec -it PC1 bash -c "timeout 5 nc -vz 192.168.100.40 143"
docker exec -it PC2 bash -c "timeout 5 nc -vz 192.168.100.40 143"
```

Resultado esperado:

```text
succeeded
```

Esta prueba confirma que los usuarios internos pueden leer sus buzones mediante IMAP.

---

## 8. Pruebas de conectividad bloqueada

### 8.1 LAN hacia Mail Relay por 25

```bash
docker exec -it PC1 bash -c "timeout 5 nc -vz 172.16.50.30 25"
docker exec -it PC2 bash -c "timeout 5 nc -vz 172.16.50.30 25"
```

Resultado esperado:

```text
timeout / failed
```

Esta prueba confirma que los usuarios internos no pueden usar SMTP 25 sin autenticación.

---

### 8.2 LAN hacia Mail Server por 25

```bash
docker exec -it PC1 bash -c "timeout 5 nc -vz 192.168.100.40 25"
docker exec -it PC2 bash -c "timeout 5 nc -vz 192.168.100.40 25"
```

Resultado esperado:

```text
timeout / failed
```

Esta prueba confirma que los PCs no pueden saltarse el Mail Relay.

---

## 9. Pruebas SMTP AUTH 587 desde LAN

Valores Base64 usados para `AUTH LOGIN`:

```text
usuario1@empresa.local = dXN1YXJpbzFAZW1wcmVzYS5sb2NhbA==
usuario2@empresa.local = dXN1YXJpbzJAZW1wcmVzYS5sb2NhbA==
1234                   = MTIzNA==
```

---

### 9.1 Envío válido: usuario1 envía como usuario1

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
Subject: PRUEBA OK PC1 usuario1 587

Correo valido desde PC1 autenticado como usuario1.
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

### 9.2 Bloqueo de spoofing: usuario1 intenta enviar como usuario2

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
MAIL FROM:<usuario2@empresa.local>
```

Resultado esperado:

```text
553 5.7.1 Sender address rejected
```

Esta prueba confirma que `usuario1@empresa.local` no puede suplantar a `usuario2@empresa.local`.

---

### 9.3 Envío válido: usuario2 envía como usuario2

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
Subject: PRUEBA OK PC2 usuario2 587

Correo valido desde PC2 autenticado como usuario2.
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

### 9.4 Bloqueo de spoofing: usuario2 intenta enviar como usuario1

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
MAIL FROM:<usuario1@empresa.local>
```

Resultado esperado:

```text
553 5.7.1 Sender address rejected
```

Esta prueba confirma que `usuario2@empresa.local` no puede suplantar a `usuario1@empresa.local`.

---

## 10. Pruebas WAN con contenedor temporal

Para simular un host externo en WAN se utiliza el script:

```bash
./tests/test-wan-mail.sh
```

Este script crea un contenedor temporal conectado a `firewall_wan_net`, instala herramientas de red y agrega la ruta hacia la DMZ pública mediante el firewall.

Dentro del contenedor `wan-test`, verificar:

```bash
ip a
ip route
```

Resultado esperado:

```text
IP en 10.38.32.0/24
Ruta 172.16.50.0/24 via 10.38.32.2
```

---

### 10.1 WAN hacia Mail Relay por 25

Dentro de `wan-test`:

```bash
nc -vz 172.16.50.30 25
```

Resultado esperado:

```text
succeeded
```

Esta prueba confirma que la WAN puede entregar correo entrante al Mail Relay.

---

### 10.2 WAN hacia Mail Relay por 587

Dentro de `wan-test`:

```bash
nc -vz 172.16.50.30 587
```

Resultado esperado:

```text
timeout / failed
```

Esta prueba confirma que el puerto 587 solo está disponible desde la LAN.

---

### 10.3 WAN hacia Mail Server por 25

Dentro de `wan-test`:

```bash
nc -vz 192.168.100.40 25
```

Resultado esperado:

```text
timeout / failed
```

Esta prueba confirma que la WAN no puede entregar correo directamente al Mail Server.

---

### 10.4 WAN hacia Mail Server por 143

Dentro de `wan-test`:

```bash
nc -vz 192.168.100.40 143
```

Resultado esperado:

```text
timeout / failed
```

Esta prueba confirma que la WAN no puede leer buzones internos.

---

## 11. Pruebas SMTP WAN por puerto 25

### 11.1 Correo externo válido hacia usuario interno

Dentro de `wan-test`:

```bash
telnet 172.16.50.30 25
```

Comandos SMTP:

```text
HELO externo.com
MAIL FROM:<alguien@externo.com>
RCPT TO:<usuario1@empresa.local>
DATA
Subject: PRUEBA OK WAN externa

Correo externo valido hacia usuario1.
.
QUIT
```

Resultado esperado:

```text
250 2.1.0 Ok
250 2.1.5 Ok
250 2.0.0 Ok: queued as ...
```

Esta prueba confirma que un correo externo legítimo hacia un usuario interno puede ingresar por el relay.

---

### 11.2 Bloqueo de spoofing WAN: externo intenta ser usuario1

Dentro de `wan-test`:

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

Esta prueba confirma que un host de WAN no puede fingir ser `usuario1@empresa.local`.

---

### 11.3 Bloqueo de spoofing WAN: externo intenta ser usuario2

Dentro de `wan-test`:

```bash
telnet 172.16.50.30 25
```

Comandos SMTP:

```text
HELO atacante.com
MAIL FROM:<usuario2@empresa.local>
```

Resultado esperado:

```text
554/553 No se aceptan remitentes internos por SMTP 25 sin autenticacion
```

Esta prueba confirma que un host de WAN no puede fingir ser `usuario2@empresa.local`.

---

### 11.4 Bloqueo de open relay

Dentro de `wan-test`:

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

Esta prueba confirma que el Mail Relay no puede ser usado para reenviar correos arbitrarios hacia dominios externos.

---

## 12. Verificación de cola y logs del Mail Relay

### 12.1 Verificar cola

```bash
docker exec -it mail-relay postqueue -p
```

Resultado esperado:

```text
Mail queue is empty
```

Si hay mensajes en cola:

```bash
docker exec -it mail-relay postqueue -f
docker exec -it mail-relay postqueue -p
```

---

### 12.2 Verificar logs del relay

```bash
docker exec -it mail-relay bash -c "tail -n 150 /var/log/mail.log"
```

Para envíos correctos se espera encontrar:

```text
status=sent
sasl_username=usuario1@empresa.local
sasl_username=usuario2@empresa.local
```

Para eventos bloqueados se espera encontrar:

```text
Sender address rejected
No se aceptan remitentes internos
Relay access denied
```

---

## 13. Verificación de logs del Mail Server

```bash
docker exec -it mail-server bash -c "tail -n 150 /var/log/mail.log"
```

Para entregas correctas se espera encontrar:

```text
to=<usuario1@empresa.local>
to=<usuario2@empresa.local>
status=sent
```

---

## 14. Lectura de correos por IMAP

### 14.1 Leer buzón de usuario1 desde PC1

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

Se espera encontrar asuntos como:

```text
PRUEBA OK PC2 usuario2 587
PRUEBA OK WAN externa
```

---

### 14.2 Leer buzón de usuario2 desde PC2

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

Se espera encontrar asuntos como:

```text
PRUEBA OK PC1 usuario1 587
```

---

## 15. Verificación directa en Maildir

Contar correos almacenados:

```bash
docker exec -it mail-server bash -c "find /home/usuario1/Maildir -type f | wc -l"
docker exec -it mail-server bash -c "find /home/usuario2/Maildir -type f | wc -l"
```

Ver asuntos almacenados:

```bash
docker exec -it mail-server bash -c "grep -R '^Subject:' /home/usuario1/Maildir /home/usuario2/Maildir"
```

Esta prueba permite confirmar que los mensajes aceptados realmente fueron almacenados en los buzones del Mail Server.

---

## 16. Prueba de persistencia

Bajar y subir la infraestructura completa:

```bash
./detener-lab.sh
./desplegartodo.sh
```

Verificar que los correos siguen almacenados:

```bash
docker exec -it mail-server bash -c "find /home/usuario1/Maildir -type f | wc -l"
docker exec -it mail-server bash -c "find /home/usuario2/Maildir -type f | wc -l"
```

Verificar que la configuración del relay sigue activa:

```bash
docker exec -it mail-relay bash -c "sasldblistusers2"
docker exec -it mail-relay bash -c "postconf -n | grep -E 'mynetworks|smtpd_sender|smtpd_recipient|smtpd_relay|delay'"
docker exec -it mail-relay bash -c "postconf -P | grep -E 'submission/inet/smtpd_sasl|submission/inet/smtpd_sender|submission/inet/smtpd_recipient|submission/inet/smtpd_delay'"
```

Esta prueba confirma que la configuración fue integrada de forma persistente en los archivos del proyecto y no solo aplicada manualmente dentro del contenedor.

---

## 17. Resultado final esperado

Al completar las pruebas, la infraestructura debe cumplir:

```text
[OK] Firewall carga reglas de correo.
[OK] Mail Relay escucha en 25 y 587.
[OK] Mail Server escucha en 25 y 143.
[OK] PC1 y PC2 alcanzan el Mail Relay por 587.
[OK] PC1 y PC2 no alcanzan el Mail Relay por 25.
[OK] Mail Relay alcanza el Mail Server por 25.
[OK] PC1 y PC2 alcanzan el Mail Server por 143.
[OK] PC1 y PC2 no alcanzan el Mail Server por 25.
[OK] usuario1 se autentica por 587.
[OK] usuario2 se autentica por 587.
[OK] usuario1 puede enviar como usuario1.
[OK] usuario2 puede enviar como usuario2.
[OK] usuario1 no puede enviar como usuario2.
[OK] usuario2 no puede enviar como usuario1.
[OK] WAN alcanza el Mail Relay por 25.
[OK] WAN no alcanza el Mail Relay por 587.
[OK] WAN no alcanza el Mail Server por 25.
[OK] WAN no alcanza el Mail Server por 143.
[OK] WAN puede enviar correo externo hacia usuario interno.
[OK] WAN no puede usar MAIL FROM @empresa.local.
[OK] WAN no puede usar el relay como open relay.
[OK] Correos válidos llegan al Mail Server.
[OK] Correos se leen por IMAP.
[OK] Correos persisten tras reiniciar.
```
