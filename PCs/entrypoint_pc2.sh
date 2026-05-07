#!/bin/bash

# --- LIMPIEZA DE EMERGENCIA ---
# Borrar bloqueos de sesiones previas por si hubo un crash
rm -rf /tmp/.X1-lock /tmp/.X11-unix/X1 /root/.vnc/*.log /root/.vnc/*.pid 2>/dev/null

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

# --- CONFIGURACIÓN DE ROUTING (Preservada) ---
echo "Configurando fwmark routing..."
ip route del default via 172.17.0.1 dev eth0 2>/dev/null || true
ip route add default via 220.200.20.2 dev eth1

grep -q fwroute /etc/iproute2/rt_tables 2>/dev/null || echo "100 fwroute" >> /etc/iproute2/rt_tables
ip route add default via 172.17.0.1 dev eth0 table fwroute

iptables -t mangle -A OUTPUT -d 172.17.0.0/16 -j MARK --set-mark 42
iptables -t mangle -A OUTPUT -d 192.168.65.0/24 -j MARK --set-mark 42
ip rule add fwmark 42 lookup fwroute priority 100

ip route add 172.16.50.0/24 via 220.200.20.2 dev eth1 2>/dev/null || true
ip route add 192.168.100.0/24 via 220.200.20.2 dev eth1 2>/dev/null || true
ip route add 10.38.32.0/24 via 220.200.20.2 dev eth1 2>/dev/null || true
ip route flush cache

# --- ARRANQUE DE SERVICIOS ---
mkdir -p ~/.vnc
echo "password" | vncpasswd -f > ~/.vnc/passwd
chmod 600 ~/.vnc/passwd

export DISPLAY=:1
# Iniciar Xvfb con un pequeño delay para asegurar limpieza
Xvfb :1 -screen 0 1280x800x24 &
sleep 3

startxfce4 &
sleep 2
x11vnc -display :1 -nopw -listen localhost -xkb -forever &

# Iniciar noVNC (ahora apuntando al log para debug)
echo "Lanzando noVNC en puerto 6080..."
/usr/share/novnc/utils/launch.sh --vnc localhost:5900 --listen 6080
