#!/bin/bash

PROXY_GW="220.200.20.10"
FW_LAN="220.200.20.1"
DOCKER_HOST_GW="220.200.20.254"
DOCKER_HOST_NET="192.168.65.0/24"
LAB_DNS="192.168.100.20"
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
# Borrar bloqueos de sesiones previas por si hubo un crash
rm -rf /tmp/.X1-lock /tmp/.X11-unix/X1 /root/.vnc/*.log /root/.vnc/*.pid 2>/dev/null

# Esperar a que alguna interfaz tenga IP LAN asignada
echo "Esperando interfaz LAN..."
MAX_WAIT=30
WAIT=0
while ! ip -o -4 addr show | grep -q "inet 220.200.20"; do
    sleep 1
    WAIT=$((WAIT + 1))
    if [ $WAIT -ge $MAX_WAIT ]; then
        echo "ERROR: interfaz LAN no recibió IP después de ${MAX_WAIT}s"
        break
    fi
done
LAN_IF="$(ip -o -4 addr show | awk '/220\.200\.20\./ {print $2; exit}')"
echo "Interfaz LAN detectada: ${LAN_IF:-no encontrada}"

# --- CONFIGURACIÓN DE ROUTING ---
echo "Configurando routing LAN..."
ip route del default 2>/dev/null || true
if [ -n "$LAN_IF" ]; then
    ip route add default via "$PROXY_GW" dev "$LAN_IF" 2>/dev/null || true
    ip route add 172.16.50.0/24 via "$PROXY_GW" dev "$LAN_IF" 2>/dev/null || true
    ip route add 192.168.100.0/24 via "$FW_LAN" dev "$LAN_IF" 2>/dev/null || true
    ip route add 10.38.32.0/24 via "$PROXY_GW" dev "$LAN_IF" 2>/dev/null || true
    ip route add "$DOCKER_HOST_NET" via "$DOCKER_HOST_GW" dev "$LAN_IF" 2>/dev/null || true
fi
echo "nameserver $LAB_DNS" > /etc/resolv.conf
ip route flush cache 2>/dev/null || true
install_lab_ca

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
