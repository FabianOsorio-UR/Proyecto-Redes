# Servidor Web Apache en Docker para DMZ Pública

Este proyecto despliega un servidor Apache en Docker conectado a la DMZ pública del firewall.
El contenedor usa la IP fija `172.16.50.10` en la red `firewall_dmz_pub_net` y sirve contenido HTTPS seguro.
Este documento describe el despliegue del servidor web como parte de la arquitectura del firewall, sin reproducir la configuración completa del firewall.

## Descripción general

- Contenedor: `apache`
- IP fija en Docker: `172.16.50.10`
- Red externa: `firewall_dmz_pub_net`
- Host de Apache: `ServerName 172.16.50.10`
- Puerto expuesto: `443`

> Importante: la red Docker `firewall_dmz_pub_net` debe crearse desde la carpeta `firewall/` antes de levantar este servicio.

## Descripción de los Archivos

Esta carpeta contiene todo lo necesario para desplegar un servidor Apache HTTPS dentro de la DMZ pública.

- `docker-compose.yml`: define el servicio `apache`, la red externa `firewall_dmz_pub_net`, la IP estática y los volúmenes montados.
- `httpd.conf`: configuración principal de Apache para habilitar SSL, el servidor y los módulos necesarios.
- `conf.d/`: configuraciones adicionales de Apache como hosts virtuales y ajustes específicos del servicio.
- `html/main/index.html`: página web estática servida por Apache.
- `certs/`: almacena los certificados TLS `server.crt` y `server.key` generados por `mkcert`.
- `setup.sh`: script de instalación y despliegue que crea certificados, limpia contenedores previos y levanta el servicio.

## Descripción del contenedor

El servicio `apache` se ejecuta dentro de un contenedor Docker a partir de la imagen `httpd:2.4.64`.
Sus responsabilidades son:

- servir el contenido estático de `html/` en HTTPS
- usar la configuración personalizada de `httpd.conf` y `conf.d/`
- cargar certificados TLS desde `certs/`
- exponerse solo en la red de DMZ pública y no en la red Docker por defecto

Este contenedor no maneja ningún servicio de firewall: su tráfico hacia/desde Internet se controla desde el contenedor del firewall y la red externa `firewall_dmz_pub_net`.

## Inserción en la arquitectura

La carpeta `web server` define únicamente el servicio Apache y su conexión a la DMZ pública.

- Apache se despliega en la red Docker externa `firewall_dmz_pub_net`
- El contenedor recibe la dirección IP estática `172.16.50.10`
- La configuración de firewall no está incluida en este documento; solo se describe el servidor web y su despliegue

## Comandos de acceso rápido

Entrar a la terminal del contenedor Apache:

```bash
docker exec -it apache /bin/bash
```

Ver el estado del contenedor:

```bash
docker compose ps
```

Verificar la conectividad HTTPS desde el host:

```bash
curl -I https://172.16.50.10
```

## Configuración clave

El servicio Apache se define en `docker-compose.yml` con:

- red externa `firewall_dmz_pub_net`
- dirección `172.16.50.10`
- volúmenes `html`, `httpd.conf`, `conf.d`, `certs`
- seguridad reforzada: `read_only`, `tmpfs`, `no-new-privileges`, `cap_drop`, `cap_add`

### Nota de red

El contenedor debe residir en la misma red Docker que el firewall para que el tráfico pase correctamente.
Si `docker compose up` falla por falta de red, primero inicia la infraestructura del firewall.

## Solución de problemas

### A. IP y red inválidas

Problema: Apache puede levantarse en una red Docker distinta (como `172.18.x.x`) si no existe la red externa.

Solución: asegúrate de tener `firewall_dmz_pub_net` creada y que `docker-compose.yml` use:

```yaml
networks:
  firewall_dmz_pub_net:
    external: true
```

### B. Diagnóstico de conectividad

Dentro del contenedor Apache, instale herramientas de red si es necesario:

```bash
apt-get update && apt-get install -y iputils-ping
```

Luego prueba:

```bash
ping -c 3 172.16.50.1
```

### C. Verificación de la red externa

Si el contenedor Apache no se conecta a la red correcta, verifique que la red Docker externa `firewall_dmz_pub_net` exista y esté disponible.

En caso de error, inicie primero la infraestructura que crea esa red.

## Lista de verificación

1. Inicie primero la carpeta `firewall/` y luego `web server/`.
2. Compruebe que Apache obtiene la IP `172.16.50.10`.
3. Desde el contenedor Apache, `ping 172.16.50.1` debe responder.
4. Verifique que la red Docker externa `firewall_dmz_pub_net` exista y esté disponible para el contenedor Apache.

## Uso en Linux

Desde `web server/`:

```bash
chmod +x setup.sh
sudo ./setup.sh
```

El script `setup.sh`:

- instala `mkcert` y dependencias
- crea el certificado TLS local para `172.16.50.10`
- limpia contenedores previos
- levanta Apache con `docker-compose up -d`

## Certificados TLS

Los certificados se generan en `certs/server.crt` y `certs/server.key`.
Para que el navegador confíe en el certificado, la máquina debe confiar en la CA local de `mkcert`.

## Seguridad

El despliegue usa archivos y configuraciones específicas para que el microservicio Apache sea más seguro:

- `docker-compose.yml` controla el acceso de red y las políticas de contenedor.
  - HTTPS obligatorio: en este archivo se expone únicamente el puerto `443` y no se publica el puerto `80`, evitando que el servicio acepte conexiones HTTP sin cifrar.
  - Red segregada: define que el contenedor se una solo a la red externa `firewall_dmz_pub_net`, limitando su visibilidad a la DMZ pública.
  - Contenedor endurecido: establece `read_only`, `tmpfs`, `no-new-privileges`, `cap_drop` y `cap_add` para reducir el acceso a recursos del host, mitigar elevaciones de privilegios y limitar la superficie de ataque.

- `httpd.conf` y `conf.d/` refuerzan la seguridad de Apache.
  - HTTPS obligatorio: `httpd.conf` configura SSL/TLS y apunta a los certificados en `certs/`, asegurando que Apache atienda tráfico cifrado.
  - Se evitan configuraciones inseguras y se limita el servicio a las rutas y hosts virtuales previstos, reduciendo la exposición de recursos innecesarios.

- `certs/server.crt` y `certs/server.key` proporcionan cifrado TLS.
  - Certificados TLS locales: `setup.sh` usa `mkcert` para generar estos archivos y habilitar cifrado entre cliente y servidor, evitando tráfico en texto plano.
  - El uso de TLS impide la interceptación sencilla de credenciales y datos transmitidos.

- `setup.sh` automatiza una puesta en marcha más segura.
  - Genera los certificados TLS en `certs/` y asegura que el servicio se inicie con la configuración correcta.
  - También limpia contenedores previos, evitando ejecuciones con configuraciones desactualizadas.

- Diseño de responsabilidades claras.
  - Sin servicio de firewall dentro del contenedor: el README y la configuración dejan claro que el filtrado de tráfico y la DMZ son responsabilidad del firewall externo, lo que evita añadir reglas complejas dentro de Apache y reduce el riesgo de errores de red en el contenedor.

## Comportamiento esperado

El microservicio Apache debe comportarse así:

- Levantarse correctamente con `docker compose up -d` en la carpeta `web server/`.
- Asignar la IP fija `172.16.50.10` en la red `firewall_dmz_pub_net`.
- Servir solo contenido HTTPS usando los certificados en `certs/server.crt` y `certs/server.key`.
- No aceptar conexiones HTTP en el puerto `80`.
- Mantener el contenedor en modo de solo lectura y con privilegios mínimos según las políticas definidas en `docker-compose.yml`.
- Cargar la configuración de Apache desde `httpd.conf` y `conf.d/` sin exponer servicios o rutas innecesarias.
- Depender del firewall externo para el control de tráfico hacia/desde Internet, manteniendo el contenedor enfocado solo en atender solicitudes HTTPS.

## Acceso al servicio

Acceso:

```text
https://172.16.50.10
```

Si el navegador marca seguridad débil, revisa la instalación de la CA de `mkcert` en el host.

## Notas finales

- Esta instancia Apache está diseñada como un servicio en la DMZ pública del firewall.
- No se utiliza HTTP en este despliegue; solo HTTPS en el puerto `443`.
- Si se regeneran certificados, reinicie Apache:

```bash
docker compose restart apache
```
