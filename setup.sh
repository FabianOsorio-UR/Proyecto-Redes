#!/bin/bash
# setup.sh - Configura automáticamente Apache Docker en 172.16.50.10

echo "🔧 Configurando IP 172.16.50.10 en interfaz loopback..."
ip addr add 172.16.50.10/32 dev lo 2>/dev/null || echo "⚠️  La IP ya estaba asignada"

echo "📦 Instalando mkcert..."
apt update
apt install -y libnss3-tools wget
wget -q -O /usr/local/bin/mkcert https://github.com/FiloSottile/mkcert/releases/download/v1.4.4/mkcert-v1.4.4-linux-amd64
chmod +x /usr/local/bin/mkcert

echo "🔐 Instalando CA local..."
mkcert -install

echo "📜 Generando certificado para 172.16.50.10..."
cd /home/kali/proyecto  # Cambia por la ruta del proyecto
mkdir -p certs
mkcert 172.16.50.10
mv 172.16.50.10.pem certs/server.crt
mv 172.16.50.10-key.pem certs/server.key

echo "🐳 Levantando contenedor Apache..."
docker-compose down 2>/dev/null
docker-compose up -d

echo "✅ Listo! Accede a http://172.16.50.10"
