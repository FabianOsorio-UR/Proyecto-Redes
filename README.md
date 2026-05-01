# Infrastructure as Code: Firewall & Network Security

Este repositorio contiene la definición y despliegue de una infraestructura de red segmentada mediante contenedores Docker, centrada en un **Firewall de Próxima Generación (fw-ubuntu)** basado en **nftables**.

## 🏗️ Arquitectura de Red

La topología está diseñada para aislar servicios críticos y gestionar el flujo de tráfico mediante una política de *Default Drop*.

```mermaid
graph TD
    WAN((Internet/WAN)) <--> FW[Firewall: fw-ubuntu]
    
    subgraph LAN [Red de Usuarios - 220.200.20.0/24]
        FW <--> Proxy[Web Cache/Proxy: .10]
        Proxy <--> PC1[.20]
        Proxy <--> PC2[.30]
    end
    
    subgraph DMZ_Pub [Servidores Públicos - 172.16.50.0/24]
        FW <--> Web[.10]
        FW <--> DNSExt[.20]
        FW <--> Relay[.30]
    end
    
    subgraph DMZ_Priv [Granja de Servidores - 192.168.100.0/24]
        FW <--> LDAP[.10]
        FW <--> DNSInt[.20]
        FW <--> Mail[.40]
        FW <--> Files[.30]
    end
```

## 🌐 Segmentación y Direccionamiento

Para evitar colisiones de red y permitir que el Firewall actúe como Gateway legítimo en la IP `.1`, se ha reconfigurado el stack de red de Docker para desplazar sus gateways predeterminados a la dirección `.254`.

| Zona | Red | Máscara | Gateway (Firewall) | Gateway (Docker) | Descripción |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **WAN** | 10.38.32.0/24 | /24 | 10.38.32.2 | N/A | Acceso Externo / Internet |
| **LAN** | 220.200.20.0/24 | /24 | 220.200.20.1 | 220.200.20.254 | Red de Usuarios e Infraestructura Local |
| **DMZ_Pub** | 172.16.50.0/24 | /24 | 172.16.50.1 | 172.16.50.254 | Servicios accesibles desde el exterior |
| **DMZ_Priv** | 192.168.100.0/24 | /24 | 192.168.100.1 | 192.168.100.254 | Datos Críticos y Servicios Internos |

## 🛠️ Inventario de Servicios

| Servicio | Dirección IP | Zona | Descripción |
| :--- | :--- | :--- | :--- |
| **Web Cache/Proxy** | 220.200.20.10 | LAN | **Punto de entrada Web unificado** |
| **Web Server** | 172.16.50.10 | DMZ_Pub | Servidor de aplicaciones corporativas |
| **DNS Externo** | 172.16.50.20 | DMZ_Pub | Servidor de nombres autoritativo público |
| **Mail Relay** | 172.16.50.30 | DMZ_Pub | Gestión de tráfico de correo saliente |
| **LDAP Server** | 192.168.100.10 | DMZ_Priv | Gestión de identidades y accesos |
| **DNS Interno** | 192.168.100.20 | DMZ_Priv | Resolución de nombres para la red interna |
| **File Server** | 192.168.100.30 | DMZ_Priv | Almacenamiento centralizado de datos |
| **Mail Server** | 192.168.100.40 | DMZ_Priv | Buzones y almacenamiento de correo |

## 🚀 Despliegue Automático

Para levantar la infraestructura completa, se recomienda utilizar el script de automatización que gestiona la limpieza de redes previas y la orquestación de contenedores:

1. Navega a la carpeta del firewall:
   ```bash
   cd firewall
   ```
2. Ejecuta el despliegue:
   ```bash
   chmod +x start-deploy.sh
   ./start-deploy.sh
   ```

## ⚠️ Nota Crítica para el Equipo de Desarrollo (Reverse-Proxy)

Al integrar nuevos módulos de Reverse-Proxy o balanceadores:
- **NO** intenten utilizar el puerto 80/443 directamente en la IP del Firewall.
- Todo el tráfico HTTP/HTTPS debe ser direccionado obligatoriamente hacia el **Web Cache/Proxy (220.200.20.10)**.
- El Firewall ya tiene habilitadas las reglas de reenvío y filtrado específicamente hacia dicho nodo.
