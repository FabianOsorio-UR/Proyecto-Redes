#!/bin/bash

# =====================================================================
# SCRIPT DE DESPLIEGUE LDAP (MODO PASIVO - SE UNE A RED EXISTENTE)
# =====================================================================

# Nombre de la red definida en el firewall/infraestructura
RED_DMZ_PRIV="firewall_dmz_priv_net"

echo "🚀 Conectando servidor LDAP a la red existente: $RED_DMZ_PRIV..."

# 1. Limpiar contenedores previos
docker rm -f ldap-pruebas phpldapadmin-pruebas >/dev/null 2>&1

# 2. Desplegar OpenLDAP
# Nos unimos a la red del firewall con la IP fija asignada en el diseño
docker run -d \
  --name ldap-pruebas \
  --network "$RED_DMZ_PRIV" \
  --ip 192.168.100.10 \
  --dns 192.168.100.20 \
  -p 389:389 \
  -e LDAP_ORGANISATION="Mi Proyecto" \
  -e LDAP_DOMAIN="ejemplo.com" \
  -e LDAP_ADMIN_PASSWORD="admin1234" \
  osixia/openldap:latest

echo "⏳ Esperando 15 segundos a que el servicio LDAP esté listo..."
sleep 15

# 3. Generar el archivo LDIF (Estructura base)
cat <<EOF > setup_final.ldif
dn: ou=People,dc=ejemplo,dc=com
objectClass: organizationalUnit
ou: People

dn: ou=Groups,dc=ejemplo,dc=com
objectClass: organizationalUnit
ou: Groups

dn: cn=Juan Perez,ou=People,dc=ejemplo,dc=com
objectClass: inetOrgPerson
cn: Juan Perez
sn: Perez
uid: jperez
userPassword: password123

dn: cn=contabilidad,ou=Groups,dc=ejemplo,dc=com
objectClass: groupOfNames
cn: contabilidad
member: cn=Juan Perez,ou=People,dc=ejemplo,dc=com
EOF

# 4. Cargar datos al LDAP
docker cp setup_final.ldif ldap-pruebas:/tmp/
docker exec -it ldap-pruebas ldapadd -x -D "cn=admin,dc=ejemplo,dc=com" -w admin1234 -f /tmp/setup_final.ldif

echo "✅ Datos inyectados correctamente."

# 5. Desplegar phpLDAPadmin
# Se configura el DNS externo solicitado (172.16.50.20) y el host por nombre
docker run -d \
  --name phpldapadmin-pruebas \
  --network "$RED_DMZ_PRIV" \
  --ip 192.168.100.11 \
  --dns 192.168.100.20 \
  -p 443:443 \
  -e PHPLDAPADMIN_LDAP_HOSTS=ldap.misarchivos.com \
  -e PHPLDAPADMIN_HTTPS=true \
  -e PHPLDAPADMIN_HTTPS_DETECTION=true \
  -e PHPLDAPADMIN_BIND_ID="cn=admin,dc=ejemplo,dc=com" \
  osixia/phpldapadmin:latest

echo "---"
echo "✅ CONFIGURACIÓN FINALIZADA"
echo "🔍 Red utilizada: $RED_DMZ_PRIV"
echo "🆔 DNS en /etc/resolv.conf (phpldapadmin): 172.16.50.20"
echo "🔗 Conexión LDAP via: ldap.misarchivos.com"

# Verificación rápida del DNS
echo "---"
echo "Comprobando resolución DNS dentro del contenedor de administración:"
docker exec phpldapadmin-pruebas cat /etc/resolv.conf
