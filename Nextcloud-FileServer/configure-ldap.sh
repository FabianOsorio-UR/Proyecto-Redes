#!/usr/bin/env bash
set -Eeuo pipefail

COMPOSE_DIR="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
CONFIG_ID="s01"

log() {
    echo "[Nextcloud LDAP] $*"
}

occ() {
    docker compose exec -T -u www-data nextcloud php occ "$@"
}

cd "$COMPOSE_DIR"

log "Esperando instalacion de Nextcloud..."
WAITED=0
until occ status 2>/dev/null | grep -q "installed: true"; do
    sleep 5
    WAITED=$((WAITED + 5))
    if [ "$WAITED" -ge 240 ]; then
        log "ERROR: Nextcloud no quedo instalado en 240 segundos."
        exit 1
    fi
done

log "Habilitando LDAP user and group backend..."
occ app:enable user_ldap >/dev/null

if ! occ ldap:show-config "$CONFIG_ID" >/dev/null 2>&1; then
    occ ldap:create-empty-config >/dev/null
fi

set_ldap() {
    occ ldap:set-config "$CONFIG_ID" "$1" "$2" >/dev/null
}

log "Configurando OpenLDAP del laboratorio..."
set_ldap ldapHost "ldap://192.168.100.10"
set_ldap ldapPort "389"
set_ldap ldapBase "dc=ejemplo,dc=com"
set_ldap ldapBaseUsers "ou=People,dc=ejemplo,dc=com"
set_ldap ldapBaseGroups "ou=Groups,dc=ejemplo,dc=com"
set_ldap ldapAgentName "cn=admin,dc=ejemplo,dc=com"
set_ldap ldapAgentPassword "admin1234"
set_ldap ldapUserFilter "(&(objectClass=inetOrgPerson)(objectClass=posixAccount))"
set_ldap ldapLoginFilter "(&(objectClass=inetOrgPerson)(objectClass=posixAccount)(uid=%uid))"
set_ldap ldapUserDisplayName "cn"
set_ldap ldapExpertUsernameAttr "uid"
set_ldap ldapGroupFilter "(objectClass=posixGroup)"
set_ldap ldapGroupDisplayName "cn"
set_ldap ldapConfigurationActive "1"

occ ldap:test-config "$CONFIG_ID"
occ ldap:check-user --force "cn=Juan Perez,ou=People,dc=ejemplo,dc=com" >/dev/null
log "jperez y los demas usuarios LDAP pueden autenticarse en Nextcloud."
