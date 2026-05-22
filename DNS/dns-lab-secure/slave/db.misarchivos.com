$TTL 604800
@   IN  SOA dns-slave.misarchivos.com. admin.misarchivos.com. (
        2026052201 ; Serial
        604800
        86400
        2419200
        604800 )

@           IN  NS      dns-slave.misarchivos.com.

dns-slave   IN  A       172.16.50.20
@           IN  A       220.200.20.10
www         IN  A       220.200.20.10
files       IN  A       220.200.20.10
