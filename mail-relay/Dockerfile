FROM debian:12

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    postfix \
    libsasl2-modules \
    ldap-utils \
    mailutils \
    net-tools \
    iputils-ping \
    telnet \
    procps \
    rsyslog \
    sasl2-bin \
    iproute2 \
    openssl \
    && apt-get clean

COPY postfix/main.cf /etc/postfix/main.cf
COPY postfix/transport /etc/postfix/transport
COPY scripts/start.sh /usr/local/bin/start.sh

RUN postmap /etc/postfix/transport && chmod +x /usr/local/bin/start.sh

EXPOSE 25 587

CMD /usr/local/bin/start.sh
