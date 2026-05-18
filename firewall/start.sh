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

# ── SURICATA IDS ─────────────────────────────────────────────────────────────
echo ""
echo "Iniciando Suricata IDS..."
 
# FIX 1: Eliminar pid viejo si existe (queda de reinicios anteriores)
rm -f /var/run/suricata.pid
 
# FIX 2: Crear directorio y archivo de log para que tail no falle
mkdir -p /var/log/suricata
touch /var/log/suricata/fast.log

cat /etc/suricata/rules/*.rules > /etc/suricata/rules/suricata.rules
cat /etc/snort/rules/*.rules >> /etc/suricata/rules/suricata.rules
echo "Reglas cargadas: $(wc -l < /etc/suricata/rules/suricata.rules) líneas"
 
# FIX 3: Parchear el suricata.yaml que viene instalado con las interfaces
# detectadas dinamicamente. No usamos template propio, editamos el de Suricata.
SURICATA_YAML=/etc/suricata/suricata.yaml
 
# Reemplazar la seccion af-packet con nuestras 4 interfaces
python3 - <<EOF
import re
 
with open("$SURICATA_YAML", "r") as f:
    content = f.read()
 
af_packet_block = """af-packet:
  - interface: $WAN_IF
    cluster-id: 99
    cluster-type: cluster_flow
    defrag: yes
  - interface: $DMZ_PUB_IF
    cluster-id: 98
    cluster-type: cluster_flow
    defrag: yes
  - interface: $LAN_IF
    cluster-id: 97
    cluster-type: cluster_flow
    defrag: yes
  - interface: $DMZ_PRIV_IF
    cluster-id: 96
    cluster-type: cluster_flow
    defrag: yes
"""
 
# Reemplazar bloque af-packet existente
content = re.sub(r'af-packet:.*?(?=\n[a-z])', af_packet_block, content, flags=re.DOTALL)
 
with open("$SURICATA_YAML", "w") as f:
    f.write(content)
 
print("suricata.yaml actualizado con interfaces: $WAN_IF, $DMZ_PUB_IF, $LAN_IF, $DMZ_PRIV_IF")
EOF
 
# Arrancar Suricata en modo daemon monitoreando las 4 interfaces
suricata \
    -c $SURICATA_YAML \
    --af-packet=$WAN_IF \
    --af-packet=$DMZ_PUB_IF \
    --af-packet=$LAN_IF \
    --af-packet=$DMZ_PRIV_IF \
    -D \
    --pidfile /var/run/suricata.pid 2>&1
 
# Esperar a que Suricata arranque y cree sus logs
sleep 3
 
echo "Suricata IDS activo en: $WAN_IF | $DMZ_PUB_IF | $LAN_IF | $DMZ_PRIV_IF"
echo ""
echo "======================================================"
echo "  SERVICIOS ACTIVOS"
echo "  [*] nftables  — Firewall"
echo "  [*] Suricata  — IDS"
echo ""
echo "  Ver alertas:"
echo "  docker exec fw-ubuntu tail -f /var/log/suricata/fast.log"
echo "======================================================"
 
# Mantener el contenedor encendido mostrando alertas en tiempo real
tail -f /var/log/suricata/fast.log
