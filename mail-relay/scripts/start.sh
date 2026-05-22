#!/bin/bash

ip route del default || true
ip route add default via 172.16.50.1 dev eth0

touch /var/log/mail.log
chmod 666 /var/log/mail.log

# Transporte hacia el Mail Server interno
echo "empresa.local smtp:[192.168.100.40]:25" > /etc/postfix/transport
postmap /etc/postfix/transport

# Configuracion SASL para SMTP autenticado contra LDAP
mkdir -p /etc/sasl2

cat > /etc/sasl2/smtpd.conf <<'EOF'
pwcheck_method: saslauthd
mech_list: PLAIN LOGIN
EOF

# Debian Postfix can force this path instead of the Cyrus default search path.
mkdir -p /etc/postfix/sasl
cp /etc/sasl2/smtpd.conf /etc/postfix/sasl/smtpd.conf

cat > /etc/saslauthd.conf <<'EOF'
ldap_servers: ldap://192.168.100.10/
ldap_bind_dn: cn=admin,dc=ejemplo,dc=com
ldap_password: admin1234
ldap_search_base: ou=People,dc=ejemplo,dc=com
ldap_filter: (uid=%U)
ldap_scope: sub
ldap_auth_method: bind
EOF
chmod 600 /etc/saslauthd.conf

adduser postfix sasl >/dev/null 2>&1 || true
mkdir -p /var/run/saslauthd
chown root:sasl /var/run/saslauthd
chmod 750 /var/run/saslauthd
pkill saslauthd 2>/dev/null || true
saslauthd -a ldap -O /etc/saslauthd.conf -m /var/run/saslauthd -n 1

# Mapa dinamico uid@empresa.local -> login LDAP uid o uid@empresa.local.
cat > /etc/postfix/sender_login_maps.regexp <<'EOF'
/^([^@]+)@empresa\.local$/ $1 $1@empresa.local
EOF

# Certificado autofirmado para STARTTLS SMTP
mkdir -p /etc/postfix/certs

if [ ! -f /etc/postfix/certs/relay.crt ] || [ ! -f /etc/postfix/certs/relay.key ]; then
    openssl req -x509 -nodes -newkey rsa:2048 \
      -keyout /etc/postfix/certs/relay.key \
      -out /etc/postfix/certs/relay.crt \
      -days 365 \
      -subj "/C=CO/ST=Bogota/L=Bogota/O=Empresa/OU=Redes/CN=relay.empresa.local"
fi

chmod 600 /etc/postfix/certs/relay.key
chmod 644 /etc/postfix/certs/relay.crt

# Configuracion TLS global de Postfix
postconf -e "smtpd_tls_cert_file = /etc/postfix/certs/relay.crt"
postconf -e "smtpd_tls_key_file = /etc/postfix/certs/relay.key"
postconf -e "smtpd_tls_security_level = may"
postconf -e "smtpd_tls_auth_only = yes"
postconf -e "smtpd_tls_loglevel = 1"

# Dominio SASL y control de remitentes
postconf -e "smtpd_sasl_local_domain = empresa.local"
postconf -e "smtpd_sender_login_maps = regexp:/etc/postfix/sender_login_maps.regexp"
postconf -e "smtpd_delay_reject = no"

# Bloqueo de spoofing del dominio interno desde SMTP 25 sin autenticacion
cat > /etc/postfix/reject_internal_senders.regexp <<'EOF'
/^.*@empresa\.local$/ REJECT No se aceptan remitentes internos por SMTP 25 sin autenticacion
EOF

# El relay no debe confiar en LAN ni WAN para SMTP 25
postconf -e 'mynetworks = 127.0.0.0/8'

# Evita open relay: solo permite destinos autorizados o usuarios autenticados
postconf -e 'smtpd_relay_restrictions = permit_sasl_authenticated, reject_unauth_destination'

# Reglas globales para SMTP 25:
# - bloquea remitentes @empresa.local sin autenticacion
# - rechaza remitentes mal formados
# - rechaza dominios de remitente desconocidos
postconf -e 'smtpd_sender_restrictions = check_sender_access regexp:/etc/postfix/reject_internal_senders.regexp,reject_non_fqdn_sender,reject_unknown_sender_domain'
postconf -e 'smtpd_recipient_restrictions = reject_unauth_destination'
postconf -e 'smtpd_delay_reject = no'

# Habilitar SMTP Submission 587
postconf -M submission/inet="submission inet n - n - - smtpd"

# Reglas especificas para SMTP Submission 587:
# - exige STARTTLS
# - exige autenticacion
# - valida que el usuario autenticado coincida con el MAIL FROM
# - permite enviar solo si esta autenticado
postconf -P "submission/inet/syslog_name=postfix/submission"
postconf -P "submission/inet/smtpd_tls_security_level=encrypt"
postconf -P "submission/inet/smtpd_tls_auth_only=yes"
postconf -P "submission/inet/smtpd_sasl_auth_enable=yes"
postconf -P "submission/inet/smtpd_sasl_type=cyrus"
postconf -P "submission/inet/smtpd_sasl_path=smtpd"
postconf -P "submission/inet/smtpd_sasl_security_options=noanonymous"
postconf -P "submission/inet/broken_sasl_auth_clients=yes"
postconf -P "submission/inet/smtpd_sender_login_maps=regexp:/etc/postfix/sender_login_maps.regexp"
postconf -P "submission/inet/smtpd_sender_restrictions=reject_sender_login_mismatch"
postconf -P "submission/inet/smtpd_recipient_restrictions=permit_sasl_authenticated,reject"
postconf -P "submission/inet/smtpd_delay_reject=no"

service rsyslog start
service postfix start

tail -f /var/log/mail.log
