# Mail Server Interno

Servidor de correo interno usando Postfix y Dovecot.

## Rol en la topología

| Elemento | Valor |
|---|---|
| Contenedor | `mail-server` |
| Red Docker | `DMZ_Priv` |
| IP | `192.168.100.40` |
| Gateway lógico | `192.168.100.1` |
| Dominio | `empresa.local` |

## Función

Este contenedor recibe correos desde el Mail Relay ubicado en `DMZ_Pub` y los almacena en buzones locales.

Flujo esperado:

```text
WAN/LAN -> Firewall -> Mail Relay -> Firewall -> Mail Server -> Buzón
```

## Servicios

| Servicio | Puerto |
|---|---:|
| SMTP | 25 |
| IMAP | 143 |

## Usuarios de prueba

| Usuario | Contraseña | Correo |
|---|---|---|
| usuario1 | 1234 | usuario1@empresa.local |
| usuario2 | 1234 | usuario2@empresa.local |

## Rutas configuradas

El contenedor agrega:

```text
172.16.50.0/24 vía 192.168.100.1
220.200.20.0/24 vía 192.168.100.1
10.38.32.0/24 vía 192.168.100.1
```

## Ejecutar

Desde esta carpeta:

```bash
docker compose up -d --build
```

## Logs

```bash
docker logs mail-server
```

o:

```bash
docker exec -it mail-server bash
cat /var/log/mail.log
```

## Verificar buzones

```bash
docker exec -it mail-server bash
find /home/usuario1/Maildir -type f
```

## Leer correos

```bash
docker exec -it mail-server bash
cat /home/usuario1/Maildir/new/*
```

## Probar IMAP

Desde un PC permitido:

```bash
telnet 192.168.100.40 143
```
