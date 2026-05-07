$TTL 604800
@   IN  SOA dns-master.micorreo.com. admin.micorreo.com. (
        2026042801 ; Serial
        604800
        86400
        2419200
        604800 )

@           IN  NS      dns-master.micorreo.com.
@           IN  NS      dns-slave.micorreo.com.
@           IN  MX 10   mail.micorreo.com.

dns-master  IN  A       192.168.100.20
dns-slave   IN  A       172.16.50.20
@           IN  A       172.16.50.30
www         IN  A       172.16.50.30
mail        IN  A       172.16.50.30
relay       IN  A       172.16.50.30
