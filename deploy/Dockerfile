# Imagen one-shot para inicializar el OLTP y el login de extracción.
# Incluye los scripts dentro de la imagen para que Dokploy no dependa de
# bind mounts al repositorio (AutoDeploy vuelve a clonar en cada despliegue).
FROM mcr.microsoft.com/mssql/server:2022-latest

USER root

WORKDIR /scripts

COPY bd-sql ./bd-sql
COPY deploy/init.sh ./init.sh
COPY deploy/etl-login.sql ./etl-login.sql

RUN chmod +x ./init.sh

ENTRYPOINT ["/bin/bash", "/scripts/init.sh"]
