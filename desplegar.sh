#!/bin/bash

# 1. Limpieza de seguridad
echo "Cerrando laboratorios previos..."
docker rm -f PC1 PC2 2>/dev/null
docker network rm red_final 2>/dev/null

# 2. Recreación de la infraestructura de red
echo "Configurando red 220.200.20.0/24..."
docker network create --subnet=220.200.20.0/24 --gateway=220.200.20.1 red_final

# 3. Lanzamiento de PC1 (Kali)
echo "Lanzando PC1 - Kali (.20)..."
docker run -itd --name PC1 --network red_final --ip 220.200.20.20 -p 5901:5901 pc1-kali-final

# 4. Lanzamiento de PC2 (Ubuntu)
# Mapeamos el puerto 6081 para el navegador (noVNC)
echo "Lanzando PC2 - Ubuntu (.30)..."
docker run -itd --name PC2 --network red_final --ip 220.200.20.30 -p 5902:5901 -p 6081:6080 pc2-ubuntu-final

echo "------------------------------------------------"
echo "¡Despliegue completado con éxito!"
echo "PC1 (VNC): localhost:5901"
echo "PC2 (Navegador): http://localhost:6081/vnc.html"
echo "------------------------------------------------"
