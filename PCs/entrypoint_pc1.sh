#!/bin/bash

PROXY_GW="220.200.20.10"
DOCKER_HOST_GW="220.200.20.254"
DOCKER_HOST_NET="192.168.65.0/24"
LAB_DNS="172.16.50.20"
LAB_CA="/usr/local/share/ca-certificates/lab-ca.crt"

install_lab_ca() {
    if [ ! -f "$LAB_CA" ]; then
        echo "CA del laboratorio no montada en $LAB_CA"
        return
    fi

    update-ca-certificates >/dev/null 2>&1 || true

    for firefox_dir in /usr/lib/firefox-esr /usr/lib/firefox; do
        mkdir -p "$firefox_dir/distribution" 2>/dev/null || true
        cat > "$firefox_dir/distribution/policies.json" <<'EOF'
{
  "policies": {
    "Certificates": {
      "ImportEnterpriseRoots": true,
      "Install": [
        "/usr/local/share/ca-certificates/lab-ca.crt"
      ]
    }
  }
}
EOF
    done

    find /root/.config/mozilla/firefox -maxdepth 1 -type d -name '*.default*' 2>/dev/null | while read -r profile; do
        echo 'user_pref("security.enterprise_roots.enabled", true);' >> "$profile/user.js"
    done
}

# --- LIMPIEZA DE EMERGENCIA ---
rm -rf /tmp/.X1-lock /tmp/.X11-unix/X1 /root/.vnc/*.log /root/.vnc/*.pid 2>/dev/null

# Esperar a que alguna interfaz tenga IP LAN
echo "Esperando interfaz LAN..."
MAX_WAIT=30
WAIT=0
while ! ip -o -4 addr show | grep -q "inet 220.200.20"; do
    sleep 1
    WAIT=$((WAIT + 1))
    if [ $WAIT -ge $MAX_WAIT ]; then
        echo "ALERTA: interfaz LAN no detectada, continuando con configuración básica..."
        break
    fi
done
LAN_IF="$(ip -o -4 addr show | awk '/220\.200\.20\./ {print $2; exit}')"
echo "Interfaz LAN detectada: ${LAN_IF:-no encontrada}"

# --- CONFIGURACIÓN DE ROUTING ---
ip route del default 2>/dev/null || true
if [ -n "$LAN_IF" ]; then
    ip route add default via "$PROXY_GW" dev "$LAN_IF" 2>/dev/null || true
    ip route add 172.16.50.0/24 via "$PROXY_GW" dev "$LAN_IF" 2>/dev/null || true
    ip route add 192.168.100.0/24 via "$PROXY_GW" dev "$LAN_IF" 2>/dev/null || true
    ip route add 10.38.32.0/24 via "$PROXY_GW" dev "$LAN_IF" 2>/dev/null || true
    ip route add "$DOCKER_HOST_NET" via "$DOCKER_HOST_GW" dev "$LAN_IF" 2>/dev/null || true
fi

echo "nameserver $LAB_DNS" > /etc/resolv.conf
# Silenciamos el error de flush que sale por no ser contenedor privilegiado
ip route flush cache 2>/dev/null || true
install_lab_ca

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
