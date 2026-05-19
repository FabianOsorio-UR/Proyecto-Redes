FROM nginx:alpine

RUN apk add --no-cache iproute2 iptables

# Copiar configuración personalizada
COPY default.conf /etc/nginx/conf.d/default.conf
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# Exponer el puerto 80
EXPOSE 80

CMD ["/entrypoint.sh"]
