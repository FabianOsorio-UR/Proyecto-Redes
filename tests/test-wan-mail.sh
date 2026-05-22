#!/bin/bash

ERRORS=0
LOG_DIR="./tests/logs"

mkdir -p "$LOG_DIR"
chmod 755 "$LOG_DIR"

cleanup() {
  docker rm -f wan-test >/dev/null 2>&1 || true
}

run_ok_test() {
  NAME="$1"
  CMD="$2"
  PATTERN="$3"
  LOG="$4"

  echo ""
  echo "$NAME"

  eval "$CMD" > "$LOG" 2>&1

  if grep -q "$PATTERN" "$LOG"; then
    echo "[OK] $NAME"
  else
    echo "[ERROR] $NAME"
    cat "$LOG"
    ERRORS=$((ERRORS+1))
  fi
}

run_block_test() {
  NAME="$1"
  CMD="$2"
  LOG="$3"

  echo ""
  echo "$NAME"

  eval "$CMD" > "$LOG" 2>&1

  if grep -q "succeeded" "$LOG" || grep -q "open" "$LOG"; then
    echo "[ERROR] no se bloqueo como se esperaba: $NAME"
    cat "$LOG"
    ERRORS=$((ERRORS+1))
  else
    echo "[OK] bloqueo esperado: $NAME"
  fi
}

run_fail_policy_test() {
  NAME="$1"
  CMD="$2"
  PATTERN="$3"
  LOG="$4"

  echo ""
  echo "$NAME"

  eval "$CMD" > "$LOG" 2>&1

  if grep -q "$PATTERN" "$LOG"; then
    echo "[OK] fallo esperado: $NAME"
  else
    echo "[ERROR] no fallo como se esperaba: $NAME"
    cat "$LOG"
    ERRORS=$((ERRORS+1))
  fi
}

echo "=================================================="
echo " TEST WAN -> MAIL RELAY / MAIL SERVER"
echo "=================================================="

echo ""
echo "[1/8] Preparando entorno WAN"
cleanup

docker run -d \
  --name wan-test \
  --network firewall_wan_net \
  --cap-add NET_ADMIN \
  debian:12 sleep infinity >/dev/null 2>&1

if [ $? -eq 0 ]; then
  echo "[OK] contenedor wan-test creado"
else
  echo "[ERROR] no se pudo crear wan-test"
  exit 1
fi

echo ""
echo "[2/8] Instalando herramientas en wan-test"

docker exec wan-test bash -c "apt update >/dev/null 2>&1 && apt install -y iproute2 netcat-openbsd swaks >/dev/null 2>&1"

if [ $? -eq 0 ]; then
  echo "[OK] herramientas instaladas"
else
  echo "[ERROR] no se pudieron instalar herramientas en wan-test"
  cleanup
  exit 1
fi

echo ""
echo "[3/8] Forzando gateway WAN por firewall"

docker exec wan-test bash -c "ip route del default || true"
docker exec wan-test bash -c "ip route add default via 10.38.32.2 dev eth0 || true"
docker exec wan-test bash -c "ip route del 172.16.50.0/24 via 10.38.32.254 dev eth0 || true"
docker exec wan-test bash -c "ip route del 192.168.100.0/24 via 10.38.32.254 dev eth0 || true"

docker exec wan-test bash -c "ip route" > "$LOG_DIR/test-wan-routes.log" 2>&1

if grep -q "10.38.32.254" "$LOG_DIR/test-wan-routes.log"; then
  echo "[ERROR] wan-test todavia tiene rutas por .254"
  cat "$LOG_DIR/test-wan-routes.log"
  ERRORS=$((ERRORS+1))
else
  echo "[OK] wan-test no usa rutas .254"
fi

echo ""
echo "[4/8] Verificando ruta WAN -> Mail Relay"

docker exec wan-test bash -c "ip route get 172.16.50.30" > "$LOG_DIR/test-wan-route-relay.log" 2>&1

if grep -q "via 10.38.32.2" "$LOG_DIR/test-wan-route-relay.log"; then
  echo "[OK] WAN llega al Relay usando firewall 10.38.32.2"
else
  echo "[ERROR] WAN no esta usando firewall para llegar al Relay"
  cat "$LOG_DIR/test-wan-route-relay.log"
  ERRORS=$((ERRORS+1))
fi

run_ok_test \
"[5/8] WAN puede llegar al Mail Relay por SMTP 25" \
"docker exec wan-test bash -c \"timeout 5 nc -vz 172.16.50.30 25\"" \
"succeeded" \
"$LOG_DIR/test-wan-relay-25.log"

run_block_test \
"[6/8] WAN no puede usar SMTP Submission 587 del Mail Relay" \
"docker exec wan-test bash -c \"timeout 5 nc -vz 172.16.50.30 587\"" \
"$LOG_DIR/test-wan-relay-587.log"

run_block_test \
"[6/8] WAN no puede llegar directo al Mail Server por SMTP 25" \
"docker exec wan-test bash -c \"timeout 5 nc -vz 192.168.100.40 25\"" \
"$LOG_DIR/test-wan-server-25.log"

run_block_test \
"[6/8] WAN no puede llegar directo al Mail Server por IMAP 143" \
"docker exec wan-test bash -c \"timeout 5 nc -vz 192.168.100.40 143\"" \
"$LOG_DIR/test-wan-server-143.log"

run_ok_test \
"[7/8] WAN puede entregar correo externo valido hacia usuario interno" \
"docker exec wan-test bash -c \"swaks --server 172.16.50.30 --port 25 --from alguien@externo.com --to usuario1@empresa.local --header 'Subject: Prueba WAN valida' --body 'Correo externo valido hacia usuario interno.'\"" \
"250 2.0.0 Ok: queued as" \
"$LOG_DIR/test-wan-valido.log"

run_fail_policy_test \
"[8/8] WAN no puede fingir ser usuario interno @empresa.local" \
"docker exec wan-test bash -c \"swaks --server 172.16.50.30 --port 25 --from usuario1@empresa.local --to usuario2@empresa.local --header 'Subject: Spoofing WAN' --body 'Esto debe ser rechazado.'\"" \
"No se aceptan remitentes internos" \
"$LOG_DIR/test-wan-spoof.log"

run_fail_policy_test \
"[8/8] WAN no puede usar el relay como open relay" \
"docker exec wan-test bash -c \"swaks --server 172.16.50.30 --port 25 --from atacante@externo.com --to victima@gmail.com --header 'Subject: Open relay test' --body 'Esto debe ser rechazado.'\"" \
"Relay access denied" \
"$LOG_DIR/test-wan-open-relay.log"

echo ""
echo "[LIMPIEZA] Eliminando wan-test"
cleanup
echo "[OK] wan-test eliminado"

echo ""
echo "=================================================="
echo " RESUMEN WAN"
echo "=================================================="

if [ "$ERRORS" -eq 0 ]; then
  echo "[OK] Todas las pruebas WAN pasaron correctamente"
  echo "[OK] WAN usa firewall como gateway"
  echo "[OK] WAN -> Relay:25 permitido"
  echo "[OK] WAN -> Relay:587 bloqueado"
  echo "[OK] WAN -> Mail Server:25 bloqueado"
  echo "[OK] WAN -> Mail Server:143 bloqueado"
  echo "[OK] WAN puede entregar correo externo valido"
  echo "[OK] WAN no puede hacer spoofing @empresa.local"
  echo "[OK] WAN no puede usar el relay como open relay"
  exit 0
else
  echo "[ERROR] Fallaron $ERRORS prueba(s) WAN"
  echo "Revisa los logs en $LOG_DIR"
  exit 1
fi
