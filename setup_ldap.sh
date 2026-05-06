#!/bin/bash

# =====================================================================
# SCRIPT DE DESPLIEGUE AUTOMÁTICO LDAP - RED ESPECÍFICA 198.168.100.x
# =====================================================================

echo "🚀 Iniciando despliegue en red 198.168.100.0/24..."

# 1. Crear la Red Docker con tu configuración exacta
docker network inspect dmz_priv_net >/dev/null 2>&1 || \
    docker network create \
    --driver bridge \
    --subnet=198.168.100.0/24 \
    --gateway=198.168.100.254 \
    dmz_priv_net

echo "✅ Red dmz_priv_net configurada."

# 2. Limpiar contenedor previo si existe
docker rm -f ldap-pruebas >/dev/null 2>&1

# 3. Montar imagen con IP estática 198.168.100.10
docker run -d \
  --name ldap-pruebas \
  --network dmz_priv_net \
  --ip 198.168.100.10 \
  -p 389:389 \
  -e LDAP_ORGANISATION="Mi Proyecto" \
  -e LDAP_DOMAIN="ejemplo.com" \
  -e LDAP_ADMIN_PASSWORD="admin1234" \
  osixia/openldap:latest

echo "⏳ Esperando 15 segundos para inicialización..."
sleep 15

# 4. Generar el archivo de configuración consolidado (LDIF)
cat <<EOF > setup_final.ldif
# Estructura Base
dn: ou=People,dc=ejemplo,dc=com
objectClass: organizationalUnit
ou: People

dn: ou=Groups,dc=ejemplo,dc=com
objectClass: organizationalUnit
ou: Groups

# Usuario Juan Perez
dn: cn=Juan Perez,ou=People,dc=ejemplo,dc=com
objectClass: inetOrgPerson
cn: Juan Perez
sn: Perez
uid: jperez
userPassword: password123

# Grupo Contabilidad (Lectura/Escritura)
dn: cn=contabilidad,ou=Groups,dc=ejemplo,dc=com
objectClass: groupOfNames
cn: contabilidad
member: cn=Juan Perez,ou=People,dc=ejemplo,dc=com

# Grupo Marketing (Solo Lectura)
dn: cn=marketing,ou=Groups,dc=ejemplo,dc=com
objectClass: groupOfNames
cn: marketing
member: cn=Juan Perez,ou=People,dc=ejemplo,dc=com
EOF

# 5. Inyectar datos al contenedor
echo "📥 Cargando estructura, usuarios y grupos..."
docker cp setup_final.ldif ldap-pruebas:/tmp/
docker exec -it ldap-pruebas ldapadd -x -D "cn=admin,dc=ejemplo,dc=com" -w admin1234 -f /tmp/setup_final.ldif

echo "---"
echo "✅ ¡LDAP LISTO!"
echo "📍 IP Estática: 198.168.100.10"
echo "🔑 Admin DN: cn=admin,dc=ejemplo,dc=com"
echo "🔒 Admin Pass: admin1234"

docker rm -f phpldapadmin-pruebas >/dev/null 2>&1

docker run -d \
  --name phpldapadmin-pruebas \
  --network dmz_priv_net \
  --ip 198.168.100.20 \
  -p 443:443 \
  -e PHPLDAPADMIN_LDAP_HOSTS=198.168.100.10 \
  -e PHPLDAPADMIN_HTTPS=true \
  -e PHPLDAPADMIN_HTTPS_DETECTION=true \
  -e PHPLDAPADMIN_BIND_ID="cn=admin,dc=ejemplo,dc=com" \
  osixia/phpldapadmin:latest

echo "Interfaz grafica disponible en https://localhost:433"

