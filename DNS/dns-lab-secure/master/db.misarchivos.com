$TTL 604800
@   IN  SOA dns-master.misarchivos.com. admin.misarchivos.com. (
        2026042801 ; Serial
        604800
        86400
        2419200
        604800 )

@           IN  NS      dns-master.misarchivos.com.

dns-master  IN  A       192.168.100.20
@           IN  A       192.168.100.30
www         IN  A       192.168.100.30
files       IN  A       192.168.100.30
ldap        IN  A       192.168.100.10
