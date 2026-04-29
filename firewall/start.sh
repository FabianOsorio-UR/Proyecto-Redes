#!/bin/bash

# Habilitar el reenvío de paquetes a nivel de Kernel
sysctl -w net.ipv4.ip_forward=1

echo "Cargando reglas de nftables..."
nft -f /etc/nftables.conf

echo "Firewall operativo. Interfaces configuradas."
# Mantener vivo el contenedor
tail -f /dev/null
