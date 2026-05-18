FROM ubuntu:22.04

LABEL maintainer="Seguridad de Redes"
LABEL description="Firewall nftables + IDS Suricata en Docker"

# Evitar preguntas durante la instalación
ENV DEBIAN_FRONTEND=noninteractive

# Instalar herramientas de red y nftables
RUN apt-get update && apt-get install -y \
    nftables \
    iproute2 \
    net-tools \
    iputils-ping \
    curl \
    tcpdump \
    wget \
    dnsutils \
    suricata \
    suricata-update \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Actualizar las reglas de Suricata
RUN suricata-update update-sources && \
    suricata-update enable-source et/open && \
    suricata-update || true

# Copiar archivos de configuración y script
COPY start.sh /start.sh
COPY nftables.conf.template /etc/nftables.conf.template
COPY nftables.conf /etc/nftables.conf

# Dar permisos de ejecución al script
RUN chmod +x /start.sh

# Directorio de logs de Suricata
RUN mkdir -p /var/log/suricata

# Ejecutar el script al iniciar
CMD ["/start.sh"]
