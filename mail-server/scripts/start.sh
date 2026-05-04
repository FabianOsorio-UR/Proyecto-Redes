#!/bin/bash

ip route add 172.16.50.0/24 via 192.168.100.1 || true
ip route add 220.200.20.0/24 via 192.168.100.1 || true
ip route add 10.38.32.0/24 via 192.168.100.1 || true

touch /var/log/mail.log
chmod 666 /var/log/mail.log

if ! id usuario1 >/dev/null 2>&1; then
    useradd -m usuario1
    echo "usuario1:1234" | chpasswd
    mkdir -p /home/usuario1/Maildir/{cur,new,tmp}
    chown -R usuario1:usuario1 /home/usuario1/Maildir
fi

if ! id usuario2 >/dev/null 2>&1; then
    useradd -m usuario2
    echo "usuario2:1234" | chpasswd
    mkdir -p /home/usuario2/Maildir/{cur,new,tmp}
    chown -R usuario2:usuario2 /home/usuario2/Maildir
fi

service rsyslog start
service postfix start
service dovecot start

tail -f /var/log/mail.log
