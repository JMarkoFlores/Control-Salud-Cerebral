# `etl-extract` — extracción de solo lectura

> **Propósito:** documentar el servicio que expone las tablas del OLTP como NDJSON para el ETL.
> **Audiencia:** operadores de Dokploy y equipo de datos.
> **Última actualización:** 2026-12-02.

## Responsabilidad

`etl-extract` corre en Dokploy, dentro de la red de Docker, y consulta SQL Server con el login `etl_reader` (`db_datareader`). No escribe, no expone el puerto 1433 y no accede a BigQuery.

## Endpoints

| Método | Ruta | Auth | Respuesta |
|---|---|---|---|
| GET | `/health` | No | `{ ok: true }` |
| GET | `/v1/extract/persona` | Bearer | NDJSON |
| GET | `/v1/extract/ubicacion` | Bearer | NDJSON |
| GET | `/v1/extract/cuenta_rol` | Bearer | NDJSON |
| GET | `/v1/extract/meta_semanal` | Bearer | NDJSON |
| GET | `/v1/extract/sesion_fisica` | Bearer | NDJSON |
| GET | `/v1/extract/contacto_social` | Bearer | NDJSON |
| GET | `/v1/extract/confirmacion_diaria` | Bearer | NDJSON |
| GET | `/v1/extract/control_programado` | Bearer | NDJSON |
| GET | `/v1/extract/resultado_control` | Bearer | NDJSON |

## Variables

```env
PORT=4100
TZ=America/Lima
ETL_DB_SERVER=sqlserver
ETL_DB_PORT=1433
ETL_DB_DATABASE=prevencion_cognitiva_oltp
ETL_DB_USER=etl_reader
ETL_DB_PASSWORD=<PASSWORD>
ETL_DB_ENCRYPT=true
ETL_DB_TRUST_SERVER_CERTIFICATE=true
EXTRACT_TOKEN=<TOKEN_32+>
```

## Login SQL

`deploy/etl-login.sql` crea `etl_reader` con `db_datareader`. El script se ejecuta desde `deploy/init.sh` cuando `ETL_DB_USER` y `ETL_DB_PASSWORD` están definidos.

Verificación:

```sql
SELECT name FROM sys.server_principals WHERE name = 'etl_reader';
USE prevencion_cognitiva_oltp;
SELECT IS_ROLEMEMBER('db_datareader', 'etl_reader'); -- 1
```

## Prueba

```bash
curl -H "Authorization: Bearer $EXTRACT_TOKEN" \
  https://etl.<DOMINIO>/v1/extract/persona | head
```

Resultado esperado: una línea JSON por fila. Sin token: HTTP 401. Token incorrecto: HTTP 401. Tabla no permitida: HTTP 404.

## Despliegue

- Servicio `etl-extract` en `docker-compose.yml`.
- Dominio HTTPS en Dokploy hacia `etl-extract:4100`.
- No publicar 1433.
- Compose define `ETL_DB_REQUEST_TIMEOUT` en 900000 ms para permitir extracción de tablas grandes.

## Troubleshooting

| Síntoma | Causa probable | Acción |
|---|---|---|
| 401 | Token distinto entre Dokploy y Cloud Run | Rotar y sincronizar `EXTRACT_TOKEN` |
| 500 | `etl_reader` sin permisos o SQL Server caído | Revisar logs y `db_datareader` |
| 404 | Tabla no incluida en la allowlist | Revisar `etl-extract/src/tables.ts` |
| Timeout | Consulta pesada o red | Revisar `ETL_DB_REQUEST_TIMEOUT` y logs |

## Checklist de cierre de F1

- [ ] Servicio desplegado con HTTPS.
- [ ] `curl` de las 9 tablas documentado.
- [ ] Token rotado y guardado en Dokploy/Secret Manager.
- [ ] `etl_reader` no puede escribir.
- [ ] Evidencia enlazada.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial | — |
