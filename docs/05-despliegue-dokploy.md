# Despliegue en Dokploy

> **Propósito:** documentar los cambios de compose, variables y dominios.
> **Audiencia:** operador de Dokploy.
> **Última actualización:** 2026-12-02.

## Servicios

| Servicio | Cambio |
|---|---|
| `sqlserver` | Sin cambios; no expone 1433 en producción |
| `db-init` | Solo OLTP + seed + login `etl_reader` |
| `etl-extract` | Nuevo; HTTPS interno 4100 |
| `backend` | Nuevo bloque GCP para disparar el job |
| `bi-backend` | `DATA_SOURCE=bigquery`; sin `BI_DB_*` |
| `bi-frontend` | Sin cambios; Google Charts |
| `db-mart-init` | **Eliminado** |

## Dominios

| Dominio | Servicio | Puerto |
|---|---|---|
| App transaccional | `frontend` | 80 |
| Dashboard BI | `bi-frontend` | 80 |
| Extracción ETL | `etl-extract` | 4100 |
| CloudBeaver | `cloudbeaver` | 8978 |

No crear dominio para `sqlserver`.

## Variables nuevas

```env
ETL_DB_USER=etl_reader
ETL_DB_PASSWORD=<PASSWORD>
EXTRACT_TOKEN=<TOKEN_32+>

GCP_PROJECT_ID=<PROJECT_ID>
GCP_REGION=us-central1
ETL_JOB_NAME=etl-mart
GCP_CREDENTIALS_JSON=<BASE64_SA_ETL_TRIGGER>
BQ_DATASET_MART=prevencion_cognitiva_mart

BQ_PROJECT_ID=<PROJECT_ID>
BQ_LOCATION=US
BQ_DATASET_BI=bi
BQ_CREDENTIALS_JSON=<BASE64_SA_BI_READER>
BQ_MAX_BYTES_BILLED=100000000
```

Genera el valor base64 de una service account sin imprimirlo en logs:

```bash
base64 -w0 sa-bi-reader.json
```

## Orden de despliegue

1. Definir variables en Dokploy.
2. Desplegar `sqlserver` y `db-init`.
3. Verificar `etl_reader`.
4. Desplegar `etl-extract`; probar `curl`.
5. Desplegar `bi-backend` y `bi-frontend`.
6. Desplegar `backend` y `frontend`.
7. Ejecutar `etl-mart` manualmente antes de probar el dashboard.

## Rollback

- Mantener la imagen anterior de `bi-backend` con `DATA_SOURCE=sqlserver` hasta validar BigQuery.
- Si se retiró `db-mart-init`, volver a incluirlo temporalmente solo si se necesita el Mart SQL Server.
- Los scripts T-SQL legados ya no están en el repositorio; si se necesita el rollback, recuperarlos desde el historial de Git.

## Checklist de cierre de F1/F5/F6

- [ ] Variables cargadas sin secretos en texto plano del repo.
- [ ] Dominio `etl-extract` con HTTPS.
- [ ] `bi-backend` conecta a BigQuery.
- [ ] `backend` dispara el job.
- [ ] Evidencia de despliegue.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial | — |
