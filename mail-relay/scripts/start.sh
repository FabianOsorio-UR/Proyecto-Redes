#!/bin/bash

ip route add 192.168.100.0/24 via 172.16.50.1 || true
ip route add 220.200.20.0/24 via 172.16.50.1 || true
ip route add 10.38.32.0/24 via 172.16.50.1 || true

service rsyslog start
service postfix start

tail -f /var/log/mail.log
