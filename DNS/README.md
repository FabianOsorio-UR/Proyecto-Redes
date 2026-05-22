# Laboratorio DNS Seguro con BIND9 + Docker

## Descripción

Este laboratorio implementa una arquitectura DNS segura utilizando:

- DNS Master interno
- DNS Slave en DMZ
- Docker
- BIND9
- Redes segmentadas
- Restricciones ACL
- Transferencias de zona controladas
- Protección contra Open Resolver
- Logging y Rate Limiting

El objetivo es simular una infraestructura empresarial segura separando servicios internos y públicos.

---

# Arquitectura

```text
                    INTERNET
                        |
                +----------------+
                |   DNS SLAVE    |
                | 172.16.50.20   |
                +----------------+
                        |
                ======= DMZ =======
                        |
                +----------------+
                |   WEB SERVER   |
                | 172.16.50.10   |
                +----------------+

                +----------------+
                | MAIL RELAY     |
                | 172.16.50.30   |
                +----------------+

                        |
            =========================
                 RED PRIVADA
            =========================

                +----------------+
                | DNS MASTER     |
                | 192.168.100.20 |
                +----------------+

                +----------------+
                | FILE SERVER    |
                | 192.168.100.30 |
                +----------------+
```

---

# Características de Seguridad

## DNS Master

- Solo accesible desde redes autorizadas
- Sin recursión
- Sin cache pública
- Transferencias AXFR restringidas
- Logs habilitados
- Minimal responses

## DNS Slave

- Publicado en DMZ
- Replica zonas del Master
- Rate limiting habilitado
- Hostname oculto
- Recursión deshabilitada
- Sin resolución externa

---

# Requisitos

## Software necesario

- Docker
- Docker funcionando correctamente
- Linux Ubuntu/Debian recomendado

Instalación rápida:

```bash
sudo apt update
sudo apt install docker.io -y
sudo systemctl enable docker
sudo systemctl start docker
```

---

# Redes Docker requeridas

El script asume que existen previamente las siguientes redes:

| Red | Subred |
|---|---|
| firewall_dmz_pub_net | 172.16.50.0/24 |
| firewall_dmz_priv_net | 192.168.100.0/24 |

## Crear redes manualmente

```bash
docker network create \
--subnet=172.16.50.0/24 \
firewall_dmz_pub_net

docker network create \
--subnet=192.168.100.0/24 \
firewall_dmz_priv_net
```

---

# Direccionamiento IP

| Servicio | IP |
|---|---|
| DNS Master | 192.168.100.20 |
| DNS Slave Public | 172.16.50.20 |
| DNS Slave Private | 192.168.100.21 |
| Web Server | 172.16.50.10 |
| Mail Relay | 172.16.50.30 |
| File Server | 192.168.100.30 |

---

# Dominios configurados

## Zona pública

### eltiempo.com

```text
www.eltiempo.com -> 172.16.50.10
```

### micorreo.com

```text
micorreo.com -> 172.16.50.30
```

---

## Zona interna

### misarchivos.com

```text
misarchivos.com -> 192.168.100.30
```

---

# ACL Permitidas

```conf
172.16.50.0/24
192.168.100.0/24
220.200.20.0/24
```

---

# Seguridad Implementada

## Open Resolver Deshabilitado

```conf
allow-recursion { none; };
allow-query-cache { none; };
recursion no;
```

---

## Rate Limiting

```conf
rate-limit {
    responses-per-second 5;
    window 5;
    slip 2;
};
```

---

## Logging

```conf
logging {
    channel dns_log {
        file "/var/log/named/dns.log";
    };
};
```

---

# Ejecución

Dar permisos:

```bash
chmod +x dns_secure_lab.sh
```

Ejecutar:

```bash
./dns_secure_lab.sh
```

---

# Qué hace el Script

## 1. Verifica Docker

Comprueba:

- Docker instalado
- Servicio activo
- Permisos correctos

---

## 2. Limpia contenedores anteriores

Elimina:

- dns-master
- dns-slave

---

## 3. Construye imagen Docker

Instala:

- bind9
- dnsutils
- bind9utils

---

## 4. Verifica redes Docker

Comprueba existencia de:

- firewall_dmz_pub_net
- firewall_dmz_priv_net

---

## 5. Genera configuración DNS Master

Crea:

- named.conf
- zonas DNS
- ACL
- restricciones

---

## 6. Genera configuración DNS Slave

Configura:

- replicación
- transferencia AXFR
- seguridad

---

## 7. Levanta contenedores

Inicia:

- dns-master
- dns-slave

---

## 8. Valida configuración

Ejecuta:

```bash
named-checkconf
named-checkzone
```

---

## 9. Realiza pruebas DNS

Pruebas automáticas usando:

```bash
dig
```

---

# Validaciones Manuales

## Desde el Master

```bash
dig @192.168.100.20 www.eltiempo.com
```

```bash
dig @192.168.100.20 micorreo.com
```

```bash
dig @192.168.100.20 misarchivos.com
```

---

## Desde el Slave

```bash
dig @172.16.50.20 www.eltiempo.com
```

```bash
dig @172.16.50.20 micorreo.com
```

---

# Ver Logs

## DNS Master

```bash
docker exec -it dns-master tail -f /var/log/named/dns.log
```

---

## DNS Slave

```bash
docker exec -it dns-slave tail -f /var/log/named/dns.log
```

---

# Verificar Transferencias AXFR

## eltiempo.com

```bash
docker exec -it dns-slave \
dig axfr eltiempo.com @192.168.100.20
```

---

## micorreo.com

```bash
docker exec -it dns-slave \
dig axfr micorreo.com @192.168.100.20
```

---

# Contenedores Docker

## Ver contenedores

```bash
docker ps
```

---

## Ver redes

```bash
docker network ls
```

---

## Inspeccionar contenedor

```bash
docker inspect dns-master
```

---

# Estructura Generada

```text
dns-lab-secure/
│
├── Dockerfile
│
├── master/
│   ├── named.conf
│   ├── db.eltiempo.com
│   ├── db.micorreo.com
│   └── db.misarchivos.com
│
└── slave/
    └── named.conf
```

---

# Endurecimiento Aplicado

| Protección | Estado |
|---|---|
| Open Resolver | Deshabilitado |
| Recursión | Deshabilitada |
| Query Cache Pública | Deshabilitada |
| AXFR Controlado | Sí |
| Logging | Sí |
| Rate Limiting | Sí |
| Minimal Responses | Sí |
| Hostname Oculto | Sí |

---

# Servicios Simulados

| Servicio | Tipo |
|---|---|
| Web Pública | DMZ |
| Relay Correo | DMZ |
| Archivos Internos | LAN |
| DNS Master | Interno |
| DNS Slave | Público |

---

# Tecnologías Utilizadas

- Docker
- Ubuntu 22.04
- BIND9
- DNS
- Bash
- Redes Docker

---

# Limpieza del Laboratorio

## Eliminar contenedores

```bash
docker rm -f dns-master dns-slave
```

---

## Eliminar directorio

```bash
rm -rf dns-lab-secure
```

---

## Eliminar imagen

```bash
docker rmi bind9-secure-lab:1.0
```

---

# Resultado Esperado

## DNS Master

Debe resolver:

```text
www.eltiempo.com
micorreo.com
misarchivos.com
```

---

## DNS Slave

Debe resolver:

```text
www.eltiempo.com
micorreo.com
```

No debe resolver:

```text
misarchivos.com
```

---
