--dns 172.16.50.20
cat /etc/resolv.conf 
debe aparecer:
172.16.50.20


 para el ldap deben cambiar -e PHPLDAPADMIN_LDAP_HOSTS=198.168.100.10 por esto de aca 
 -e PHPLDAPADMIN_LDAP_HOSTS=ldap.misarchivos.com

 y en docker run
 agregar --dns 192.168.100.20
