# Servidor Web Apache con HTTPS en IP fija 172.16.50.10

Servidor Apache en Docker disponible en `https://172.16.50.10`.

El puerto `80` redirige automaticamente a HTTPS y el certificado local se genera con `mkcert` para que el navegador lo marque como seguro en la maquina donde se instale la CA local.

## Requisitos

- Docker y Docker Compose
- `mkcert`
- Permisos de administrador para:
  - instalar la CA local de `mkcert`
  - asignar la IP `172.16.50.10` al loopback del host

## Uso en macOS

Desde la carpeta `web server`:

```bash
# 1. Instalar la CA local de mkcert en el llavero del sistema
mkcert -install

# 2. Generar certificado valido para la IP fija y localhost
mkcert -cert-file certs/server.crt -key-file certs/server.key 172.16.50.10 localhost 127.0.0.1

# 3. Agregar la IP fija al loopback del host
sudo ifconfig lo0 alias 172.16.50.10 255.255.255.255

# 4. Levantar Apache
docker compose up -d
```

Verificacion:

```bash
curl -I https://172.16.50.10
docker compose ps
```

El `curl` debe responder `HTTP/1.1 200 OK` y el contenedor `apache` debe aparecer como `healthy`.

Abrir en el navegador:

```text
https://172.16.50.10
```

Si Chrome todavia muestra el sitio como no seguro despues de instalar `mkcert`, cerrar Chrome completamente con `Cmd + Q` o usar `chrome://restart`.

## Uso en Linux

El script `setup.sh` automatiza la configuracion en Linux:

```bash
chmod +x setup.sh
sudo ./setup.sh
```

El script:

- asigna `172.16.50.10/32` a `lo`
- instala `mkcert`
- genera `certs/server.crt` y `certs/server.key`
- levanta el contenedor Apache con Docker Compose

## Notas

- La IP `172.16.50.10` se configura en el host, no dentro de la imagen Docker.
- Docker publica los puertos `80` y `443` del contenedor en el host.
- Para que HTTPS aparezca como seguro en otra maquina, esa maquina tambien debe confiar en la misma CA local de `mkcert` o se debe usar un certificado emitido por una CA publica.
- Si se regeneran los certificados, reiniciar Apache:

```bash
docker compose restart apache
```
