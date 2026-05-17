#!/bin/bash

echo "=================================================="
echo "   TEST WAN -> MAIL RELAY SMTP 25"
echo "=================================================="

echo "[1/4] Eliminando contenedor wan-test previo si existe..."
docker rm -f wan-test 2>/dev/null || true

echo "[2/4] Creando contenedor temporal en firewall_wan_net..."
docker run -it --rm \
  --name wan-test \
  --network firewall_wan_net \
  --cap-add NET_ADMIN \
  debian:12 bash -c '
    apt update &&
    apt install -y iproute2 telnet netcat-openbsd &&

    echo ""
    echo "========== CONFIGURACION DE RED =========="
    ip a
    echo ""
    ip route

    echo ""
    echo "========== AGREGANDO RUTA HACIA DMZ PUBLICA =========="
    ip route add 172.16.50.0/24 via 10.38.32.2 || true
    ip route

    echo ""
    echo "========== PRUEBA DE CONECTIVIDAD =========="
    nc -vz 172.16.50.30 25

    echo ""
    echo "=================================================="
    echo " CONTENEDOR WAN LISTO"
    echo "=================================================="
    echo ""
    echo "Prueba mala: spoofing de dominio interno desde WAN"
    echo "--------------------------------------------------"
    echo "telnet 172.16.50.30 25"
    echo "HELO atacante.com"
    echo "MAIL FROM:<usuario1@empresa.local>"
    echo ""
    echo "Resultado esperado:"
    echo "554/553 No se aceptan remitentes internos por SMTP 25 sin autenticacion"
    echo ""
    echo "Prueba buena: externo hacia usuario interno"
    echo "--------------------------------------------------"
    echo "telnet 172.16.50.30 25"
    echo "HELO externo.com"
    echo "MAIL FROM:<alguien@externo.com>"
    echo "RCPT TO:<usuario1@empresa.local>"
    echo "DATA"
    echo "Subject: Prueba WAN valida"
    echo ""
    echo "Correo externo hacia usuario interno."
    echo "."
    echo "QUIT"
    echo ""
    echo "Prueba mala: open relay"
    echo "--------------------------------------------------"
    echo "telnet 172.16.50.30 25"
    echo "HELO atacante.com"
    echo "MAIL FROM:<atacante@externo.com>"
    echo "RCPT TO:<victima@gmail.com>"
    echo ""
    echo "Resultado esperado:"
    echo "Relay access denied"
    echo ""
    bash
  '
