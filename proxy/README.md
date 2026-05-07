# Módulo: Reverse Proxy (Web Cache)

Este componente actúa como el **punto de entrada único** para el tráfico Web (HTTP) dentro de la red LAN, protegiendo y optimizando el acceso a los servidores de la DMZ Pública.

## 📋 Especificaciones Técnicas
- **Imagen Base:** `nginx:alpine`
- **Dirección IP:** `220.200.20.10` (Red LAN)
- **Puerto:** `80`
- **Dependencia:** Requiere que el Firewall (`fw-ubuntu`) esté operativo para el enrutamiento.

## ⚙️ Configuración
El archivo `default.conf` define las reglas de redirección. Actualmente, todo el tráfico recibido es enviado al **Web Server** en la DMZ:
- **Destino:** `http://172.16.50.10:80`

## 🚀 Despliegue Rápido
Desde esta carpeta, puedes reconstruir y reiniciar el proxy sin afectar el resto de la infraestructura:

```bash
chmod +x deploy-proxy.sh
./deploy-proxy.sh
```

## 🛡️ Seguridad
Este nodo está específicamente permitido en las reglas de `nftables` del Firewall para cruzar desde la **LAN** hacia la **DMZ_PUB**. Cualquier otro intento de tráfico web desde la LAN que no pase por este proxy será descartado por la política *Default Drop* del Firewall.
