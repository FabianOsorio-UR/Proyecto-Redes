# Modulo Proxy / Web Cache

## 1. Resumen ejecutivo

Este modulo despliega el contenedor `web-proxy`, ubicado en la red LAN del laboratorio con la IP fija `220.200.20.10`.

Dentro de la arquitectura del proyecto, el proxy funciona como punto intermedio entre las PCs de usuario y los servicios web publicados en las DMZ. Las PCs no deben salir directamente hacia los servidores web internos; su ruta por defecto apunta al proxy y el firewall solo permite ciertos cruces cuando el origen es `220.200.20.10`.

El proxy cumple tres funciones principales:

1. Recibir trafico web HTTP desde la LAN y reenviarlo al servidor web de la DMZ publica.
2. Actuar como gateway de las PCs de la LAN hacia redes fuera de la LAN.
3. Redirigir el acceso a `misarchivos.com` hacia el servidor de archivos Nextcloud en la DMZ privada.

### Ubicacion en el esquema de red

| Elemento | IP | Zona |
| --- | --- | --- |
| Proxy / Gateway LAN | `220.200.20.10` | LAN |
| Firewall LAN | `220.200.20.1` | LAN |
| Web Server | `172.16.50.10` | DMZ publica |
| File Server / Nextcloud | `192.168.100.30` | DMZ privada |
| Red LAN | `220.200.20.0/24` | LAN |

### Microservicios con los que se comunica

| Microservicio | IP | Relacion con el proxy |
| --- | --- | --- |
| PCs de usuario `PC1` y `PC2` | `220.200.20.20`, `220.200.20.30` | Usan el proxy como gateway para salir de la LAN. |
| Firewall `fw-ubuntu` | `220.200.20.1` | Recibe el trafico reenviado por el proxy y aplica las reglas `nftables`. |
| Web Server | `172.16.50.10` | Recibe las peticiones HTTP que Nginx reenvia desde el proxy. |
| File Server / Nextcloud | `192.168.100.30` | Recibe trafico HTTP/HTTPS cuando las PCs acceden a `misarchivos.com`. |
| DNS externo del laboratorio | `172.16.50.20` | Entrega a las PCs la IP del proxy para `misarchivos.com`. |

Flujo general:

```text
PC1 / PC2
  -> web-proxy: 220.200.20.10
  -> firewall: 220.200.20.1
  -> DMZ publica / DMZ privada / WAN
```

## 2. Parte tecnica

### Guia general de seteo

El proxy no tiene un `docker-compose.yml` propio. Se despliega desde el compose del firewall porque ambos forman parte de la infraestructura base de red.

Desde la carpeta `proxy`:

```bash
chmod +x deploy-proxy.sh
./deploy-proxy.sh
```

El script usa el archivo:

```text
../firewall/docker-compose.yml
```

y ejecuta:

```bash
docker-compose -f ../firewall/docker-compose.yml up -d --build proxy
```

Para el despliegue completo del entorno se debe usar el script principal desde la raiz del proyecto:

```bash
./desplegar-todo.sh
```

### Descripcion de archivos

| Archivo | Funcion |
| --- | --- |
| `Dockerfile` | Construye la imagen basada en `nginx:alpine` e instala `iproute2` e `iptables`. |
| `default.conf` | Configuracion de Nginx para hacer reverse proxy HTTP hacia el Web Server. |
| `entrypoint.sh` | Configura rutas, forwarding y reglas NAT antes de iniciar Nginx. |
| `deploy-proxy.sh` | Reconstruye y levanta solo el servicio `proxy` usando el compose del firewall. |

El servicio se define en [`../firewall/docker-compose.yml`](../firewall/docker-compose.yml), no en un compose propio de esta carpeta. Alli se conecta a la red `lan_net` con la IP fija `220.200.20.10` y depende del contenedor `fw-ubuntu`.

### Configuracion de Nginx

El archivo [`default.conf`](default.conf) define un servidor Nginx escuchando en el puerto `80`.

Toda peticion HTTP recibida por Nginx se reenvia a:

```text
http://172.16.50.10:80
```

Ese destino corresponde al Web Server en la DMZ publica. Ademas, Nginx conserva cabeceras utiles para trazabilidad:

- `Host`
- `X-Real-IP`
- `X-Forwarded-For`
- `X-Forwarded-Proto`

Los logs quedan dentro del contenedor en:

```text
/var/log/nginx/proxy_access.log
/var/log/nginx/proxy_error.log
```

### Configuracion de red del entrypoint

Antes de arrancar Nginx, [`entrypoint.sh`](entrypoint.sh) prepara el comportamiento de red del contenedor.

### 1. Detecta la interfaz LAN

Busca la interfaz que tenga una IP del segmento `220.200.20.0/24`:

```sh
LAN_IF="$(ip -o -4 addr show | awk '/220\.200\.20\./ {print $2; exit}')"
```

Con esa interfaz encontrada, reemplaza la ruta por defecto para que el proxy salga por el firewall:

```text
default via 220.200.20.1
```

### 2. Activa forwarding IPv4

El contenedor habilita `net.ipv4.ip_forward=1` para poder reenviar trafico entre las PCs y el firewall.

Esto es necesario porque las PCs usan el proxy como gateway.

### 3. Evita SNAT para trafico privado directo

Existe una regla `RETURN` para trafico desde la LAN hacia `192.168.100.0/24` antes de aplicar reglas generales de SNAT. La intencion es evitar alterar trafico privado que debe conservar la IP real del cliente, especialmente hacia servicios internos como LDAP o correo.

### 4. Redirige `misarchivos.com` hacia Nextcloud

En el DNS usado por las PCs, `misarchivos.com`, `www.misarchivos.com` y `files.misarchivos.com` resuelven a:

```text
220.200.20.10
```

Es decir, las PCs llegan primero al proxy. Luego el proxy aplica DNAT para los puertos `80` y `443`:

```text
220.200.20.10:80  -> 192.168.100.30:80
220.200.20.10:443 -> 192.168.100.30:443
```

Tambien aplica SNAT hacia `192.168.100.30` usando como origen `220.200.20.10`, para que el retorno del File Server vuelva correctamente por el proxy.

La terminacion TLS de Nextcloud no ocurre en este proxy; se conserva en el File Server / Nextcloud.

### 5. SNAT general para trafico no LAN

El proxy aplica SNAT al trafico originado en `220.200.20.0/24` que sale hacia redes distintas de la LAN:

```text
origen LAN -> origen traducido a 220.200.20.10
```

Esto hace que, desde la perspectiva del firewall, las conexiones web salgan desde el proxy. Esa decision encaja con las reglas `nftables`, que permiten trafico especifico desde `220.200.20.10` hacia la DMZ publica, la DMZ privada y la WAN.

### Consideraciones de seguridad: valores por defecto y cambios aplicados

| Componente | Por defecto | Cambio aplicado | Motivo de seguridad |
| --- | --- | --- | --- |
| Imagen base | `nginx:alpine` solo sirve contenido/proxy HTTP. | Se agregan `iproute2` e `iptables` en el `Dockerfile`. | Permite controlar rutas y NAT dentro del contenedor sin usar una imagen grande. |
| Ruta por defecto de Docker | Docker asigna gateway de su bridge. | `entrypoint.sh` cambia la ruta por defecto a `220.200.20.1`. | Fuerza que la salida del proxy pase por el firewall y no por rutas implicitas de Docker. |
| Reenvio IP | Normalmente un contenedor no reenvia trafico como router. | Se habilita `net.ipv4.ip_forward=1`. | Necesario para que las PCs usen el proxy como gateway controlado. |
| Acceso directo de PCs a DMZ | Sin controles, una PC podria intentar llegar directamente a servicios internos. | PCs usan `220.200.20.10` como gateway y firewall solo permite flujos especificos desde el proxy. | Reduce exposicion lateral y centraliza el trafico web. |
| Acceso a Nextcloud | `misarchivos.com` podria apuntar directo al File Server. | DNS externo resuelve `misarchivos.com` al proxy y el proxy hace DNAT a `192.168.100.30`. | Oculta el File Server a las PCs y conserva el control de paso por proxy/firewall. |
| HTTPS de Nextcloud | El proxy podria terminar TLS. | El proxy solo hace DNAT; TLS termina en el File Server. | Evita exponer llaves/certificados de Nextcloud en el proxy y mantiene cifrado hasta el servicio final. |
| Logs | Nginx puede registrar en rutas por defecto. | Se definen `proxy_access.log` y `proxy_error.log`. | Facilita auditoria y diagnostico del trafico web que pasa por el modulo. |

## 3. Refuerzos especificos de seguridad

Esta seccion relaciona los controles del proxy con referencias conocidas de ciberseguridad.

| Referencia | Riesgo cubierto | Archivo donde se implementa | Como se refuerza el servicio |
| --- | --- | --- | --- |
| OWASP Top 10 - A01 Broken Access Control | Acceso directo de clientes LAN a servicios internos. | `entrypoint.sh`, `../firewall/nftables.conf` | Las PCs enrutan por el proxy y el firewall solo acepta cruces hacia DMZ cuando el origen es `220.200.20.10`. |
| OWASP Top 10 - A05 Security Misconfiguration | Rutas o gateways por defecto de Docker que permitan salidas no controladas. | `entrypoint.sh`, `../firewall/docker-compose.yml` | El proxy fuerza su default route por `220.200.20.1` y usa IP fija en `lan_net`. |
| OWASP Top 10 - A09 Security Logging and Monitoring Failures | Falta de trazabilidad sobre solicitudes web. | `default.conf` | Nginx escribe logs separados de acceso y error para revisar comportamiento del proxy. |
| MITRE ATT&CK - Network Service Discovery `T1046` | Enumeracion de servicios internos desde una PC comprometida. | `../firewall/nftables.conf`, `entrypoint.sh` | Las PCs no deberian alcanzar libremente DMZ publica/privada; el paso relevante se concentra en proxy + reglas del firewall. |
| MITRE ATT&CK - Proxy `T1090` usado de forma abusiva | Uso del proxy para evadir controles. | `../firewall/nftables.conf` | El firewall limita los destinos y puertos permitidos desde el proxy, evitando que sea un tunel abierto. |

Controles concretos aplicados:

- `Dockerfile`: usa `nginx:alpine`, una base reducida, y solo instala paquetes necesarios para rutas y NAT.
- `entrypoint.sh`: detecta dinamicamente la interfaz LAN, configura la ruta por defecto al firewall, habilita forwarding y crea reglas `DNAT/SNAT` especificas.
- `default.conf`: conserva cabeceras `X-Forwarded-*` y registra logs para auditoria.
- `../firewall/docker-compose.yml`: asigna IP fija `220.200.20.10` al servicio `proxy`.
- `../firewall/nftables.conf`: permite trafico hacia Web Server y File Server solo desde el proxy, bajo politica general de `drop`.

## 4. Comportamiento esperado

El comportamiento esperado del modulo es el siguiente:

- El contenedor `web-proxy` debe estar activo y tener la IP `220.200.20.10`.
- El proxy debe tener ruta por defecto hacia el firewall LAN `220.200.20.1`.
- `PC1` y `PC2` deben usar `220.200.20.10` como gateway.
- Las PCs deben poder hacer ping al proxy.
- Las PCs no deberian tener salida directa a servidores de DMZ saltandose el proxy.
- Las PCs deberian hacer ping unicamente al proxy dentro del camino de salida controlado; el firewall decide que otros ICMP permite o bloquea.
- Las peticiones HTTP al proxy deben llegar al Web Server `172.16.50.10`.
- `misarchivos.com` debe resolver en las PCs hacia `220.200.20.10`.
- El proxy debe redirigir `misarchivos.com:80/443` hacia `192.168.100.30:80/443`.
- El firewall debe permitir trafico del proxy hacia Web Server y File Server, pero bloquear intentos no autorizados por la politica `drop`.

## 5. Evidencias y capturas sugeridas

Para el plus de capturas, se recomienda abrir una terminal con toda la red desplegada y tomar capturas de estos comandos.

### Servicio activo

```bash
docker ps --filter "name=web-proxy"
```

Evidencia esperada: el contenedor `web-proxy` aparece en estado `Up`.

### IP del proxy y ruta hacia el firewall

```bash
docker exec web-proxy ip -o -4 addr show
docker exec web-proxy ip route
```

Evidencia esperada:

```text
inet 220.200.20.10/24
default via 220.200.20.1
```

### Conexion proxy -> firewall

```bash
docker exec web-proxy ping -c 3 220.200.20.1
```

Evidencia esperada: respuestas ICMP desde el firewall LAN.

### PCs hacen ping al proxy

```bash
docker exec PC1 ping -c 3 220.200.20.10
docker exec PC2 ping -c 3 220.200.20.10
```

Evidencia esperada: `PC1` y `PC2` reciben respuesta del proxy.

### PCs usando el proxy como gateway

```bash
docker exec PC1 ip route
docker exec PC2 ip route
```

Evidencia esperada:

```text
default via 220.200.20.10
```

### Validacion de NAT/DNAT

```bash
docker exec web-proxy iptables -t nat -S
```

Evidencia esperada:

```text
DNAT --to-destination 192.168.100.30:80
DNAT --to-destination 192.168.100.30:443
SNAT --to-source 220.200.20.10
```

### Prueba automatizada de conectividad

```bash
./unit-tests.sh/test-connectivity.sh
```

Evidencia esperada: pruebas exitosas para `web-proxy`, rutas de PCs, `ip_forward`, SNAT/DNAT y reglas del firewall.

## Relacion con el firewall

El firewall `fw-ubuntu` es quien controla el paso entre zonas. El proxy no reemplaza al firewall; solo concentra el trafico web de las PCs.

En las reglas de `nftables` del firewall se permite, entre otros flujos:

| Flujo | Proposito |
| --- | --- |
| Proxy -> Web Server `172.16.50.10` puertos `80/443` | Acceso al servidor web en DMZ publica. |
| Proxy -> File Server `192.168.100.30` puertos `80/443` | Acceso a Nextcloud en DMZ privada. |
| Proxy -> WAN puertos `80/443` | Salida web controlada. |
| Proxy -> WAN puerto `53/udp` | Resolucion DNS externa si se requiere. |

Los intentos que no coincidan con reglas permitidas se bloquean por la politica `drop` del firewall.

## Comandos utiles

Verificar que el contenedor este activo:

```bash
docker ps --filter "name=web-proxy"
```

Ver rutas dentro del proxy:

```bash
docker exec web-proxy ip route
```

Ver reglas NAT configuradas por el entrypoint:

```bash
docker exec web-proxy iptables -t nat -S
```

Probar que Nginx este escuchando:

```bash
docker exec web-proxy nginx -t
```

Probar conectividad desde el proxy hacia el Web Server:

```bash
docker exec web-proxy wget -S --spider -T 8 http://172.16.50.10
```

Probar DNAT de `misarchivos.com` desde una PC del laboratorio:

```bash
curl -kI https://misarchivos.com
```

## Pruebas automatizadas relacionadas

El script [`../unit-tests.sh/test-connectivity.sh`](../unit-tests.sh/test-connectivity.sh) valida varios puntos del modulo:

- El contenedor `web-proxy` existe y tiene la IP `220.200.20.10`.
- La ruta por defecto del proxy apunta a `220.200.20.1`.
- `ip_forward` esta activo.
- Existen reglas SNAT en el proxy.
- El proxy hace DNAT de HTTPS hacia `192.168.100.30:443`.
- Las PCs usan `220.200.20.10` como gateway.
- El firewall permite los flujos del proxy hacia Web Server y File Server.

Para ejecutarlo desde la raiz del proyecto:

```bash
./unit-tests.sh/test-connectivity.sh
```

## Consideraciones

- El proxy esta conectado solo a la LAN; para llegar a otras zonas depende del firewall.
- Las PCs deben tener como gateway `220.200.20.10`.
- El acceso a `misarchivos.com` desde PCs depende de que el DNS externo del laboratorio resuelva ese dominio hacia `220.200.20.10`.
- El Web Server de la DMZ publica sigue siendo `172.16.50.10`; Nginx solo reenvia las solicitudes HTTP hacia el.
- Para HTTPS de Nextcloud, el proxy hace DNAT y no termina TLS.
