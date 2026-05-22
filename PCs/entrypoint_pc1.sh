#!/bin/bash

# --- 1. CREDENCIALES DE SEGURIDAD ---
echo "Configurando acceso para $WEB_USER..."
htpasswd -bc /etc/nginx/.htpasswd "$WEB_USER" "$WEB_PASS"
chmod 644 /etc/nginx/.htpasswd

# --- 2. CONFIGURACIÓN LIMPIA DE NGINX ---
# Borramos todo lo viejo para que no haya duplicados
rm -rf /etc/nginx/sites-enabled/*
cat <<'EOF' > /etc/nginx/sites-enabled/default
server {
    listen 6080;
    server_name _;

    auth_basic "Laboratorio Protegido - Santiago";
    auth_basic_user_file /etc/nginx/.htpasswd;

    location / {
        proxy_pass http://127.0.0.1:8080/;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host $host;
        proxy_read_timeout 86400;
    }
}
EOF

# --- 3. RUTAS DE RED (Tu config original) ---
PROXY_GW="220.200.20.10"
DOCKER_HOST_GW="220.200.20.254"
DOCKER_HOST_NET="192.168.65.0/24"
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
}

LAN_IF="$(ip -o -4 addr show | awk '/220\.200\.20\./ {print $2; exit}')"
ip route del default 2>/dev/null || true
if [ -n "$LAN_IF" ]; then
    ip route add default via "$PROXY_GW" dev "$LAN_IF" 2>/dev/null || true
    ip route add "$DOCKER_HOST_NET" via "$DOCKER_HOST_GW" dev "$LAN_IF" 2>/dev/null || true
fi
echo "nameserver 172.16.50.20" > /etc/resolv.conf
install_lab_ca

# --- 4. PREPARAR ENTORNO USUARIO LIMITADO ---
USER_HOME="/home/redes20261"
mkdir -p $USER_HOME/.vnc
echo "password" | vncpasswd -f > $USER_HOME/.vnc/passwd
chown -R redes20261:redes20261 $USER_HOME
chmod 600 $USER_HOME/.vnc/passwd

# Crear carpetas de sistema para el entorno gráfico
mkdir -p /tmp/.ICE-unix /tmp/.X11-unix
chmod 1777 /tmp/.ICE-unix /tmp/.X11-unix

# --- 5. ARRANQUE DE SERVICIOS EN SEGUNDO PLANO ---
export DISPLAY=:1
dbus-launch --exit-with-session &
Xvfb :1 -screen 0 1280x800x24 &
sleep 3

# Iniciar escritorio como usuario limitado
su - redes20261 -c "export DISPLAY=:1; startxfce4 &"
sleep 2

# Lanzar VNC (Interno en localhost)
x11vnc -display :1 -nopw -listen localhost -xkb -forever &

# Lanzar Websockify (Interno en puerto 8080)
websockify --web /usr/share/novnc/ 8080 localhost:5900 &
sleep 2

# --- 6. ARRANQUE DE NGINX (JEFE FINAL) ---
echo "------------------------------------------------"
echo "Servidor Protegido Iniciado en puerto 6080"
echo "Usuario: $WEB_USER"
echo "------------------------------------------------"
# Arrancamos Nginx una SOLA VEZ y en primer plano para que el contenedor no se apague
nginx -g "daemon off;"
