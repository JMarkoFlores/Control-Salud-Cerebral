# Disparo manual del ETL

> **Propósito:** documentar el botón “Actualizar Data Mart”.
> **Audiencia:** equipo de aplicación y BI.
> **Última actualización:** 2026-12-02.

## Flujo

```text
ReportesAdmin.tsx
  POST /admin/datamart/refresh
    → backend genera runId
    → Cloud Run API jobs.run (override RUN_ID)
    → 202 { runId, estado: EN_EJECUCION }
  GET /admin/datamart/refresh/:runId (cada 3 s)
    → backend consulta ETL_RUNS
    → { estado, filas, fechaCorte, duracionMs, mensaje }
```

## Endpoints

| Método | Ruta | Respuesta |
|---|---|---|
| POST | `/api/v1/admin/datamart/refresh` | 202 `{ success, data: { runId, estado } }` |
| GET | `/api/v1/admin/datamart/refresh/:runId` | `{ success, data: { estado, filas, ... } }` |

Solo `ADMIN` autenticado.

## Variables

```env
GCP_PROJECT_ID=<PROJECT_ID>
GCP_REGION=us-central1
ETL_JOB_NAME=etl-mart
GCP_CREDENTIALS_JSON=<BASE64_SA_ETL_TRIGGER>
BQ_DATASET_MART=prevencion_cognitiva_mart
```

## Permisos del SA

- `run.jobs.run`
- `run.jobs.get`
- `run.executions.get`
- `bigquery.dataViewer` en `prevencion_cognitiva_mart`
- `bigquery.jobUser` (para consultar `ETL_RUNS`)

## Errores

| Estado | Significado |
|---|---|
| `EN_EJECUCION` | El job no ha terminado o no ha escrito la fila |
| `OK` | Data Mart actualizado |
| `ERROR` | Revisar `ETL_RUNS.mensaje`, Cloud Logging y `VALIDACIONES` |
| Timeout UI | 10 minutos; revisar Cloud Run Jobs |

## Checklist de cierre de F6

- [ ] Botón dispara el job.
- [ ] Polling muestra progreso.
- [ ] Éxito muestra filas y fecha de corte.
- [ ] Error muestra mensaje.
- [ ] Evidencia enlazada.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial | — |
