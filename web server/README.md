# Servidor-Web / Apache Docker con HTTPS en IP fija 172.16.50.10

Servidor Apache en Docker que siempre estará disponible en `http://172.16.50.10` y redirige automáticamente a `https://172.16.50.10` con certificado SSL local.

## Requisitos

- Docker y Docker Compose
- Acceso root (para asignar la IP a loopback)
- Linux (probado en Kali, Ubuntu, Debian)

## Instalación y uso

```bash
# 1. Clonar el repositorio
git clone https://github.com/FabianOsorio-UR/Proyecto-Redes.git
cd Proyecto-Redes/Servidor-Web

# 2. Ejecutar el script de configuración
chmod +x setup.sh
./setup.sh
