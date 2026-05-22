#!/bin/bash

PROXY_GW="220.200.20.10"
DOCKER_HOST_GW="220.200.20.254"
DOCKER_HOST_NET="192.168.65.0/24"
LAB_DNS="172.16.50.20"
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

    find /root/.config/mozilla/firefox -maxdepth 1 -type d -name '*.default*' 2>/dev/null | while read -r profile; do
        echo 'user_pref("security.enterprise_roots.enabled", true);' >> "$profile/user.js"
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
    ip route add 192.168.100.0/24 via 220.200.20.1 dev "$LAN_IF" 2>/dev/null || true
    ip route add 10.38.32.0/24 via "$PROXY_GW" dev "$LAN_IF" 2>/dev/null || true
    ip route add "$DOCKER_HOST_NET" via "$DOCKER_HOST_GW" dev "$LAN_IF" 2>/dev/null || true
fi
echo "nameserver $LAB_DNS" > /etc/resolv.conf
ip route flush cache 2>/dev/null || true
install_lab_ca
configure_ldap_client

# --- ARRANQUE DE SERVICIOS ---
mkdir -p ~/.vnc
echo "password" | vncpasswd -f > ~/.vnc/passwd
chmod 600 ~/.vnc/passwd

export DISPLAY=:1
# Iniciar Xvfb con un pequeño delay para asegurar limpieza
Xvfb :1 -ac -screen 0 1280x800x24 &
sleep 3

dbus-launch --exit-with-session &
x11vnc -display :1 -nopw -listen localhost -xkb -forever &
websockify --web /usr/share/novnc/ 6080 localhost:5900 &
sleep 2

# Iniciar el escritorio desde una sesion LDAP, igual que en PC1.
echo 'export DISPLAY=:1' >> /etc/profile
echo '
if [ -n "$DISPLAY" ] && [ "$(id -u)" != "0" ] && [ ! -f /tmp/xfce-started ]; then
    touch /tmp/xfce-started
    startxfce4 &
fi
' >> /etc/profile

cat > /usr/local/bin/login-pc2.sh <<'LOGIN'
#!/bin/bash
while true; do
    clear
    echo "======================================"
    echo "   LABORATORIO DE REDES - PC2 Ubuntu"
    echo "======================================"
    echo ""
    echo -n "PC2-ubuntu login: "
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
        su - "$USER"
        clear
        echo "Sesion cerrada. Presione Enter para continuar."
        read
    fi
    echo ""
    echo "Credenciales incorrectas."
    sleep 2
done
LOGIN
chmod +x /usr/local/bin/login-pc2.sh

xterm -display :1 -fullscreen -fg white -bg black -e /usr/local/bin/login-pc2.sh &

echo "PC2 con LOGIN LDAP listo en puerto 6080"
wait
