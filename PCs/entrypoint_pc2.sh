#!/bin/bash

# Esperar a que la interfaz LAN (eth1) tenga IP asignada
echo "Esperando interfaz LAN (eth1)..."
MAX_WAIT=30
WAIT=0
while ! ip addr show eth1 | grep -q "inet 220.200.20"; do
    sleep 1
    WAIT=$((WAIT + 1))
    if [ $WAIT -ge $MAX_WAIT ]; then
        echo "ERROR: eth1 no recibió IP LAN después de ${MAX_WAIT}s"
        break
    fi
done
echo "eth1 configurada correctamente"

# Split routing con fwmark:
# - Default route: firewall (eth1) para que todo tráfico salga por ahí
# - Tráfico a redes Docker (172.17.0.0/16, 192.168.65.0/24, 220.200.20.0/24) → fwroute table (eth0, VNC)
# - Resto del tráfico → main table (eth1, firewall)
echo "Configurando fwmark routing..."

# Eliminar default route de Docker
ip route del default via 172.17.0.1 dev eth0 2>/dev/null || true

# Default via firewall
ip route add default via 220.200.20.2 dev eth1

# Tabla fwroute para tráfico Docker/VNC
grep -q fwroute /etc/iproute2/rt_tables 2>/dev/null || echo "100 fwroute" >> /etc/iproute2/rt_tables
ip route add default via 172.17.0.1 dev eth0 table fwroute

# Marcar paquetes Docker → usan tabla fwroute (para VNC)
iptables -t mangle -A OUTPUT -d 172.17.0.0/16 -j MARK --set-mark 42
iptables -t mangle -A OUTPUT -d 192.168.65.0/24 -j MARK --set-mark 42
ip rule add fwmark 42 lookup fwroute priority 100

# Rutas a otras redes
ip route add 172.16.50.0/24 via 220.200.20.2 dev eth1 2>/dev/null || true
ip route add 192.168.100.0/24 via 220.200.20.2 dev eth1 2>/dev/null || true
ip route add 10.38.32.0/24 via 220.200.20.2 dev eth1 2>/dev/null || true

# Limpiar cache
ip route flush cache

echo "Routing configurado:"
ip route show
ip rule show
iptables -t mangle -L OUTPUT -n -v

# 1. Configurar contraseña de VNC (password: 'password')
mkdir -p ~/.vnc
echo "password" | vncpasswd -f > ~/.vnc/passwd
chmod 600 ~/.vnc/passwd

# 2. Iniciar servidor X virtual y VNC
export DISPLAY=:1
Xvfb :1 -screen 0 1280x800x24 &
sleep 2
startxfce4 &
x11vnc -display :1 -nopw -listen localhost -xkb -forever &

# 3. Iniciar noVNC
/usr/share/novnc/utils/launch.sh --vnc localhost:5900 --listen 6080
