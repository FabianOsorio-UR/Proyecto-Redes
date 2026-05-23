# README de `setup_ldap_pruebafw.sh`

## 1. Resumen ejecutivo

El script `LDAP/setup_ldap_pruebafw.sh` despliega **dos servicios de identidad y administración LDAP** en la **DMZ privada** del laboratorio:

- **OpenLDAP** en `192.168.100.10` (puerto `389`)
- **phpLDAPadmin** en `192.168.100.11` (puerto `443` mediante HTTPS)

### Qué hace el microservicio

Este despliegue actúa como el **servicio de directorio interno** del laboratorio. Su responsabilidad es:

1. Proveer un **directorio LDAP** con unidades organizacionales, usuarios y grupos.
2. Habilitar una **interfaz de administración** para inspeccionar y validar la estructura del directorio.
3. Mantener el tráfico de autenticación y consulta de identidades dentro de la **DMZ privada**, evitando que las estaciones de trabajo o los servicios la contacten directamente desde la red de usuarios.

### Dónde está alojado

El servicio se aloja en la **DMZ privada** del esquema de red, conectada a la red Docker `firewall_dmz_priv_net`:

- **Red:** `192.168.100.0/24`
- **Firewall:** `192.168.100.1`
- **DNS interno:** `192.168.100.20`
- **LDAP:** `192.168.100.10`
- **phpLDAPadmin:** `192.168.100.11`

### Qué microservicios se comunican con él

El firewall permite que los siguientes componentes consulten LDAP:

- **PC1 y PC2** (estaciones de trabajo de la LAN) mediante el puerto `389`
- **Mail Relay** (`172.16.50.30`) hacia LDAP interno para validación de usuarios

Además, el DNS interno publica el nombre `ldap.misarchivos.com` apuntando a `192.168.100.10`, de modo que el panel de administración del LDAP se resolve por nombre y no solo por IP.

### Relación con el resto del laboratorio

- **LAN / PCs:** consumen el servicio LDAP para autenticación, NSS y SUDO, según lo configurado en los entrypoints de las PCs.
- **Mail Relay:** consulta LDAP para validación de usuarios.
- **Firewall:** controla explícitamente el flujo `LAN -> DMZ Privada` y `DMZ Pública -> DMZ Privada`, con política **default drop**.

---

## 2. Parte técnica

### Guía general de seteo

1. Ejecutar el script desde la carpeta `LDAP`:

```bash
cd LDAP
chmod +x setup_ldap_pruebafw.sh
./setup_ldap_pruebafw.sh
```

2. El script:
   - elimina contenedores previos llamados `ldap-pruebas` y `phpldapadmin-pruebas`
   - crea los entrypoints personalizados
   - despliega OpenLDAP con IP fija y DNS interno
   - importa una estructura LDAP con OUs, usuarios y grupos
   - despliega phpLDAPadmin con HTTPS y conectividad al LDAP por nombre
   - imprime la tabla de rutas del contenedor admin para validar el gateway

### Descripción de archivos involucrados

#### `LDAP/setup_ldap_pruebafw.sh`

Archivo principal del despliegue. En él se realiza:

- limpieza de contenedores previos
- creación de `entrypoint_ldap.sh`
- creación de `entrypoint_php.sh`
- ejecución de `docker run` para OpenLDAP
- generación y carga del archivo `setup_final.ldif`
- ejecución de `docker run` para phpLDAPadmin
- validación final de la tabla de rutas

#### `entrypoint_ldap.sh`

Este entrypoint personalizado ejecuta dos acciones críticas:

- elimina la ruta default del contenedor
- agrega como default gateway `192.168.100.1`

**Motivo:** evitar que el contenedor use la ruta por defecto de Docker y asegurar que todo el tráfico pase por el **firewall**, cumpliendo la segmentación de red y la política de control de flujo.

#### `entrypoint_php.sh`

Además de la ruta default, este entrypoint:

- instala `iputils-ping` dentro del contenedor
- delega el control al entrypoint original de `osixia/phpldapadmin`

**Motivo:** facilitar verificación de conectividad desde la interfaz administrativa y mantener el tráfico enfocado al firewall.

#### `setup_final.ldif`

Archivo temporal generado en tiempo de ejecución que define:

- las OUs `People` y `Groups`
- los usuarios `jperez`, `mlopez`, `cgomez`, `amartinez`, `lrodriguez`, `esanchez`, `pramirez`
- los grupos `contabilidad`, `RRHH`, `tecnologia`

### Consideraciones de seguridad

#### Qué está configurado por defecto

- **OpenLDAP** se levanta desde `osixia/openldap:latest`
- **phpLDAPadmin** se levanta desde `osixia/phpldapadmin:latest`
- El acceso LDAP se expone en el puerto `389`
- El panel admin se expone en `443`
- El contenedor utiliza `--cap-add=NET_ADMIN` para manipular rutas

#### Qué se cambió por motivos de seguridad

1. **Ruta default forzada al firewall**
   - Antes: el contenedor usaría la ruta de Docker por defecto.
   - Ahora: se fuerza `192.168.100.1`.
   - **Razón:** evita que el contenedor escape de la política de red del laboratorio y que el tráfico no pase por el firewall.

2. **HTTPS activado en phpLDAPadmin**
   - Se configura `PHPLDAPADMIN_HTTPS=true`.
   - **Razón:** protege las credenciales de administración y la sesión del panel de administración frente a observación en texto claro.

3. **Nombre DNS interno para LDAP**
   - Se usa `PHPLDAPADMIN_LDAP_HOSTS=ldap.misarchivos.com`.
   - **Razón:** evita depender de IPs duras en la UI y alinea el servicio con el esquema DNS del laboratorio.

4. **Control de flujo por firewall**
   - El firewall en `firewall/nftables.conf` acepta exclusivamente `LAN -> LDAP` y `Mail Relay -> LDAP` por el puerto `389`.
   - **Razón:** reduce el radio de exposición y evita que cualquier nodo de la red pueda consultar el servicio LDAP.

### Riesgos que deben tenerse en cuenta

- El script utiliza **credenciales estáticas** (`admin1234`) para el administrador LDAP.
- El LDAP se expone en **texto claro** en el puerto `389`.
- El script no usa un **secreto externo** ni rotación automática de credenciales.

Estos puntos son aceptables **solo para un laboratorio** controlado, pero no deben transferirse tal cual a un entorno productivo.

---

## 3. Refuerzos específicos de seguridad

### Enfoque OWASP Top 10

#### A02:2021 – Cryptographic Failures

- El LDAP se expone por el puerto `389` sin TLS.
- El panel admin usa HTTPS, pero el backend LDAP sigue siendo `ldap://` desde el script.

**Cómo fortalecerlo:**
- habilitar **LDAPS** o StartTLS
- usar certificados emitidos por una CA interna
- sustituir `ldap://` por conexiones seguras en los clientes y en `phpLDAPadmin`

#### A05:2021 – Security Misconfiguration

- El script expone puertos `389` y `443` directamente al host.
- El contenedor tiene `NET_ADMIN`, que es una capacidad potente y debe limitarse estrictamente.
- Se usan credenciales estáticas en el script.

**Cómo fortalecerlo:**
- limitar el binding del puerto a `127.0.0.1` o a una IP de administración
- retirar `NET_ADMIN` si no es estrictamente necesario
- mover `admin1234` a un `docker secret`, `.env` cifrado o un gestor de secretos

#### A07:2021 – Identification and Authentication Failures

- El usuario administrador se crea con un DN conocido: `cn=admin,dc=ejemplo,dc=com`
- La contraseña queda embebida en el script y en el LDIF de carga

**Cómo fortalecerlo:**
- usar una contraseña única y rotada por entorno
- habilitar políticas de contraseña mínimas
- evitar cuentas administradoras compartidas

### Enfoque MITRE ATT&CK

- **T1040 – Network Sniffing:** la comunicación LDAP sin TLS permite capturar credenciales si el tráfico se intercepta.
- **T1190 – Exploit Public-Facing Application:** phpLDAPadmin es una aplicación expuesta y, si no se endurece, puede convertirse en un punto de entrada.

**Cómo mitigarlo:**
- habilitar TLS en LDAP
- aplicar hardening al contenedor y al panel web
- restringir el acceso IP/host al puerto `443`
- activar WAF o reverse proxy con políticas restrictivas si se expone fuera del laboratorio

### Dónde mejora la seguridad del servicio

| Archivo | Medida de seguridad | Impacto |
| --- | --- | --- |
| `LDAP/setup_ldap_pruebafw.sh` | `PHPLDAPADMIN_HTTPS=true` | protege la sesión del panel admin |
| `LDAP/setup_ldap_pruebafw.sh` | `--cap-add=NET_ADMIN` | necesario para route override, pero requiere control estricto |
| `entrypoint_ldap.sh` | route default hacia `192.168.100.1` | obliga el tráfico a pasar por el firewall |
| `entrypoint_php.sh` | `iputils-ping` instalado | facilita diagnóstico, no es una defensa en sí |
| `firewall/nftables.conf` | `LAN -> LDAP` y `Mail Relay -> LDAP` permitidos explícitamente | reduce el alcance de acceso |

---

## 4. Comportamiento esperado

### Después de ejecutar el script

Se espera que el laboratorio tenga lo siguiente activo:

1. **OpenLDAP** corriendo como contenedor `ldap-pruebas`
2. **phpLDAPadmin** corriendo como contenedor `phpldapadmin-pruebas`
3. Los contenedores con **IP fija** dentro de `192.168.100.0/24`
4. El **gateway por defecto** de ambos contenedores apuntando a `192.168.100.1`
5. El directorio LDAP poblado con usuarios y grupos definidos en `setup_final.ldif`
6. Resolución de `ldap.misarchivos.com` hacia `192.168.100.10`

### Verificaciones recomendadas

#### 1. Verificar que los contenedores estén activos

```bash
docker ps --filter "name=ldap-pruebas" --filter "name=phpldapadmin-pruebas"
```

#### 2. Verificar la ruta de phpLDAPadmin

```bash
docker exec phpldapadmin-pruebas ip route
```

Se espera ver una ruta default hacia `192.168.100.1`.

#### 3. Verificar resolución DNS

```bash
docker exec phpldapadmin-pruebas cat /etc/resolv.conf
```

Se espera que el DNS interno sea `192.168.100.20`.

#### 4. Verificar el directorio LDAP

```bash
docker exec -it ldap-pruebas ldapsearch -x -H ldap://127.0.0.1 -b dc=ejemplo,dc=com -D "cn=admin,dc=ejemplo,dc=com" -w admin1234 "(objectClass=*)"
```

#### 5. Verificar conectividad desde el firewall

Desde un entorno con acceso a la red Docker, se puede validar que exista ruta hacia `192.168.100.10`:

```bash
ping -c 2 192.168.100.10
```

#### 6. Validar que las PCs solo hagan ping al Proxy

Desde una PC del laboratorio:

```bash
ping -c 2 220.200.20.10
```

Y, si se desea comprobar que no deben alcanzar otros hosts por ICMP, realizar pruebas negativas contra el firewall o contra LDAP:

```bash
ping -c 2 192.168.100.10
ping -c 2 220.200.20.2
```

> En el diseño esperado, la conectividad ICMP desde las PCs debe quedar restringida al proxy. El resto de rutas deben atravesar el firewall y cumplir la política de default drop.

---

## 5. Plus: capturas de pantalla y validación visual

No se incluyen capturas de pantalla en este README porque no se generaron imágenes dentro del repositorio. Sin embargo, el flujo esperado para obtenerlas es el siguiente:

### A. Pantallazo del servicio activo

1. Ejecutar `docker ps` para confirmar `ldap-pruebas` y `phpldapadmin-pruebas`.
2. Abrir el navegador y acceder a `https://<host-ip>:443` si el puerto está expuesto al host.
3. Tomar captura del panel de phpLDAPadmin autenticado.

### B. Captura de red activa

1. Ejecutar `docker exec phpldapadmin-pruebas ip route`.
2. Tomar captura del resultado mostrando la ruta default hacia `192.168.100.1`.
3. Ejecutar `ping -c 2 192.168.100.10` desde un host con conectividad al laboratorio.
4. Tomar captura del resultado de ping.

### C. Captura de validación de PCs

1. Desde una PC, ejecutar `ping -c 2 220.200.20.10`.
2. Confirmar que el **proxy** responde.
3. Si se desea documentar el comportamiento de restricción, registrar también los intentos hacia el firewall o hacia LDAP y el bloqueo esperado.

### Recomendación de evidencia visual

Para dejar una evidencia clara en el README de la rama LDAP, se sugiere incluir:

- una captura de `docker ps`
- una captura de `ip route`
- una captura del login de phpLDAPadmin
- una captura de `ping` hacia `220.200.20.10`
- una captura de prueba negativa desde PC hacia otros destinos no autorizados

---

## 6. Recomendaciones finales

Para llevar este despliegue a un entorno menos lab y más realista, se recomienda:

1. reemplazar `admin1234` por un secreto gestionado
2. habilitar TLS en el servicio LDAP
3. restringir `-p 389:389` y `-p 443:443` a una IP de administración
4. revisar periódicamente la política del firewall y los logs de nftables
5. documentar explícitamente qué hosts están autorizados para autenticar contra LDAP

Si quieres, puedo dejar este README listo en la rama y además agregar una sección de **“comandos de validación rápidos”** o **“capturas recomendadas”** con ejemplos de salida esperada.
