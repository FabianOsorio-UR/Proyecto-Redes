$TTL 604800
@   IN  SOA dns-master.eltiempo.com. admin.eltiempo.com. (
        2026042801 ; Serial
        604800     ; Refresh
        86400      ; Retry
        2419200    ; Expire
        604800 )   ; Negative Cache TTL

@           IN  NS      dns-master.eltiempo.com.
@           IN  NS      dns-slave.eltiempo.com.

dns-master  IN  A       192.168.100.20
dns-slave   IN  A       172.16.50.20
www         IN  A       172.16.50.10
