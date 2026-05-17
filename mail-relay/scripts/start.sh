#!/bin/bash

ip route add 192.168.100.0/24 via 172.16.50.1 || true
ip route add 220.200.20.0/24 via 172.16.50.1 || true
ip route add 10.38.32.0/24 via 172.16.50.1 || true

touch /var/log/mail.log
chmod 666 /var/log/mail.log

# Transporte hacia el Mail Server interno
echo "empresa.local smtp:[192.168.100.40]:25" > /etc/postfix/transport
postmap /etc/postfix/transport


# Configuracion SASL para SMTP autenticado
mkdir -p /etc/sasl2

cat > /etc/sasl2/smtpd.conf <<EOF
pwcheck_method: auxprop
auxprop_plugin: sasldb
mech_list: PLAIN LOGIN
sasldb_path: /etc/sasldb2
EOF

rm -f /etc/sasldb2

echo "1234" | saslpasswd2 -p -c -u empresa.local usuario1
echo "1234" | saslpasswd2 -p -c -u empresa.local usuario2

chown root:postfix /etc/sasldb2
chmod 640 /etc/sasldb2

cat > /etc/postfix/sender_login_maps <<EOF
usuario1@empresa.local usuario1@empresa.local
usuario2@empresa.local usuario2@empresa.local
EOF

postmap /etc/postfix/sender_login_maps

postconf -e "smtpd_sasl_local_domain = empresa.local"
postconf -e "smtpd_sender_login_maps = hash:/etc/postfix/sender_login_maps"
postconf -e "smtpd_sender_restrictions = reject_sender_login_mismatch"
postconf -e "smtpd_delay_reject = no"

postconf -M submission/inet="submission inet n - n - - smtpd"
postconf -P "submission/inet/syslog_name=postfix/submission"
postconf -P "submission/inet/smtpd_sasl_auth_enable=yes"
postconf -P "submission/inet/smtpd_sasl_type=cyrus"
postconf -P "submission/inet/smtpd_sasl_path=smtpd"
postconf -P "submission/inet/smtpd_sasl_security_options=noanonymous"
postconf -P "submission/inet/broken_sasl_auth_clients=yes"
postconf -P "submission/inet/smtpd_sender_login_maps=hash:/etc/postfix/sender_login_maps"
postconf -P "submission/inet/smtpd_sender_restrictions=reject_sender_login_mismatch"
postconf -P "submission/inet/smtpd_recipient_restrictions=permit_sasl_authenticated,reject"
postconf -P "submission/inet/smtpd_delay_reject=no"
postconf -P "submission/inet/smtpd_tls_security_level=none"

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

# Reglas especificas para SMTP Submission 587:
# - exige autenticacion
# - valida que el usuario autenticado coincida con el MAIL FROM
# - permite enviar solo si esta autenticado
postconf -P 'submission/inet/smtpd_sasl_auth_enable=yes'
postconf -P 'submission/inet/smtpd_sender_login_maps=hash:/etc/postfix/sender_login_maps'
postconf -P 'submission/inet/smtpd_sender_restrictions=reject_sender_login_mismatch'
postconf -P 'submission/inet/smtpd_recipient_restrictions=permit_sasl_authenticated,reject'
postconf -P 'submission/inet/smtpd_delay_reject=no'


service rsyslog start
service postfix start

tail -f /var/log/mail.log
