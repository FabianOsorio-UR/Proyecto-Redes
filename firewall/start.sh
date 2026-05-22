#!/bin/bash

# Detectar interfaces dinamicamente basado en las IPs asignadas
# Esto evita que se rompa si Docker cambia el orden de ethX tras un rebuild

for iface in $(ls /sys/class/net/ | grep eth); do
    ip_addr=$(ip -4 addr show $iface 2>/dev/null | grep -oP 'inet \K[0-9.]+')
    if echo "$ip_addr" | grep -q "^220.200.20."; then
        LAN_IF=$iface
    elif echo "$ip_addr" | grep -q "^172.16.50."; then
        DMZ_PUB_IF=$iface
    elif echo "$ip_addr" | grep -q "^192.168.100."; then
        DMZ_PRIV_IF=$iface
    elif echo "$ip_addr" | grep -q "^10.38.32."; then
        WAN_IF=$iface
    fi
done

echo "Interfaces detectadas:"
echo "  LAN:       $LAN_IF"
echo "  DMZ_PUB:   $DMZ_PUB_IF"
echo "  DMZ_PRIV:  $DMZ_PRIV_IF"
echo "  WAN:       $WAN_IF"

# Configurar ruta default hacia el gateway de WAN
if [ -n "$WAN_IF" ]; then
    WAN_GW=$(ip route show dev $WAN_IF | grep -oP 'proto kernel.*src \K[0-9.]+' | head -1)
    if [ -n "$WAN_GW" ]; then
        # El gateway es .1 de la red WAN
        WAN_NET=$(ip -4 addr show $WAN_IF | grep -oP 'inet \K[0-9.]+/[0-9]+')
        GW_BASE=$(echo $WAN_NET | cut -d. -f1-3)
        DEFAULT_GW="${GW_BASE}.1"
        echo "Configurando ruta default via $DEFAULT_GW por $WAN_IF"
        ip route del default 2>/dev/null || true
        ip route add default via $DEFAULT_GW dev $WAN_IF 2>/dev/null || true
    fi
fi

# Generar nftables.conf con interfaces correctas
sed -e "s/define DMZ_PRIV_IF.*/define DMZ_PRIV_IF     = $DMZ_PRIV_IF/" \
    -e "s/define DMZ_PUB_IF.*/define DMZ_PUB_IF      = $DMZ_PUB_IF/" \
    -e "s/define LAN_IF.*/define LAN_IF          = $LAN_IF/" \
    -e "s/define WAN_IF.*/define WAN_IF          = $WAN_IF/" \
    /etc/nftables.conf.template > /etc/nftables.conf

echo "nftables.conf generado con interfaces: LAN=$LAN_IF, WAN=$WAN_IF, DMZ_PUB=$DMZ_PUB_IF, DMZ_PRIV=$DMZ_PRIV_IF"

# Cargar las reglas de nftables
nft -f /etc/nftables.conf

echo "Firewall configurado y activo."
echo "Rutas actuales:"
ip route show

# Mantener el contenedor encendido
tail -f /dev/null
