# Firewall - Proyecto de Seguridad en Redes

Este repositorio contiene la configuración y despliegue de un Firewall basado en **Ubuntu 22.04** y **nftables**, diseñado para segmentar y proteger una arquitectura de red empresarial con múltiples zonas.

## Descripción del Proyecto
El firewall actúa como el nodo central de seguridad del sistema. Implementa una política de **Default Drop** (todo lo que no está permitido explícitamente se bloquea) y gestiona el tráfico entre la WAN, la LAN y las DMZ mediante inspección de estado (stateful inspection) y protección contra falsificación de IP (anti-spoofing).

### Arquitectura de Red
De acuerdo con la tabla de segmentación, el sistema se divide en las siguientes zonas:

| Zona | Red | IP Firewall | Descripción |
| :--- | :--- | :--- | :--- |
| **WAN** | 10.38.32.0/24 | 10.38.32.2 | Acceso externo / Internet (Gateway: 10.38.32.1) |
| **DMZ_Public** | 172.16.50.0/24 | 172.16.50.1 | Servidores públicos (Web, DNS Ext, Mail Relay) |
| **LAN** | 220.200.20.0/24 | 220.200.20.1 | Red de usuarios internos (PC1, PC2) |
| **DMZ_Private** | 192.168.100.0/24 | 192.168.100.1 | Servidores internos (LDAP, DNS Int, Mail Server) |

## Tecnologías Utilizadas
* **Docker & Docker Compose**: Para la orquestación y el aislamiento de servicios.
* **Ubuntu 22.04**: Sistema operativo base del contenedor.
* **nftables**: Framework de filtrado de paquetes y NAT de Linux.

## Estructura del Proyecto
* `docker-compose.yml`: Define redes, volúmenes y la configuración del contenedor `fw-ubuntu`.
* `firewall/Dockerfile`: Construcción de la imagen personalizada con herramientas de red.
* `firewall/nftables.conf`: Archivo principal con las reglas de filtrado y NAT.
* `firewall/start.sh`: Script de inicialización que carga las reglas al arrancar el contenedor.

## Instalación y Despliegue
Para levantar el firewall, entra en la carpeta `firewall` y ejecuta el script de despliegue:

```bash
cd firewall
chmod +x start-deploy.sh
./start-deploy.sh
```

---

# Historial de Actualizaciones - Sesión 01/05/2026

Durante esta sesión se realizaron las siguientes correcciones para estabilizar el despliegue del firewall y resolver errores de red.

## 1. Corrección de Conflictos de IP ("Address already in use")
**Problema:** El contenedor del firewall no podía iniciar porque intentaba asignar la IP `.1` a sus interfaces, la cual estaba reservada por el gateway predeterminado de las redes bridge de Docker.

**Solución:** Se modificó el archivo `docker-compose.yml` para desplazar el gateway de Docker a la dirección `.254` en las siguientes redes, dejando la `.1` libre para el firewall:
- `dmz_pub_net` (Gateway: 172.16.50.254)
- `lan_net` (Gateway: 220.200.20.254)
- `dmz_priv_net` (Gateway: 192.168.100.254)

## 2. Ajuste de Mapeo de Interfaces en el Firewall
**Problema:** Las definiciones de interfaces en `firewall/nftables.conf` no coincidían con el orden real en que Docker las asignaba al contenedor. Esto causaba que las reglas de Anti-Spoofing descartaran todo el tráfico legítimo.

**Solución:** Se verificó el orden real mediante `ip addr` y se actualizaron las constantes en el archivo de configuración:
- `eth0`: DMZ_PRIV (192.168.100.1)
- `eth1`: DMZ_PUB (172.16.50.1)
- `eth2`: LAN (220.200.20.1)
- `eth3`: WAN (10.38.32.2)

## 3. Corrección de Máscara de Red
- Se corrigió la definición de `DMZ_PRIV_NET` en `nftables.conf`, cambiando su máscara de `/16` a `/24` (`192.168.100.0/24`) para mantener la consistencia con el diseño de la red.

## 4. Estado Actual del Sistema
El firewall se encuentra operando correctamente con las reglas de `nftables` cargadas. Se validó la carga exitosa mediante el script `start.sh` y la inspección manual del ruleset.

### Interfaces Actuales del Firewall:
- **LAN:** eth2 (220.200.20.1)
- **DMZ Pública:** eth1 (172.16.50.1)
- **DMZ Privada:** eth0 (192.168.100.1)
- **WAN:** eth3 (10.38.32.2)
