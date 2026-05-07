FROM ubuntu:22.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y bind9 bind9utils dnsutils iproute2 procps ca-certificates \
    && rm -rf /var/lib/apt/lists/*
RUN mkdir -p /var/cache/bind /var/log/named /run/named \
    && chown -R bind:bind /var/cache/bind /var/log/named /run/named
CMD ["named", "-g", "-c", "/etc/bind/named.conf", "-u", "bind"]
