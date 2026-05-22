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

# DNS primario interno  : 192.168.100.20  
# DNS secundario externo: 172.16.50.20    
# Web DMZ publica       : 172.16.50.10    
# Relay correo DMZ      : 172.16.50.30    
# Archivos interno      : 192.168.100.30  

LAB_DIR="$PWD/dns-lab-secure"
IMAGE_NAME="bind9-secure-lab:1.0"

# Redes Docker
PUBLIC_NET_NAME="firewall_dmz_pub_net"
PRIVATE_NET_NAME="firewall_dmz_priv_net"
PUBLIC_SUBNET="172.16.50.0/24"
#PRIVATE_SUBNET="192.168.102.0/24"
PRIVATE_SUBNET="192.168.100.0/24"

# IPs del proyecto
WEB_IP="172.16.50.10"
DNS_SLAVE_PUBLIC_IP="172.16.50.20"
MAIL_RELAY_IP="172.16.50.30"
#DNS_MASTER_PRIVATE_IP="192.168.102.20"
DNS_MASTER_PRIVATE_IP="192.168.100.20"
#DNS_SLAVE_PRIVATE_IP="192.168.102.21"   
DNS_SLAVE_PRIVATE_IP="192.168.100.21"   
#FILE_SERVER_IP="192.168.100.40"          
FILE_SERVER_IP="192.168.100.30"
FILE_PROXY_IP="220.200.20.10"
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

ALLOWED_ACL="172.16.50.0/24; 192.168.100.0/24; 220.200.20.0/24;"

# ============================================================
# VALIDACIÓN DOCKER
# ============================================================

echo "[1/10] Verificando Docker..."
if ! command -v docker >/dev/null 2>&1; then
  echo "ERROR: Docker no está instalado. Instálalo primero: sudo apt install docker.io -y"
  exit 1
fi

if ! docker info >/dev/null 2>&1; then
  echo "ERROR: Docker no está corriendo o tu usuario no tiene permisos."
  echo "Prueba: sudo systemctl start docker"
  echo "O ejecuta este script con sudo."
  exit 1
fi

echo "[2/10] Limpiando contenedores DNS anteriores..."
docker rm -f dns-master dns-slave >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
mkdir -p "$LAB_DIR/master" "$LAB_DIR/slave"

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

echo "[4/10] Verificando redes Docker existentes del firewall..."
if ! docker network inspect "$PUBLIC_NET_NAME" >/dev/null 2>&1; then
  echo "ERROR: No existe la red $PUBLIC_NET_NAME. Levanta primero el firewall."
  exit 1
fi

if ! docker network inspect "$PRIVATE_NET_NAME" >/dev/null 2>&1; then
  echo "ERROR: No existe la red $PRIVATE_NET_NAME. Levanta primero el firewall."
  exit 1
fi


echo "[5/10] Generando configuración segura del DNS MASTER..."
cat > "$LAB_DIR/master/named.conf" <<EOF
options {
    directory "/var/cache/bind";

    # listen-on { 127.0.0.1; ${DNS_MASTER_PRIVATE_IP}; };
    listen-on { any; };
    listen-on-v6 { none; };

    # Evita open resolver
    allow-query { ${ALLOWED_ACL} };
    #allow-recursion { ${ALLOWED_ACL} };
    #allow-query-cache { ${ALLOWED_ACL} };
    #recursion yes;

    # Forwarders para resolver dominios externos no definidos localmente.
    #forwarders { 8.8.8.8; 1.1.1.1; };

    allow-recursion { none; };
    allow-query-cache { none; };
    recursion no;

    # Bloqueo global de transferencia; cada zona define excepciones si aplica.
    allow-transfer { none; };

    # Anti-fingerprinting.
    version "not disclosed";
    hostname "hidden";
    server-id none;

    # Mitigación de cache poisoning.
    dnssec-validation auto;
    max-cache-ttl 3600;
    max-ncache-ttl 300;

    # Reduce superficie de respuesta/amplificación.
    minimal-responses yes;
    max-udp-size 512;

    # Rate limiting básico contra floods/amplificación.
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
    # Esta zona interna NO se transfiere al DNS público secundario.
    allow-transfer { none; };
};
EOF

cat > "$LAB_DIR/master/db.eltiempo.com" <<EOF
\$TTL 604800
@   IN  SOA dns-master.eltiempo.com. admin.eltiempo.com. (
        2026042801 ; Serial
        604800     ; Refresh
        86400      ; Retry
        2419200    ; Expire
        604800 )   ; Negative Cache TTL

@           IN  NS      dns-master.eltiempo.com.
@           IN  NS      dns-slave.eltiempo.com.

dns-master  IN  A       ${DNS_MASTER_PRIVATE_IP}
dns-slave   IN  A       ${DNS_SLAVE_PUBLIC_IP}
www         IN  A       ${WEB_IP}
EOF

cat > "$LAB_DIR/master/db.micorreo.com" <<EOF
\$TTL 604800
@   IN  SOA dns-master.micorreo.com. admin.micorreo.com. (
        2026042801 ; Serial
        604800
        86400
        2419200
        604800 )

@           IN  NS      dns-master.micorreo.com.
@           IN  NS      dns-slave.micorreo.com.
@           IN  MX 10   mail.micorreo.com.

dns-master  IN  A       ${DNS_MASTER_PRIVATE_IP}
dns-slave   IN  A       ${DNS_SLAVE_PUBLIC_IP}
@           IN  A       ${MAIL_RELAY_IP}
www         IN  A       ${MAIL_RELAY_IP}
mail        IN  A       ${MAIL_RELAY_IP}
relay       IN  A       ${MAIL_RELAY_IP}
EOF

cat > "$LAB_DIR/master/db.misarchivos.com" <<EOF
\$TTL 604800
@   IN  SOA dns-master.misarchivos.com. admin.misarchivos.com. (
        2026042801 ; Serial
        604800
        86400
        2419200
        604800 )

@           IN  NS      dns-master.misarchivos.com.

dns-master  IN  A       ${DNS_MASTER_PRIVATE_IP}
@           IN  A       ${FILE_SERVER_IP}
www         IN  A       ${FILE_SERVER_IP}
files       IN  A       ${FILE_SERVER_IP}
ldap        IN  A       192.168.100.10
EOF


echo "[6/10] Generando configuración segura del DNS SLAVE..."
cat > "$LAB_DIR/slave/named.conf" <<EOF
options {
    directory "/var/cache/bind";

    # listen-on { 127.0.0.1; ${DNS_SLAVE_PUBLIC_IP}; ${DNS_SLAVE_PRIVATE_IP}; };
    listen-on { any; };
    listen-on-v6 { none; };

    allow-query { ${ALLOWED_ACL} };
    #allow-recursion { ${ALLOWED_ACL} };
    #allow-query-cache { ${ALLOWED_ACL} };
    #recursion yes;

    #forwarders { 8.8.8.8; 1.1.1.1; };
    allow-recursion { none; };
    allow-query-cache { none; };
    recursion no;

    allow-transfer { none; };

    version "not disclosed";
    hostname "hidden";
    server-id none;

    #dnssec-validation auto;
    #max-cache-ttl 3600;
    #max-ncache-ttl 300;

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

zone "misarchivos.com" {
    type master;
    file "/etc/bind/db.misarchivos.com";
    allow-transfer { none; };
};
EOF

cat > "$LAB_DIR/slave/db.misarchivos.com" <<EOF
\$TTL 604800
@   IN  SOA dns-slave.misarchivos.com. admin.misarchivos.com. (
        2026052201 ; Serial
        604800
        86400
        2419200
        604800 )

@           IN  NS      dns-slave.misarchivos.com.

dns-slave   IN  A       ${DNS_SLAVE_PUBLIC_IP}
@           IN  A       ${FILE_PROXY_IP}
www         IN  A       ${FILE_PROXY_IP}
files       IN  A       ${FILE_PROXY_IP}
EOF


echo "[7/10] Levantando contenedores DNS..."
docker run -d --name dns-master \
  --cap-add NET_ADMIN \
  --network "$PRIVATE_NET_NAME" --ip "$DNS_MASTER_PRIVATE_IP" \
  -v "$LAB_DIR/master/named.conf:/etc/bind/named.conf:ro" \
  -v "$LAB_DIR/master/db.eltiempo.com:/etc/bind/db.eltiempo.com:ro" \
  -v "$LAB_DIR/master/db.micorreo.com:/etc/bind/db.micorreo.com:ro" \
  -v "$LAB_DIR/master/db.misarchivos.com:/etc/bind/db.misarchivos.com:ro" \
  "$IMAGE_NAME" >/dev/null

docker run -d --name dns-slave \
  --cap-add NET_ADMIN \
  --network "$PUBLIC_NET_NAME" --ip "$DNS_SLAVE_PUBLIC_IP" \
  -v "$LAB_DIR/slave/named.conf:/etc/bind/named.conf:ro" \
  -v "$LAB_DIR/slave/db.misarchivos.com:/etc/bind/db.misarchivos.com:ro" \
  "$IMAGE_NAME" >/dev/null

docker network connect --ip "$DNS_SLAVE_PRIVATE_IP" "$PRIVATE_NET_NAME" dns-slave

sleep 5

echo "[8/10] Configurando gateways DNS por el firewall..."
docker exec dns-master bash -c "ip route del default || true"
docker exec dns-master bash -c "ip route add default via ${DNS_MASTER_GATEWAY} dev eth0 || true"
docker exec dns-slave bash -c "ip route del default || true"
docker exec dns-slave bash -c "ip route add default via ${DNS_SLAVE_GATEWAY} dev eth0 || true"

echo "[9/10] Validando configuración dentro de los contenedores..."
docker exec dns-master named-checkconf /etc/bind/named.conf

docker exec dns-master named-checkzone \
eltiempo.com /etc/bind/db.eltiempo.com >/dev/null

docker exec dns-master named-checkzone \
micorreo.com /etc/bind/db.micorreo.com >/dev/null

docker exec dns-master named-checkzone \
misarchivos.com /etc/bind/db.misarchivos.com >/dev/null

docker exec dns-slave named-checkconf /etc/bind/named.conf
docker exec dns-slave named-checkzone \
misarchivos.com /etc/bind/db.misarchivos.com >/dev/null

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

echo "--- SLAVE ARCHIVOS VIA PROXY ---"
docker exec dns-slave dig +short \
@${DNS_SLAVE_PUBLIC_IP} misarchivos.com

echo ""
echo "============================================================"
echo "LAB DNS SEGURO LEVANTADO"
echo "============================================================"
echo "DNS Master: ${DNS_MASTER_PRIVATE_IP}"
echo "DNS Slave : ${DNS_SLAVE_PUBLIC_IP}"
echo ""
echo "Resoluciones esperadas:"
echo "www.eltiempo.com  -> ${WEB_IP}"
echo "micorreo.com      -> ${MAIL_RELAY_IP}"
echo "misarchivos.com   -> ${FILE_SERVER_IP} (DNS master)"
echo "misarchivos.com   -> ${FILE_PROXY_IP} (DNS slave para PCs via proxy)"
echo ""
echo "Pruebas manuales desde Ubuntu host:"
echo "dig @${DNS_MASTER_PRIVATE_IP} www.eltiempo.com"
echo "dig @${DNS_MASTER_PRIVATE_IP} micorreo.com"
echo "dig @${DNS_MASTER_PRIVATE_IP} misarchivos.com"
echo "dig @${DNS_SLAVE_PUBLIC_IP} www.eltiempo.com"
echo "dig @${DNS_SLAVE_PUBLIC_IP} micorreo.com"
echo "dig @${DNS_SLAVE_PUBLIC_IP} misarchivos.com"
echo ""
echo "Logs:"
echo "docker exec -it dns-master tail -f /var/log/named/dns.log"
echo "docker exec -it dns-slave tail -f /var/log/named/dns.log"
echo ""
echo "Seguridad AXFR:"
echo "docker exec -it dns-slave dig axfr eltiempo.com @${DNS_MASTER_PRIVATE_IP}"
echo "docker exec -it dns-slave dig axfr micorreo.com @${DNS_MASTER_PRIVATE_IP}"
echo "docker exec -it dns-slave dig axfr misarchivos.com @${DNS_MASTER_PRIVATE_IP}" 
echo "============================================================"
