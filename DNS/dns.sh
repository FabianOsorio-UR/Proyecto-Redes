#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# DNS seguro BIND9 - MASTER / SLAVE
# Proyecto de ciberseguridad
#
# - NO crea redes Docker.
# - Usa redes ya creadas por el firewall.
# - Fuerza gateway .1 para NO saltarse el firewall.
# ============================================================

LAB_DIR="$PWD/dns-lab-secure"
IMAGE_NAME="bind9-secure-lab:1.0"

# ============================================================
# REDES DOCKER YA EXISTENTES
# ============================================================

PUBLIC_NET_NAME="${PUBLIC_NET_NAME:-}"
PRIVATE_NET_NAME="${PRIVATE_NET_NAME:-}"

if [ -z "$PUBLIC_NET_NAME" ] || [ -z "$PRIVATE_NET_NAME" ]; then
  echo "ERROR: Debes indicar los nombres de las redes Docker."
  echo ""
  echo "Primero revisa:"
  echo "docker network ls"
  echo ""
  echo "Luego ejecuta:"
  echo "PUBLIC_NET_NAME=red_dmz PRIVATE_NET_NAME=red_privada bash dns.sh"
  exit 1
fi

# ============================================================
# IPs DEL PROYECTO
# ============================================================

# DMZ pública
WEB_IP="172.16.50.10"
DNS_SLAVE_PUBLIC_IP="172.16.50.20"
MAIL_RELAY_IP="172.16.50.30"

# Red interna
DNS_MASTER_PRIVATE_IP="192.168.100.20"
DNS_SLAVE_PRIVATE_IP="192.168.100.21"

FILE_SERVER_IP="192.168.100.30"
LDAP_SERVER_IP="192.168.100.10"

# ============================================================
# GATEWAYS DEL FIREWALL
# IMPORTANTE:
# TODO debe salir por .1
# ============================================================

DNS_MASTER_GATEWAY="192.168.100.1"
DNS_SLAVE_GATEWAY="172.16.50.1"

# ============================================================
# ACL DNS
# ============================================================

ALLOWED_ACL="172.16.50.0/24; 192.168.100.0/24; 192.168.110.0/24; 220.200.20.0/24;"

# ============================================================
# VALIDACIÓN DOCKER
# ============================================================

echo "[1/10] Verificando Docker..."

if ! command -v docker >/dev/null 2>&1; then
  echo "ERROR: Docker no está instalado."
  exit 1
fi

if ! docker info >/dev/null 2>&1; then
  echo "ERROR: Docker no está corriendo."
  exit 1
fi

# ============================================================
# LIMPIEZA
# ============================================================

echo "[2/10] Limpiando contenedores DNS anteriores..."

docker rm -f dns-master dns-slave >/dev/null 2>&1 || true

rm -rf "$LAB_DIR"

mkdir -p "$LAB_DIR/master"
mkdir -p "$LAB_DIR/slave"

# ============================================================
# DOCKERFILE
# ============================================================

echo "[3/10] Creando imagen Docker con BIND9..."

cat > "$LAB_DIR/Dockerfile" <<'EOF'
FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y bind9 bind9utils dnsutils iproute2 procps ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN mkdir -p /var/cache/bind /var/log/named /run/named \
    && chown -R bind:bind /var/cache/bind /var/log/named /run/named

CMD ["named", "-g", "-c", "/etc/bind/named.conf", "-u", "bind"]
EOF

docker build -t "$IMAGE_NAME" "$LAB_DIR" >/dev/null

# ============================================================
# VALIDAR REDES
# ============================================================

echo "[4/10] Verificando redes Docker..."

if ! docker network inspect "$PUBLIC_NET_NAME" >/dev/null 2>&1; then
  echo "ERROR: No existe red pública: $PUBLIC_NET_NAME"
  exit 1
fi

if ! docker network inspect "$PRIVATE_NET_NAME" >/dev/null 2>&1; then
  echo "ERROR: No existe red privada: $PRIVATE_NET_NAME"
  exit 1
fi

# ============================================================
# DNS MASTER
# ============================================================

echo "[5/10] Generando configuración DNS MASTER..."

cat > "$LAB_DIR/master/named.conf" <<EOF
options {
    directory "/var/cache/bind";

    listen-on { any; };
    listen-on-v6 { none; };

    allow-query { ${ALLOWED_ACL} };

    # Evitar Open Resolver
    allow-recursion { none; };
    allow-query-cache { none; };
    recursion no;

    # Bloqueo global AXFR
    allow-transfer { none; };

    # Anti fingerprinting
    version "not disclosed";
    hostname "hidden";
    server-id none;

    # DNSSEC
    dnssec-validation auto;

    max-cache-ttl 3600;
    max-ncache-ttl 300;

    # Reduce amplificación
    minimal-responses yes;
    max-udp-size 512;

    # Rate limit
    rate-limit {
        responses-per-second 5;
        window 5;
        slip 2;
    };
};

logging {
    channel dns_log {
        file "/var/log/named/dns.log" versions 5 size 10m;
        severity info;
        print-time yes;
        print-severity yes;
        print-category yes;
    };

    category default { dns_log; };
    category queries { dns_log; };
    category security { dns_log; };
    category xfer-out { dns_log; };
    category notify { dns_log; };
};

zone "eltiempo.com" {
    type master;
    file "/etc/bind/db.eltiempo.com";

    allow-transfer { ${DNS_SLAVE_PRIVATE_IP}; };
    also-notify { ${DNS_SLAVE_PRIVATE_IP}; };
};

zone "micorreo.com" {
    type master;
    file "/etc/bind/db.micorreo.com";

    allow-transfer { ${DNS_SLAVE_PRIVATE_IP}; };
    also-notify { ${DNS_SLAVE_PRIVATE_IP}; };
};

zone "misarchivos.com" {
    type master;
    file "/etc/bind/db.misarchivos.com";

    allow-transfer { none; };
};
EOF

# ============================================================
# ZONA ELTIEMPO
# ============================================================

cat > "$LAB_DIR/master/db.eltiempo.com" <<EOF
\$TTL 604800

@ IN SOA dns-master.eltiempo.com. admin.eltiempo.com. (
    2026052001
    604800
    86400
    2419200
    604800 )

@           IN NS dns-master.eltiempo.com.
@           IN NS dns-slave.eltiempo.com.

dns-master  IN A  ${DNS_MASTER_PRIVATE_IP}
dns-slave   IN A  ${DNS_SLAVE_PUBLIC_IP}

@           IN A  ${WEB_IP}
www         IN A  ${WEB_IP}
EOF

# ============================================================
# ZONA CORREO
# ============================================================

cat > "$LAB_DIR/master/db.micorreo.com" <<EOF
\$TTL 604800

@ IN SOA dns-master.micorreo.com. admin.micorreo.com. (
    2026052001
    604800
    86400
    2419200
    604800 )

@           IN NS dns-master.micorreo.com.
@           IN NS dns-slave.micorreo.com.

@           IN MX 10 mail.micorreo.com.

dns-master  IN A ${DNS_MASTER_PRIVATE_IP}
dns-slave   IN A ${DNS_SLAVE_PUBLIC_IP}

@           IN A ${MAIL_RELAY_IP}
www         IN A ${MAIL_RELAY_IP}
mail        IN A ${MAIL_RELAY_IP}
relay       IN A ${MAIL_RELAY_IP}
EOF

# ============================================================
# ZONA ARCHIVOS + LDAP
# ============================================================

cat > "$LAB_DIR/master/db.misarchivos.com" <<EOF
\$TTL 604800

@ IN SOA dns-master.misarchivos.com. admin.misarchivos.com. (
    2026052001
    604800
    86400
    2419200
    604800 )

@           IN NS dns-master.misarchivos.com.

dns-master  IN A ${DNS_MASTER_PRIVATE_IP}

@           IN A ${FILE_SERVER_IP}
www         IN A ${FILE_SERVER_IP}
files       IN A ${FILE_SERVER_IP}

ldap        IN A ${LDAP_SERVER_IP}
EOF

# ============================================================
# DNS SLAVE
# ============================================================

echo "[6/10] Generando configuración DNS SLAVE..."

cat > "$LAB_DIR/slave/named.conf" <<EOF
options {
    directory "/var/cache/bind";

    listen-on { any; };
    listen-on-v6 { none; };

    allow-query { ${ALLOWED_ACL} };

    allow-recursion { none; };
    allow-query-cache { none; };
    recursion no;

    allow-transfer { none; };

    version "not disclosed";
    hostname "hidden";
    server-id none;

    minimal-responses yes;
    max-udp-size 512;

    rate-limit {
        responses-per-second 5;
        window 5;
        slip 2;
    };
};

logging {
    channel dns_log {
        file "/var/log/named/dns.log" versions 5 size 10m;
        severity info;
        print-time yes;
        print-severity yes;
        print-category yes;
    };

    category default { dns_log; };
    category queries { dns_log; };
    category security { dns_log; };
    category xfer-in { dns_log; };
    category notify { dns_log; };
};

zone "eltiempo.com" {
    type slave;

    masters { ${DNS_MASTER_PRIVATE_IP}; };

    file "/var/cache/bind/db.eltiempo.com";
};

zone "micorreo.com" {
    type slave;

    masters { ${DNS_MASTER_PRIVATE_IP}; };

    file "/var/cache/bind/db.micorreo.com";
};
EOF

# ============================================================
# LEVANTAR CONTENEDORES
# ============================================================

echo "[7/10] Levantando contenedores DNS..."

docker run -d \
  --name dns-master \
  --cap-add NET_ADMIN \
  --network "$PRIVATE_NET_NAME" \
  --ip "$DNS_MASTER_PRIVATE_IP" \
  -v "$LAB_DIR/master/named.conf:/etc/bind/named.conf:ro" \
  -v "$LAB_DIR/master/db.eltiempo.com:/etc/bind/db.eltiempo.com:ro" \
  -v "$LAB_DIR/master/db.micorreo.com:/etc/bind/db.micorreo.com:ro" \
  -v "$LAB_DIR/master/db.misarchivos.com:/etc/bind/db.misarchivos.com:ro" \
  "$IMAGE_NAME" >/dev/null

docker run -d \
  --name dns-slave \
  --cap-add NET_ADMIN \
  --network "$PUBLIC_NET_NAME" \
  --ip "$DNS_SLAVE_PUBLIC_IP" \
  -v "$LAB_DIR/slave/named.conf:/etc/bind/named.conf:ro" \
  "$IMAGE_NAME" >/dev/null

# Conecta slave a la red privada
docker network connect \
  --ip "$DNS_SLAVE_PRIVATE_IP" \
  "$PRIVATE_NET_NAME" \
  dns-slave

sleep 5

# ============================================================
# GATEWAYS FIREWALL
# ============================================================

echo "[8/10] Configurando gateways firewall (.1)..."

# MASTER
docker exec dns-master bash -c "ip route del default || true"

docker exec dns-master bash -c \
"ip route add default via ${DNS_MASTER_GATEWAY} dev eth0 || true"

# SLAVE
docker exec dns-slave bash -c "ip route del default || true"

docker exec dns-slave bash -c \
"ip route add default via ${DNS_SLAVE_GATEWAY} dev eth0 || true"

echo "--- Rutas dns-master ---"
docker exec dns-master ip route

echo "--- Rutas dns-slave ---"
docker exec dns-slave ip route

# ============================================================
# VALIDACIÓN
# ============================================================

echo "[9/10] Validando configuración..."

docker exec dns-master named-checkconf /etc/bind/named.conf

docker exec dns-master named-checkzone \
eltiempo.com /etc/bind/db.eltiempo.com >/dev/null

docker exec dns-master named-checkzone \
micorreo.com /etc/bind/db.micorreo.com >/dev/null

docker exec dns-master named-checkzone \
misarchivos.com /etc/bind/db.misarchivos.com >/dev/null

docker exec dns-slave named-checkconf /etc/bind/named.conf

sleep 5

# ============================================================
# PRUEBAS
# ============================================================

echo "[10/10] Pruebas DNS..."

echo ""
echo "--- WEB ---"
docker exec dns-master dig +short \
@${DNS_MASTER_PRIVATE_IP} www.eltiempo.com

echo "--- CORREO ---"
docker exec dns-master dig +short \
@${DNS_MASTER_PRIVATE_IP} micorreo.com

echo "--- ARCHIVOS ---"
docker exec dns-master dig +short \
@${DNS_MASTER_PRIVATE_IP} misarchivos.com

echo "--- LDAP ---"
docker exec dns-master dig +short \
@${DNS_MASTER_PRIVATE_IP} ldap.misarchivos.com

echo "--- SLAVE WEB ---"
docker exec dns-slave dig +short \
@${DNS_SLAVE_PUBLIC_IP} www.eltiempo.com

echo ""
echo "============================================================"
echo "DNS MASTER : ${DNS_MASTER_PRIVATE_IP}"
echo "DNS SLAVE  : ${DNS_SLAVE_PUBLIC_IP}"
echo ""
echo "Gateway MASTER -> ${DNS_MASTER_GATEWAY}"
echo "Gateway SLAVE  -> ${DNS_SLAVE_GATEWAY}"
echo ""
echo "Flujo esperado:"
echo "PC1 -> DNS -> www.eltiempo.com -> WEB"
echo ""
echo "PC1 debe usar:"
echo "DNS     : ${DNS_MASTER_PRIVATE_IP}"
echo "Gateway : 192.168.110.1"
echo ""
echo "TODO el tráfico pasa por el firewall .1"
echo "============================================================"
