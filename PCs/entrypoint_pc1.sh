#!/bin/bash

# --- LIMPIEZA DE EMERGENCIA ---
rm -rf /tmp/.X1-lock /tmp/.X11-unix/X1 /root/.vnc/*.log /root/.vnc/*.pid 2>/dev/null

# Esperar a que la interfaz eth1 aparezca Y tenga IP
echo "Esperando interfaz LAN (eth1)..."
MAX_WAIT=30
WAIT=0
while ! ip addr show eth1 2>/dev/null | grep -q "inet 220.200.20"; do
    sleep 1
    WAIT=$((WAIT + 1))
    if [ $WAIT -ge $MAX_WAIT ]; then
        echo "ALERTA: eth1 no detectada, continuando con configuración básica..."
        break
    fi
done

# --- CONFIGURACIÓN DE ROUTING ---
ip route del default 2>/dev/null || true
ip route add default via 172.17.0.1 dev eth0

if ip link show eth1 >/dev/null 2>&1; then
    ip route add 220.200.20.0/24 dev eth1 2>/dev/null || true
    ip route add 172.16.50.0/24 via 220.200.20.2 dev eth1 2>/dev/null || true
    ip route add 192.168.100.0/24 via 220.200.20.2 dev eth1 2>/dev/null || true
    ip route add 10.38.32.0/24 via 220.200.20.2 dev eth1 2>/dev/null || true
fi

echo "nameserver 8.8.8.8" > /etc/resolv.conf
# Silenciamos el error de flush que sale por no ser contenedor privilegiado
ip route flush cache 2>/dev/null || true

# --- ARRANQUE GRÁFICO ---
mkdir -p ~/.vnc
echo "password" | vncpasswd -f > ~/.vnc/passwd
chmod 600 ~/.vnc/passwd

export DISPLAY=:1
# Iniciar DBUS
dbus-launch --exit-with-session &

Xvfb :1 -screen 0 1280x800x24 &
sleep 3
startxfce4 &
sleep 2
x11vnc -display :1 -nopw -listen localhost -xkb -forever &

# --- LANZAR noVNC (USANDO WEBSOCKIFY DIRECTAMENTE) ---
echo "Lanzando noVNC en puerto 6080..."
# Este comando mapea el puerto 6080 a la sesión VNC (5900) y sirve los archivos de noVNC
websockify --web /usr/share/novnc/ 6080 localhost:5900
