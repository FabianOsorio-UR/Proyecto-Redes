FROM ubuntu:22.04

# Evitar preguntas durante la instalación
ENV DEBIAN_FRONTEND=noninteractive

# Instalar herramientas de red y nftables
RUN apt-get update && apt-get install -y \
    nftables \
    iproute2 \
    net-tools \
    iputils-ping \
    && rm -rf /var/lib/apt/lists/*

# Copiar archivos de configuración y script
COPY start.sh /start.sh
COPY nftables.conf.template /etc/nftables.conf.template
COPY nftables.conf /etc/nftables.conf

# Dar permisos de ejecución al script
RUN chmod +x /start.sh

# Ejecutar el script al iniciar
CMD ["/start.sh"]