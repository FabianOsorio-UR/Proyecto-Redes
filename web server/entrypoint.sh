#!/bin/bash
set -e

# 1. Borramos la ruta por defecto que pone Docker (.254)
ip route del default 2>/dev/null || true

# 2. Agregamos tu contenedor Firewall (.1) como única salida
ip route add default via 172.16.50.1 2>/dev/null || true

# 3. Lanzamos el proceso de Apache en primer plano (fundamental para que el contenedor no muera)
exec httpd -DFOREGROUND