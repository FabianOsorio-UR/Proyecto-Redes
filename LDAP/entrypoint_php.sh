#!/bin/bash

# Modificar la tabla de rutas interna desde adentro
ip route del default
ip route add default via 192.168.100.1

# Instalar ping antes de ceder el control al servicio principal
apt-get update && apt-get install -y iputils-ping

# Cederle el control al entrypoint original de phpLDAPadmin
exec /container/tool/run "$@"
