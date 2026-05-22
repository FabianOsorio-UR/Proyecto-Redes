#!/bin/bash
# Modificar la tabla de rutas interna desde adentro
ip route del default
ip route add default via 192.168.100.1

# Cederle el control al entrypoint original de la imagen de Osixia
exec /container/tool/run "$@"
