#!/bin/sh
set -eu

FW_LAN="220.200.20.1"
PROXY_IP="220.200.20.10"
LAN_NET="220.200.20.0/24"
LAN_IF="$(ip -o -4 addr show | awk '/220\.200\.20\./ {print $2; exit}')"

if [ -n "$LAN_IF" ]; then
    ip route del default 2>/dev/null || true
    ip route add default via "$FW_LAN" dev "$LAN_IF" 2>/dev/null || true
fi

sysctl -w net.ipv4.ip_forward=1 >/dev/null 2>&1 || true

# No SNATear tráfico hacia redes internas/DMZ — las PCs deben llegar con su IP real
iptables -t nat -A POSTROUTING -s "$LAN_NET" -d 192.168.100.0/24 -o "$LAN_IF" -j RETURN 2>/dev/null || true
iptables -t nat -A POSTROUTING -s "$LAN_NET" -d 172.16.50.0/24 -o "$LAN_IF" -j RETURN 2>/dev/null || true

iptables -t nat -C POSTROUTING -s "$LAN_NET" ! -d "$LAN_NET" -o "$LAN_IF" -j SNAT --to-source "$PROXY_IP" 2>/dev/null || \
    iptables -t nat -A POSTROUTING -s "$LAN_NET" ! -d "$LAN_NET" -o "$LAN_IF" -j SNAT --to-source "$PROXY_IP"

exec nginx -g "daemon off;"
