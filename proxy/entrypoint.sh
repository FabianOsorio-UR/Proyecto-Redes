#!/bin/sh
set -eu

FW_LAN="220.200.20.1"
PROXY_IP="220.200.20.10"
LAN_NET="220.200.20.0/24"
FILE_SRV="192.168.100.30"
LAN_IF="$(ip -o -4 addr show | awk '/220\.200\.20\./ {print $2; exit}')"

if [ -n "$LAN_IF" ]; then
    ip route del default 2>/dev/null || true
    ip route add default via "$FW_LAN" dev "$LAN_IF" 2>/dev/null || true
fi

sysctl -w net.ipv4.ip_forward=1 >/dev/null 2>&1 || true

# No SNATear tráfico privado directo hacia LDAP/mail — las PCs deben llegar con su IP real.
iptables -t nat -A POSTROUTING -s "$LAN_NET" -d 192.168.100.0/24 -o "$LAN_IF" -j RETURN 2>/dev/null || true

# El DNS de las PCs entrega misarchivos.com como la IP del proxy. Pasar los
# puertos web hacia Nextcloud conserva la terminacion TLS en el File Server.
for port in 80 443; do
    iptables -t nat -C PREROUTING -i "$LAN_IF" -d "$PROXY_IP" -p tcp --dport "$port" \
        -j DNAT --to-destination "$FILE_SRV:$port" 2>/dev/null || \
        iptables -t nat -A PREROUTING -i "$LAN_IF" -d "$PROXY_IP" -p tcp --dport "$port" \
            -j DNAT --to-destination "$FILE_SRV:$port"
    iptables -t nat -C POSTROUTING -s "$LAN_NET" -d "$FILE_SRV" -p tcp --dport "$port" \
        -o "$LAN_IF" -j SNAT --to-source "$PROXY_IP" 2>/dev/null || \
        iptables -t nat -I POSTROUTING 1 -s "$LAN_NET" -d "$FILE_SRV" -p tcp --dport "$port" \
            -o "$LAN_IF" -j SNAT --to-source "$PROXY_IP"
done

iptables -t nat -C POSTROUTING -s "$LAN_NET" ! -d "$LAN_NET" -o "$LAN_IF" -j SNAT --to-source "$PROXY_IP" 2>/dev/null || \
    iptables -t nat -A POSTROUTING -s "$LAN_NET" ! -d "$LAN_NET" -o "$LAN_IF" -j SNAT --to-source "$PROXY_IP"

exec nginx -g "daemon off;"
