# Infrastructure as Code: Firewall & Network Security

Este repositorio contiene la definición y despliegue de una infraestructura de red segmentada mediante contenedores Docker, centrada en un **Firewall de Próxima Generación (fw-ubuntu)** basado en **nftables**.

## 🏗️ Arquitectura de Red

La topología está diseñada para aislar servicios críticos y gestionar el flujo de tráfico mediante una política de **Default Drop**.

```mermaid
graph TD
    WAN((Internet/WAN\n10.38.32.0/24)) <--> FW[Firewall: fw-ubuntu]
    
    subgraph LAN [Red de Usuarios - 220.200.20.0/24]
        FW <--> Proxy[Web Cache/Proxy: .10]
        Proxy <--> PC1[PC1 Kali: .20]
        Proxy <--> PC2[PC2 Ubuntu: .30]
    end
    
    subgraph DMZ_Pub [Servidores Públicos - 172.16.50.0/24]
        FW <--> Web[Web Server: .10]
        FW <--> DNSExt[DNS Externo: .20]
        FW <--> Relay[Mail Relay: .30]
    end
    
    subgraph DMZ_Priv [Granja de Servidores - 192.168.100.0/24]
        FW <--> LDAP[LDAP Server: .10]
        FW <--> DNSInt[DNS Interno: .20]
        FW <--> Files[File Server: .30]
        FW <--> Mail[Mail Server: .40]
    end
```

## 🌐 Segmentación y Direccionamiento

Para evitar colisiones de red y permitir que el Firewall actúe como Gateway legítimo, se ha reconfigurado el stack de red de Docker para desplazar sus gateways predeterminados a la dirección `.254`.

| Zona | Red | Máscara | IP Firewall | Gateway Docker | Descripción |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **WAN** | 10.38.32.0/24 | /24 | 10.38.32.2 | N/A | Acceso Externo / Internet |
| **LAN** | 220.200.20.0/24 | /24 | 220.200.20.2 | 220.200.20.254 | Red de Usuarios e Infraestructura Local |
| **DMZ_Pub** | 172.16.50.0/24 | /24 | 172.16.50.1 | 172.16.50.254 | Servicios accesibles desde el exterior |
| **DMZ_Priv** | 192.168.100.0/24 | /24 | 192.168.100.1 | 192.168.100.254 | Datos Críticos y Servicios Internos |

## 📋 Inventario Completo de Nodos

### Estaciones de Trabajo (PCs)

| Nodo | IP LAN | IP Docker Bridge | Sistema | Acceso | VNC |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **PC1** | 220.200.20.20 | 172.17.0.x | Kali Linux | VNC | localhost:5901 |
| **PC2** | 220.200.20.30 | 172.17.0.x | Ubuntu 22.04 | noVNC | http://localhost:6081/vnc.html |

### Servidores DMZ Pública

| Servicio | IP | Zona | Descripción |
| :--- | :--- | :--- | :--- |
| **Web Server** | 172.16.50.10 | DMZ_Pub | Servidor de aplicaciones (nginx) |
| **DNS Externo** | 172.16.50.20 | DMZ_Pub | Servidor de nombres autoritativo público |
| **Mail Relay** | 172.16.50.30 | DMZ_Pub | Gestión de tráfico de correo saliente |

### Servidores DMZ Privada

| Servicio | IP | Zona | Descripción |
| :--- | :--- | :--- | :--- |
| **LDAP Server** | 192.168.100.10 | DMZ_Priv | Gestión de identidades y accesos |
| **DNS Interno** | 192.168.100.20 | DMZ_Priv | Resolución de nombres para la red interna |
| **File Server** | 192.168.100.30 | DMZ_Priv | Almacenamiento centralizado de datos |
| **Mail Server** | 192.168.100.40 | DMZ_Priv | Buzones y almacenamiento de correo |

### Infraestructura Base

| Nodo | IP | Zona | Descripción |
| :--- | :--- | :--- | :--- |
| **Firewall** | 220.200.20.2 | LAN | Gateway central con nftables |
| **Web Proxy** | 220.200.20.10 | LAN | Punto de entrada web unificado |

## 🔥 Reglas del Firewall (nftables)

### Política General: **Default Drop**
Todas las cadenas INPUT, FORWARD y OUTPUT tienen política `drop`. Solo se permite tráfico explícitamente autorizado.

### Tabla `raw` (Prerouting - Anti-Spoofing y Validación)

| Regla | Acción | Descripción |
| :--- | :--- | :--- |
| `fib saddr type local iif != lo` | DROP | Bloquea paquetes con IP origen loopback por interfaces reales |
| `iif $LAN_IF ip saddr != $LAN_NET` | DROP + LOG | Anti-spoofing LAN |
| `iif $DMZ_PUB_IF ip saddr != $DMZ_PUB_NET` | DROP + LOG | Anti-spoofing DMZ Pública |
| `iif $DMZ_PRIV_IF ip saddr != $DMZ_PRIV_NET` | DROP + LOG | Anti-spoofing DMZ Privada |
| `iif $WAN_IF ip saddr $LAN_NET` | DROP + LOG | WAN no puede enviar tráfico con IPs internas |
| Flags TCP inválidos (FIN+SYN, SYN+RST, etc.) | DROP | Prevención de port scanning |
| Fragmentos IP | DROP | Prevención de fragment attacks |
| IPv6 Fragment Header | DROP | Prevención de fragment attacks IPv6 |

### Tabla `filter` - Chain INPUT (Tráfico al Firewall)

| Regla | Acción | Descripción |
| :--- | :--- | :--- |
| `iif lo` | ACCEPT | Tráfico loopback permitido |
| `ct state established,related` | ACCEPT | Conexiones establecidas |
| `ct state invalid` | DROP | Paquetes inválidos descartados |
| `iif $LAN_IF icmp` | ACCEPT | ICMP desde LAN |
| `iif $DMZ_PUB_IF icmp` | ACCEPT | ICMP desde DMZ Pública |
| `iif $DMZ_PRIV_IF icmp` | ACCEPT | ICMP desde DMZ Privada |

### Tabla `filter` - Chain FORWARD (Tráfico entre Zonas)

| Flujo | Acción | Descripción |
| :--- | :--- | :--- |
| `LAN → WAN` (Proxy HTTP/HTTPS) | ACCEPT | Proxy accede a internet |
| `LAN → WAN` (Proxy DNS) | ACCEPT | Proxy resuelve nombres |
| `LAN → WAN` (PCs → 8.8.8.8) | **DROP + LOG** | PCs bloqueadas de ping a Google DNS |
| `LAN → WAN` (PCs → internet ICMP) | **DROP + LOG** | PCs no pueden hacer ping a internet |
| `LAN → WAN` (DNS TCP/UDP) | ACCEPT (20/s) | DNS desde LAN a internet con rate limit |
| `LAN → WAN` (HTTP/HTTPS) | ACCEPT (20/s) | Web desde LAN a internet con rate limit |
| `LAN → DMZ_Pub` (Web Server) | ACCEPT **solo desde Proxy** | Acceso web solo vía proxy |
| `LAN → DMZ_Pub` (DNS Externo) | ACCEPT | DNS desde LAN |
| `LAN → DMZ_Priv` (Mail Server) | ACCEPT (143, 993, 110, 995) | Email desde LAN |
| `LAN → DMZ_Priv` (DNS Interno) | ACCEPT | DNS interno desde LAN |
| `WAN → DMZ_Pub` (Web) | ACCEPT (80, 443) | Web público |
| `WAN → DMZ_Pub` (DNS) | ACCEPT (53/UDP) | DNS público |
| `WAN → DMZ_Pub` (Mail Relay) | ACCEPT (25/TCP) | SMTP público |
| `DMZ_Pub → DMZ_Priv` (Mail Relay → Mail) | ACCEPT (25/TCP) | Relay entrega correos |
| `DMZ_Pub → DMZ_Priv` (Mail Relay → LDAP) | ACCEPT (389/TCP) | Consulta LDAP |
| `DMZ_Priv → DMZ_Pub` (Mail → Relay) | ACCEPT (25/TCP) | Mail envía a relay |
| `WAN → LAN` | **DROP + LOG** | Bloqueado con auditoría |
| `WAN → DMZ_Priv` | **DROP + LOG** | Bloqueado con auditoría |
| `DMZ_Priv → LAN` | **DROP + LOG** | Bloqueado con auditoría |
| **Default** | **DROP + LOG** | Todo lo demás bloqueado |

### Tabla `filter` - Chain OUTPUT (Tráfico del Firewall)

| Regla | Acción | Descripción |
| :--- | :--- | :--- |
| `oif lo` | ACCEPT | Tráfico loopback |
| `ct state established,related` | ACCEPT | Conexiones establecidas |
| `oif $WAN_IF dns/tcp/http/https/ntp` | ACCEPT | Firewall puede consultar internet |
| `oif $WAN_IF icmp` | ACCEPT | Firewall puede hacer ping a internet |
| **Default** | **DROP + LOG** | Resto bloqueado |

### Tabla `nat` - Postrouting (MASQUERADE)

| Regla | Acción | Descripción |
| :--- | :--- | :--- |
| `oif $WAN_IF ip saddr $LAN_NET` | MASQUERADE | NAT para tráfico LAN saliente a internet |

## 🚀 Despliegue Automático

### Prerrequisitos
- Docker Desktop instalado
- Docker Compose disponible
- macOS o Linux

### Despliegue Completo (Recomendado)

```bash
# Desde la raíz del proyecto
chmod +x desplegar-todo.sh
./desplegar-todo.sh
```

Esto ejecuta en orden:
1. Crea la red `lan_net` sin NAT
2. Despliega Firewall + Proxy + Servidores DMZ
3. Despliega PC1 (Kali) + PC2 (Ubuntu)

### Despliegue por Componentes

**1. Firewall e Infraestructura Base:**
```bash
cd firewall
chmod +x start-deploy.sh
./start-deploy.sh
cd ..
```

**2. Estaciones de Trabajo (PCs):**
```bash
cd PCs
chmod +x desplegar.sh
./desplegar.sh
cd ..
```

### Acceso a las PCs

| PC | Método | URL / Puerto |
| :--- | :--- | :--- |
| **PC1 (Kali)** | VNC | `localhost:5901` (cliente VNC) |
| **PC2 (Ubuntu)** | noVNC (navegador) | `http://localhost:6081/vnc.html` |

### Correo con LDAP

El `mail-server` resuelve usuarios POSIX de OpenLDAP y Dovecot valida IMAP con la misma contraseña LDAP. Los buzones se crean en `/home/<uid>/Maildir` para las cuentas del LDIF, por ejemplo `jperez@empresa.local` y `mlopez@empresa.local`.

El `mail-relay` valida SMTP submission `587` contra LDAP. El usuario SMTP es el `uid` LDAP y el remitente permitido sigue el formato `<uid>@empresa.local`.

Thunderbird ya no queda amarrado a un usuario por PC. Al abrirlo desde una sesión LDAP con `uidNumber >= 2000`, el lanzador genera IMAP y SMTP para el usuario que ejecuta la aplicación; Thunderbird pedirá la contraseña LDAP al conectarse. PC1 y PC2 muestran una pantalla de login LDAP antes de iniciar el escritorio.

## 🔄 Arquitectura de Routing en PCs

Cada PC tiene **dos interfaces de red**:
- `eth0` → Docker bridge (172.17.0.0/16) — usado **solo para VNC**
- `eth1` → Red LAN (220.200.20.0/24) — usado para **todo el tráfico de red**

### Política de Routing (fwmark-based)

Para que el VNC funcione mientras todo el tráfico pasa por el firewall, se usa **iptables mangle + policy routing**:

```bash
# Default route: todo el tráfico sale por el firewall
default via 220.200.20.2 dev eth1

# Tráfico Docker/VNC marcado → usa tabla fwroute (eth0)
iptables -t mangle -A OUTPUT -d 172.17.0.0/16 -j MARK --set-mark 42
iptables -t mangle -A OUTPUT -d 192.168.65.0/24 -j MARK --set-mark 42
ip rule add fwmark 42 lookup fwroute priority 100

# Tabla fwroute con ruta default al Docker bridge
ip route add default via 172.17.0.1 dev eth0 table fwroute
```

**Resultado:**
- VNC funciona por `eth0` → Docker bridge → host
- Todo lo demás (ping, curl, etc.) → `eth1` → firewall → nftables

## 🔧 Detección Dinámica de Interfaces

El firewall detecta automáticamente qué interfaz (`eth0`, `eth1`, etc.) corresponde a cada zona al iniciar. Esto evita problemas cuando Docker reordena las interfaces tras un rebuild.

El script `firewall/start.sh`:
1. Escanea cada interfaz `eth*` y la identifica por su IP
2. Configura la ruta default hacia el gateway de WAN
3. Genera `nftables.conf` a partir de la plantilla con las interfaces correctas
4. Carga las reglas de nftables

## ⚠️ Notas Importantes

### Reverse-Proxy
- **NO** utilicen el puerto 80/443 directamente en la IP del Firewall
- Todo el tráfico HTTP/HTTPS debe ser direccionado hacia el **Web Cache/Proxy (220.200.20.10)**
- El firewall tiene reglas específicas de filtrado hacia dicho nodo

### Persistencia
- Todas las configuraciones son **Infrastructure as Code** — se reconstruyen desde los archivos al hacer deploy
- Los scripts `entrypoint_pc1.sh` y `entrypoint_pc2.sh` configuran el routing automáticamente al iniciar
- El script `start.sh` del firewall detecta interfaces y genera reglas dinámicamente

### Credenciales
- VNC Password: `password`
