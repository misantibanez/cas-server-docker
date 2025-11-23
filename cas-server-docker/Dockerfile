# Dockerfile para CAS Server basado en la imagen oficial de Apereo
FROM apereo/cas:7.3.1

# Copiar archivos de configuración y servicios
COPY cas-config /etc/cas/config

# Variables de entorno por defecto
ENV SERVER_SSL_ENABLED=false
ENV SERVER_PORT=8080

# Exponer el puerto
EXPOSE 8080
