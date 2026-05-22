#!/bin/bash
# Forzar que todo el trafico salga por el firewall de la DMZ privada
ip route del default || true
ip route add default via 192.168.100.1 dev eth0 || true

LDAP_URI="ldap://192.168.100.10/"
LDAP_BASE="dc=ejemplo,dc=com"
LDAP_BIND_DN="cn=admin,dc=ejemplo,dc=com"
LDAP_BIND_PW="admin1234"

touch /var/log/mail.log
chmod 666 /var/log/mail.log

ensure_nss_ldap_source() {
    local database="$1"

    if grep -Eq "^${database}:.*(^|[[:space:]])ldap([[:space:]]|$)" /etc/nsswitch.conf; then
        return
    fi

    sed -i -E "s/^(${database}:[[:space:]].*)$/\1 ldap/" /etc/nsswitch.conf
}

configure_ldap_client() {
    cat > /etc/nslcd.conf <<EOF
uid nslcd
gid nslcd
uri $LDAP_URI
base $LDAP_BASE
binddn $LDAP_BIND_DN
bindpw $LDAP_BIND_PW
ssl off
timelimit 5
bind_timelimit 5
EOF
    chmod 600 /etc/nslcd.conf

    ensure_nss_ldap_source passwd
    ensure_nss_ldap_source group
    ensure_nss_ldap_source shadow

    pkill nslcd 2>/dev/null || true
    nslcd

    # Dovecot authenticates through PAM; common-auth includes pam_ldapd.
    cat > /etc/pam.d/dovecot <<'EOF'
@include common-auth
@include common-account
@include common-session
EOF
}

create_maildir() {
    local username="$1"
    local home="$2"

    mkdir -p "$home/Maildir/cur" "$home/Maildir/new" "$home/Maildir/tmp"
    chown -R "$username" "$home" 2>/dev/null || true
}

create_ldap_maildirs() {
    local entry username uid home

    # LDAP lab users are POSIX accounts with uidNumber >= 2000 and /home homes.
    getent passwd | while IFS=: read -r username _ uid _ _ home _; do
        if [ "$uid" -ge 2000 ] 2>/dev/null && case "$home" in /home/*) true;; *) false;; esac; then
            create_maildir "$username" "$home"
        fi
    done
}

configure_ldap_client

if ! id usuario1 >/dev/null 2>&1; then
    useradd -m usuario1
    echo "usuario1:user1mail2026" | chpasswd

    create_maildir usuario1 /home/usuario1
fi

if ! id usuario2 >/dev/null 2>&1; then
    useradd -m usuario2
    echo "usuario2:user2mail2026" | chpasswd
    create_maildir usuario2 /home/usuario2
fi

create_ldap_maildirs

# Certificado autofirmado para STARTTLS IMAP
mkdir -p /etc/dovecot/certs

if [ ! -f /etc/dovecot/certs/mailserver.crt ] || [ ! -f /etc/dovecot/certs/mailserver.key ]; then
    openssl req -x509 -nodes -newkey rsa:2048 \
      -keyout /etc/dovecot/certs/mailserver.key \
      -out /etc/dovecot/certs/mailserver.crt \
      -days 365 \
      -subj "/C=CO/ST=Bogota/L=Bogota/O=Empresa/OU=Redes/CN=mail-server.empresa.local"
fi

chmod 600 /etc/dovecot/certs/mailserver.key
chmod 644 /etc/dovecot/certs/mailserver.crt


service rsyslog start
service postfix start
service dovecot start

tail -f /var/log/mail.log
