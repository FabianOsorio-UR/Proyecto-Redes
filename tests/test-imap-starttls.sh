#!/bin/bash

ERRORS=0
LOG_DIR="./tests/logs"

mkdir -p "$LOG_DIR"
chmod 755 "$LOG_DIR"

run_imap_test() {
  NAME="$1"
  CONTAINER="$2"
  USERNAME="$3"
  PASSWORD="$4"
  LOG="$5"

  echo ""
  echo "$NAME"

  docker exec -i "$CONTAINER" bash -c "openssl s_client -starttls imap -connect 192.168.100.40:143 -quiet" > "$LOG" 2>&1 <<EOF
a login $USERNAME $PASSWORD
b select INBOX
c fetch 1:* envelope
d logout
EOF

  if grep -q "a OK Logged in" "$LOG" && grep -q "b OK" "$LOG"; then
    echo "[OK] $NAME"
  else
    echo "[ERROR] $NAME"
    cat "$LOG"
    ERRORS=$((ERRORS+1))
  fi
}

echo "=================================================="
echo " TEST IMAP STARTTLS"
echo "=================================================="

echo ""
echo "[1/5] Verificando openssl en PC1 y PC2"

docker exec PC1 bash -c "command -v openssl >/dev/null 2>&1"
if [ $? -eq 0 ]; then
  echo "[OK] PC1 tiene openssl"
else
  echo "[ERROR] PC1 no tiene openssl"
  ERRORS=$((ERRORS+1))
fi

docker exec PC2 bash -c "command -v openssl >/dev/null 2>&1"
if [ $? -eq 0 ]; then
  echo "[OK] PC2 tiene openssl"
else
  echo "[ERROR] PC2 no tiene openssl"
  ERRORS=$((ERRORS+1))
fi

echo ""
echo "[2/5] Verificando conectividad PC1 -> Mail Server:143"

docker exec PC1 bash -c "timeout 5 nc -vz 192.168.100.40 143" > "$LOG_DIR/test-imap-pc1-connect.log" 2>&1

if grep -q "succeeded" "$LOG_DIR/test-imap-pc1-connect.log"; then
  echo "[OK] PC1 alcanza Mail Server:143"
else
  echo "[ERROR] PC1 no alcanza Mail Server:143"
  cat "$LOG_DIR/test-imap-pc1-connect.log"
  ERRORS=$((ERRORS+1))
fi

echo ""
echo "[3/5] Verificando conectividad PC2 -> Mail Server:143"

docker exec PC2 bash -c "timeout 5 nc -vz 192.168.100.40 143" > "$LOG_DIR/test-imap-pc2-connect.log" 2>&1

if grep -q "succeeded" "$LOG_DIR/test-imap-pc2-connect.log"; then
  echo "[OK] PC2 alcanza Mail Server:143"
else
  echo "[ERROR] PC2 no alcanza Mail Server:143"
  cat "$LOG_DIR/test-imap-pc2-connect.log"
  ERRORS=$((ERRORS+1))
fi

run_imap_test \
"[4/5] PC1 usuario1 lee INBOX con IMAP STARTTLS" \
"PC1" \
"usuario1" \
"user1mail2026" \
"$LOG_DIR/test-imap-user1.log"

run_imap_test \
"[5/5] PC2 usuario2 lee INBOX con IMAP STARTTLS" \
"PC2" \
"usuario2" \
"user2mail2026" \
"$LOG_DIR/test-imap-user2.log"

echo ""
echo "=================================================="
echo " RESUMEN IMAP STARTTLS"
echo "=================================================="

if [ "$ERRORS" -eq 0 ]; then
  echo "[OK] Todas las pruebas IMAP pasaron correctamente"
  echo "[OK] IMAP 143 acepta STARTTLS"
  echo "[OK] usuario1 puede leer su buzon"
  echo "[OK] usuario2 puede leer su buzon"
  exit 0
else
  echo "[ERROR] Fallaron $ERRORS prueba(s) IMAP"
  echo "Revisa los logs en $LOG_DIR"
  exit 1
fi
