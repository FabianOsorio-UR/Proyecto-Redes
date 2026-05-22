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
LDAP_URI="ldap://192.168.100.10/"
LDAP_BASE="dc=ejemplo,dc=com"
LDAP_BIND_DN="cn=admin,dc=ejemplo,dc=com"
LDAP_BIND_PW="admin1234"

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
    },
    "DNSOverHTTPS": {
      "Enabled": false,
      "Locked": true
    }
  }
}
EOF
    done
}

ensure_nss_ldap_source() {
    local database="$1"

    if grep -Eq "^${database}:.*(^|[[:space:]])ldap([[:space:]]|$)" /etc/nsswitch.conf; then
        return
    fi

    sed -i -E "s/^(${database}:[[:space:]].*)$/\1 ldap/" /etc/nsswitch.conf
}

configure_ldap_client() {
    cat > /etc/nslcd.conf <<EOF
uid nslcd
gid nslcd
uri $LDAP_URI
base $LDAP_BASE
binddn $LDAP_BIND_DN
bindpw $LDAP_BIND_PW
ssl off
timelimit 5
bind_timelimit 5
EOF
    chmod 600 /etc/nslcd.conf

    ensure_nss_ldap_source passwd
    ensure_nss_ldap_source group
    ensure_nss_ldap_source shadow

    grep -q 'pam_mkhomedir.so' /etc/pam.d/common-session || \
        echo 'session required pam_mkhomedir.so skel=/etc/skel umask=0022' >> /etc/pam.d/common-session

    cat > /etc/sudoers.d/ldap-tecnologia <<'EOF'
%tecnologia ALL=(ALL:ALL) ALL
EOF
    chmod 440 /etc/sudoers.d/ldap-tecnologia

    pkill nslcd 2>/dev/null || true
    nslcd
}

LAN_IF="$(ip -o -4 addr show | awk '/220\.200\.20\./ {print $2; exit}')"
ip route del default 2>/dev/null || true
if [ -n "$LAN_IF" ]; then
    ip route add default via "$PROXY_GW" dev "$LAN_IF" 2>/dev/null || true
    ip route add "$DOCKER_HOST_NET" via "$DOCKER_HOST_GW" dev "$LAN_IF" 2>/dev/null || true
    ip route add 192.168.100.0/24 via 220.200.20.1 dev "$LAN_IF" 2>/dev/null || true
    ip route add 172.16.50.0/24 via "$PROXY_GW" dev "$LAN_IF" 2>/dev/null || true
    ip route add 10.38.32.0/24 via 220.200.20.1 dev "$LAN_IF" 2>/dev/null || true
fi
echo "nameserver 172.16.50.20" > /etc/resolv.conf
install_lab_ca
configure_ldap_client

# --- 4. ARRANQUE DE SERVICIOS GRÁFICOS ---
mkdir -p /tmp/.X11-unix
Xvfb :1 -ac -screen 0 1280x800x24 &
sleep 2

export DISPLAY=:1
dbus-launch --exit-with-session &

x11vnc -display :1 -nopw -listen localhost -xkb -forever &
websockify --web /usr/share/novnc/ 8080 localhost:5900 &
sleep 2

# --- 5. LOGIN PAM/LDAP POR TERMINAL ---
# DISPLAY fijo para todos los shells de login, y auto-arranque de xfce4
echo 'export DISPLAY=:1' >> /etc/profile
echo '
if [ -n "$DISPLAY" ] && [ "$(id -u)" != "0" ] && [ ! -f /tmp/xfce-started ]; then
    touch /tmp/xfce-started
    startxfce4 &
fi
' >> /etc/profile

# Script de login — autentica directo contra LDAP con ldapwhoami
cat > /usr/local/bin/login-pc1.sh <<'LOGIN'
#!/bin/bash
while true; do
    clear
    echo "╔══════════════════════════════════════╗"
    echo "║   LABORATORIO DE REDES — PC1 Kali    ║"
    echo "╚══════════════════════════════════════╝"
    echo ""
    echo -n "PC1-kali login: "
    read USER
    echo -n "Password: "
    read -s PASS
    echo ""

    USER_DN=$(timeout 5 ldapsearch -x -H ldap://192.168.100.10 \
      -b "dc=ejemplo,dc=com" \
      -D "cn=admin,dc=ejemplo,dc=com" -w admin1234 \
      "uid=$USER" dn -LLL 2>/dev/null | grep "^dn:" | head -1 | sed 's/^dn: //')
    if [ -n "$USER_DN" ] && timeout 5 ldapwhoami -x -H ldap://192.168.100.10 \
      -D "$USER_DN" -w "$PASS" >/dev/null 2>&1; then
        clear
        echo "Bienvenido, $USER. Iniciando escritorio..."
        rm -f /tmp/xfce-started 2>/dev/null
        # Shell interactivo — al hacer exit vuelve al prompt de login
        su - "$USER"
        clear
        echo "Sesión cerrada. Presione Enter para continuar."
        read
    fi
    echo ""
    echo "Credenciales incorrectas."
    sleep 2
done
LOGIN
chmod +x /usr/local/bin/login-pc1.sh

xterm -display :1 -fullscreen -fg white -bg black -e /usr/local/bin/login-pc1.sh &

# --- 6. NGINX ---
echo "------------------------------------------------"
echo "PC1 con LOGIN LDAP listo en puerto 6080"
echo "Acceso Web -> Usuario: $WEB_USER / Pass: $WEB_PASS"
echo "------------------------------------------------"
nginx -g "daemon off;"
