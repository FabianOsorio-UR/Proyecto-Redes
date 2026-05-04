# 🛡️ Guía de Despliegue y Configuración LDAP con Docker

Este repositorio contiene la bitácora de comandos y archivos de configuración para montar un servidor de identidades LDAP funcional utilizando Docker.

## 🚀 1. Levantamiento del Servidor

Ejecuta el siguiente comando para iniciar el contenedor con la configuración base:

```bash
docker run -d \
  --name ldap-pruebas \
  -p 389:389 \
  -e LDAP_ORGANISATION="Mi Proyecto" \
  -e LDAP_DOMAIN="ejemplo.com" \
  -e LDAP_ADMIN_PASSWORD="admin1234" \
  osixia/openldap:latest
```
## 2.Creación de la Estructura (Árbol LDAP)
Para evitar el error No such object, primero creamos la Unidad Organizativa (ou). Guarda esto en un archivo llamado estructura.ldif.

```bash
cat <<EOF > estructura.ldif
dn: ou=People,dc=ejemplo,dc=com
objectClass: organizationalUnit
ou: People

dn: ou=Groups,dc=ejemplo,dc=com
objectClass: organizationalUnit
ou: Groups
EOF

```

## 3. Creación de Usuarios (Inquilinos)
Guarda esto en usuarios.ldif. Aquí es donde defines a los integrantes de tu red.
```bash

cat <<EOF > usuarios.ldif
dn: cn=Juan Perez,ou=People,dc=ejemplo,dc=com
objectClass: inetOrgPerson
objectClass: posixAccount
objectClass: shadowAccount
cn: Juan Perez
sn: Perez
uid: jperez
uidNumber: 1000
gidNumber: 1000
homeDirectory: /home/jperez
userPassword: password123
loginShell: /bin/bash
EOF
```

## 4. Carga de Datos al Servidor
Ejecuta estos comandos para meter los archivos al contenedor y procesarlos. Nota: Si la estructura ya existe, el primer comando dará error (68), pero el segundo (usuarios) funcionará.
```bash
# Copiar archivos al contenedor
docker cp estructura.ldif ldap-pruebas:/tmp/
docker cp usuarios.ldif ldap-pruebas:/tmp/

# Cargar Estructura
docker exec -it ldap-pruebas ldapadd -x -D "cn=admin,dc=ejemplo,dc=com" -w admin1234 -f /tmp/estructura.ldif

# Cargar Usuarios
docker exec -it ldap-pruebas ldapadd -x -D "cn=admin,dc=ejemplo,dc=com" -w admin1234 -f /tmp/usuarios.ldif
```

## 5. Crear el archivo de grupos (areas.ldif)
Copia este bloque para crear los grupos de Contabilidad y Marketing.
```bash
cat <<EOF > areas.ldif
# Grupo de Contabilidad
dn: cn=contabilidad,ou=Groups,dc=ejemplo,dc=com
objectClass: groupOfNames
cn: contabilidad
description: Grupo con permisos de lectura y escritura
member: cn=Juan Perez,ou=People,dc=ejemplo,dc=com

# Grupo de Marketing
dn: cn=marketing,ou=Groups,dc=ejemplo,dc=com
objectClass: groupOfNames
cn: marketing
description: Grupo con permisos de solo lectura
member: cn=Juan Perez,ou=People,dc=ejemplo,dc=com
EOF

```

## 6. Para cargar los grupos al servidor

```bash
docker cp areas.ldif ldap-pruebas:/tmp/
docker exec -it ldap-pruebas ldapadd -x -D "cn=admin,dc=ejemplo,dc=com" -w admin1234 -f /tmp/areas.ldif
```

## 7. Para consultar que grupos existen y los usuarios que pertenecen a ellos.
```bash
docker exec -it ldap-pruebas ldapsearch -x \
  -D "cn=admin,dc=ejemplo,dc=com" \
  -w admin1234 \
  -b "ou=Groups,dc=ejemplo,dc=com" \
  "(objectClass=groupOfNames)"
```

