#!/bin/bash
#Iniciar redes y contenedor
docker-compose up --build -d

# Cargar las reglas de nftables
nft -f /etc/nftables.conf

# Mantener el contenedor vivo
tail -f /dev/null

