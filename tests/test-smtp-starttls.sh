#!/bin/bash

ERRORS=0
LOG_DIR="./tests/logs"

mkdir -p "$LOG_DIR"
chmod 755 "$LOG_DIR"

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

run_fail_test() {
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
echo " TEST SMTP STARTTLS + AUTH"
echo "=================================================="

echo ""
echo "[1/5] Verificando swaks y openssl en PC1 y PC2"

docker exec PC1 bash -c "command -v swaks >/dev/null 2>&1 && command -v openssl >/dev/null 2>&1"
if [ $? -eq 0 ]; then
  echo "[OK] PC1 tiene swaks y openssl"
else
  echo "[ERROR] PC1 no tiene swaks u openssl"
  ERRORS=$((ERRORS+1))
fi

docker exec PC2 bash -c "command -v swaks >/dev/null 2>&1 && command -v openssl >/dev/null 2>&1"
if [ $? -eq 0 ]; then
  echo "[OK] PC2 tiene swaks y openssl"
else
  echo "[ERROR] PC2 no tiene swaks u openssl"
  ERRORS=$((ERRORS+1))
fi

run_ok_test \
"[2/5] PC1 jperez envia a mlopez con STARTTLS" \
"docker exec PC1 bash -c \"swaks --server 172.16.50.30 --port 587 --tls --auth LOGIN --auth-user jperez --auth-password 'lunaakagami@' --from jperez@empresa.local --to mlopez@empresa.local --header 'Subject: Prueba SMTP STARTTLS jperez' --body 'Correo enviado desde PC1 usando swaks, SMTP AUTH LDAP y STARTTLS.'\"" \
"250 2.0.0 Ok: queued as" \
"$LOG_DIR/test-smtp-pc1.log"

run_ok_test \
"[3/5] PC2 mlopez envia a jperez con STARTTLS" \
"docker exec PC2 bash -c \"swaks --server 172.16.50.30 --port 587 --tls --auth LOGIN --auth-user mlopez --auth-password 'bait1234*' --from mlopez@empresa.local --to jperez@empresa.local --header 'Subject: Prueba SMTP STARTTLS mlopez' --body 'Correo enviado desde PC2 usando swaks, SMTP AUTH LDAP y STARTTLS.'\"" \
"250 2.0.0 Ok: queued as" \
"$LOG_DIR/test-smtp-pc2.log"

run_fail_test \
"[4/5] SMTP 587 sin STARTTLS no debe permitir autenticacion" \
"docker exec PC1 bash -c \"swaks --server 172.16.50.30 --port 587 --auth LOGIN --auth-user jperez --auth-password 'lunaakagami@' --from jperez@empresa.local --to mlopez@empresa.local --header 'Subject: Sin TLS' --body 'Este correo debe fallar porque no usa STARTTLS.'\"" \
"Host did not advertise authentication" \
"$LOG_DIR/test-smtp-sin-tls.log"

run_fail_test \
"[5/5] jperez autenticado no puede enviar como mlopez" \
"docker exec PC1 bash -c \"swaks --server 172.16.50.30 --port 587 --tls --auth LOGIN --auth-user jperez --auth-password 'lunaakagami@' --from mlopez@empresa.local --to jperez@empresa.local --header 'Subject: Spoofing bloqueado' --body 'Este correo debe ser rechazado.'\"" \
"Sender address rejected" \
"$LOG_DIR/test-smtp-spoofing.log"

echo ""
echo "=================================================="
echo " RESUMEN SMTP STARTTLS"
echo "=================================================="

if [ "$ERRORS" -eq 0 ]; then
  echo "[OK] Todas las pruebas SMTP pasaron correctamente"
  echo "[OK] SMTP 587 exige STARTTLS antes de autenticar"
  echo "[OK] jperez y mlopez pueden enviar con sus identidades LDAP"
  echo "[OK] el relay bloquea autenticacion sin TLS"
  echo "[OK] el relay bloquea spoofing entre usuarios"
  exit 0
else
  echo "[ERROR] Fallaron $ERRORS prueba(s) SMTP"
  echo "Revisa los logs en $LOG_DIR"
  exit 1
fi
