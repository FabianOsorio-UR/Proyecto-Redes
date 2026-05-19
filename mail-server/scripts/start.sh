#!/bin/bash

ip route add 172.16.50.0/24 via 192.168.100.1 || true
ip route add 220.200.20.0/24 via 192.168.100.1 || true
ip route add 10.38.32.0/24 via 192.168.100.1 || true

touch /var/log/mail.log
chmod 666 /var/log/mail.log

if ! id usuario1 >/dev/null 2>&1; then
    useradd -m usuario1
    echo "usuario1:user1mail2026" | chpasswd

    mkdir -p /home/usuario1/Maildir/{cur,new,tmp}
    chown -R usuario1:usuario1 /home/usuario1/Maildir
fi

if ! id usuario2 >/dev/null 2>&1; then
    useradd -m usuario2
    echo "usuario2:user2mail2026" | chpasswd
    mkdir -p /home/usuario2/Maildir/{cur,new,tmp}
    chown -R usuario2:usuario2 /home/usuario2/Maildir
fi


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
