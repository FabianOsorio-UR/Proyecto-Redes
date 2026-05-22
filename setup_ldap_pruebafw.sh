#!/bin/bash

# =====================================================================
# SCRIPT DE DESPLIEGUE LDAP CON ENTRYPOINTS PERSONALIZADOS
# =====================================================================

RED_DMZ_PRIV="firewall_dmz_priv_net"
IP_FIREWALL="192.168.100.1" # El default via que deseas (.1)
IP_DNS="192.168.100.20"


echo "🚀 Conectando servidor LDAP a la red existente: $RED_DMZ_PRIV..."

# 1. Limpiar contenedores y scripts previos
docker rm -f ldap-pruebas phpldapadmin-pruebas >/dev/null 2>&1
rm -f entrypoint_ldap.sh entrypoint_php.sh >/dev/null 2>&1

# =====================================================================
# 2. CREAR ENTRYPOINT CUSTOM PARA OPENLDAP
# =====================================================================
cat << 'EOF' > entrypoint_ldap.sh
#!/bin/bash
# Modificar la tabla de rutas interna desde adentro
ip route del default
ip route add default via 192.168.100.1

# Cederle el control al entrypoint original de la imagen de Osixia
exec /container/tool/run "$@"
EOF
chmod +x entrypoint_ldap.sh

# Desplegar OpenLDAP montando el nuevo entrypoint y otorgando NET_ADMIN
docker run -d \
  --name ldap-pruebas \
  --network "$RED_DMZ_PRIV" \
  --ip 192.168.100.10 \
  --dns 192.168.100.20 \
  --cap-add=NET_ADMIN \
  -v "$(pwd)/entrypoint_ldap.sh:/entrypoint_custom.sh" \
  --entrypoint "/entrypoint_custom.sh" \
  -p 389:389 \
  -e LDAP_ORGANISATION="Mi Proyecto" \
  -e LDAP_DOMAIN="ejemplo.com" \
  -e LDAP_ADMIN_PASSWORD="admin1234" \
  osixia/openldap:latest

echo "⏳ Esperando 15 segundos a que el servicio LDAP esté listo..."
sleep 15

# 3. Generar e inyectar el archivo LDIF (Estructura completa)
cat <<EOF > setup_final.ldif
# --- ESTRUCTURA DE UNIDADES ORGANIZACIONALES ---
dn: ou=People,dc=ejemplo,dc=com
objectClass: organizationalUnit
ou: People

dn: ou=Groups,dc=ejemplo,dc=com
objectClass: organizationalUnit
ou: Groups

# --- USUARIOS PARA CONTABILIDAD (3) ---
dn: cn=Juan Perez,ou=People,dc=ejemplo,dc=com
objectClass: inetOrgPerson
cn: Juan Perez
sn: Perez
uid: jperez
userPassword: lunaakagami@

dn: cn=Maria Lopez,ou=People,dc=ejemplo,dc=com
objectClass: inetOrgPerson
cn: Maria Lopez
sn: Lopez
uid: mlopez
userPassword: bait1234*

dn: cn=Carlos Gomez,ou=People,dc=ejemplo,dc=com
objectClass: inetOrgPerson
cn: Carlos Gomez
sn: Gomez
uid: cgomez
userPassword: cgomez@2005

# --- USUARIOS PARA RRHH (3) ---
dn: cn=Ana Martinez,ou=People,dc=ejemplo,dc=com
objectClass: inetOrgPerson
cn: Ana Martinez
sn: Martinez
uid: amartinez
userPassword: gusano1234#

dn: cn=Luis Rodriguez,ou=People,dc=ejemplo,dc=com
objectClass: inetOrgPerson
cn: Luis Rodriguez
sn: Rodriguez
uid: lrodriguez
userPassword: profeloquieromucho*

dn: cn=Elena Sanchez,ou=People,dc=ejemplo,dc=com
objectClass: inetOrgPerson
cn: Elena Sanchez
sn: Sanchez
uid: esanchez
userPassword: drackomvp*

# --- USUARIO PARA TECNOLOGIA (1) ---
dn: cn=Pedro Ramirez,ou=People,dc=ejemplo,dc=com
objectClass: inetOrgPerson
cn: Pedro Ramirez
sn: Ramirez
uid: pramirez
userPassword: juapainfiel*

# --- GRUPO: CONTABILIDAD (3 miembros) ---
dn: cn=contabilidad,ou=Groups,dc=ejemplo,dc=com
objectClass: groupOfNames
cn: contabilidad
member: cn=Juan Perez,ou=People,dc=ejemplo,dc=com
member: cn=Maria Lopez,ou=People,dc=ejemplo,dc=com
member: cn=Carlos Gomez,ou=People,dc=ejemplo,dc=com

# --- GRUPO: RRHH (3 miembros) ---
dn: cn=RRHH,ou=Groups,dc=ejemplo,dc=com
objectClass: groupOfNames
cn: RRHH
member: cn=Ana Martinez,ou=People,dc=ejemplo,dc=com
member: cn=Luis Rodriguez,ou=People,dc=ejemplo,dc=com
member: cn=Elena Sanchez,ou=People,dc=ejemplo,dc=com

# --- GRUPO: TECNOLOGIA (1 miembro) ---
dn: cn=tecnologia,ou=Groups,dc=ejemplo,dc=com
objectClass: groupOfNames
cn: tecnologia
member: cn=Pedro Ramirez,ou=People,dc=ejemplo,dc=com
EOF


docker cp setup_final.ldif ldap-pruebas:/tmp/
docker exec -i ldap-pruebas ldapadd -x -D "cn=admin,dc=ejemplo,dc=com" -w admin1234 -f /tmp/setup_final.ldif

echo "✅ Datos inyectados correctamente."

# =====================================================================
# 4. CREAR ENTRYPOINT CUSTOM PARA PHPLDAPADMIN
# =====================================================================
cat << 'EOF' > entrypoint_php.sh
#!/bin/bash

# Modificar la tabla de rutas interna desde adentro
ip route del default
ip route add default via 192.168.100.1

# Instalar ping antes de ceder el control al servicio principal
apt-get update && apt-get install -y iputils-ping

# Cederle el control al entrypoint original de phpLDAPadmin
exec /container/tool/run "$@"
EOF
chmod +x entrypoint_php.sh

# Desplegar phpLDAPadmin montando su entrypoint y otorgando NET_ADMIN
docker run -d \
  --name phpldapadmin-pruebas \
  --network "$RED_DMZ_PRIV" \
  --ip 192.168.100.11 \
  --dns 192.168.100.20 \
  --cap-add=NET_ADMIN \
  -v "$(pwd)/entrypoint_php.sh:/entrypoint_custom.sh" \
  --entrypoint "/entrypoint_custom.sh" \
  -p 443:443 \
  -e PHPLDAPADMIN_LDAP_HOSTS=ldap.misarchivos.com \
  -e PHPLDAPADMIN_HTTPS=true \
  -e PHPLDAPADMIN_HTTPS_DETECTION=true \
  -e PHPLDAPADMIN_BIND_ID="cn=admin,dc=ejemplo,dc=com" \
  osixia/phpldapadmin:latest

echo "---"
echo "✅ CONFIGURACIÓN FINALIZADA"
echo "🔍 Red utilizada: $RED_DMZ_PRIV"
echo '🆔 DNS en /etc/resolv.conf (phpldapadmin): 192.168.100.20'
echo "🔗 Conexión LDAP via: ldap.misarchivos.com"

# Verificación final de la tabla de enrutamiento
echo "---"
echo "Comprobando tabla de rutas real dentro de phpldapadmin-pruebas:"
sleep 2
docker exec phpldapadmin-pruebas ip route



