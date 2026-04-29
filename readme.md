# Firewall - Proyecto de Seguridad en Redes

Este repositorio contiene la configuración y despliegue de un Firewall basado en **Ubuntu 22.04** y **nftables**, diseñado para segmentar y proteger una arquitectura de red empresarial con múltiples zonas.

## Descripción del Proyecto
El firewall actúa como el nodo central de seguridad del sistema. Implementa una política de **Default Drop** (todo lo que no está permitido explícitamente se bloquea) y gestiona el tráfico entre la WAN, la LAN y las DMZ mediante inspección de estado (stateful inspection) y protección contra falsificación de IP (anti-spoofing).

### Arquitectura de Red
De acuerdo con la tabla de segmentación, el sistema se divide en las siguientes zonas:

| Zona | Red | Gateway | Descripción |
| :--- | :--- | :--- | :--- |
| **WAN** | 10.38.32.1 | 10.38.32.1 | Acceso externo / Internet |
| **DMZ_Public** | 172.16.50.0/24 | 172.16.50.1 | Servidores públicos (Web, DNS Ext, Mail Relay) |
| **LAN** | 192.168.110.0/24 | 192.168.110.1 | Red de usuarios internos (PC1, PC2) |
| **DMZ_Private** | 192.168.100.0/24 | 192.168.101.1 | Servidores internos (LDAP, DNS Int, Mail Server) |

## 🛠️ Tecnologías Utilizadas
* **Docker & Docker Compose**: Para la orquestación y el aislamiento de servicios.
* **Ubuntu 22.04**: Sistema operativo base del contenedor.
* **nftables**: Framework de filtrado de paquetes y NAT de Linux.

## 📁 Estructura del Proyecto
* `docker-compose.yml`: Define redes, volúmenes y la configuración del contenedor `fw-ubuntu`.
* `firewall/Dockerfile`: Construcción de la imagen personalizada con herramientas de red.
* `firewall/nftables.conf`: Archivo principal con las reglas de filtrado y NAT.
* `firewall/start.sh`: Script de inicialización que carga las reglas al arrancar el contenedor.

## 🔧 Instalación y Despliegue
Para levantar el firewall y asegurar que se reconstruya la imagen con los últimos cambios en las reglas:

```bash
docker-compose up --build -d
