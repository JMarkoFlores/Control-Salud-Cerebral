# Runbook de operación

> **Propósito:** comandos para operar y diagnosticar el ETL.
> **Audiencia:** operadores.
> **Última actualización:** 2026-12-02.

## Ejecutar

```bash
gcloud run jobs execute etl-mart --region=us-central1 --wait
```

## Ver ejecuciones

```bash
gcloud run jobs executions list --job=etl-mart --region=us-central1 --limit=10
```

## Logs

```bash
gcloud logging read \
  'resource.type="cloud_run_job" AND resource.labels.job_name="etl-mart"' \
  --limit=50 --format='value(timestamp,textPayload)'
```

## Auditoría

```bash
bq query --use_legacy_sql=false \
  'SELECT * FROM `prevencion_cognitiva_mart.ETL_RUNS` ORDER BY inicio DESC LIMIT 5'
```

```bash
bq query --use_legacy_sql=false \
  'SELECT * FROM `prevencion_cognitiva_mart.VALIDACIONES` WHERE execution_id="<RUN_ID>"'
```

## Reintentar

```bash
gcloud run jobs execute etl-mart --region=us-central1 --wait
```

El job es idempotente: dimensiones con `MERGE`, hechos con reemplazo atómico.

## Rotar token de extracción

1. Generar token nuevo en Dokploy (`EXTRACT_TOKEN`).
2. Actualizar secreto:
   ```bash
   printf '%s' "$NEW_TOKEN" | gcloud secrets versions add extract-api-token --data-file=-
   ```
3. Redesplegar `etl-extract`.
4. Ejecutar el job y verificar.

## Rotar credenciales del BI

1. Crear nueva clave de `bi-reader`.
2. Actualizar `BQ_CREDENTIALS_JSON` en Dokploy.
3. Redesplegar `bi-backend`.
4. Revocar la clave anterior.

## Incidentes

| Síntoma | Revisar |
|---|---|
| `etl-mart` falla en extracción | `etl-extract` logs, token, red Dokploy |
| Falla en carga | Esquema staging, archivo NDJSON, permisos `etl-runner` |
| Falla en validación | `VALIDACIONES`, duplicados, metas, periodos |
| Dashboard sin datos | `DATA_SOURCE=bigquery`, `BQ_*`, vistas autorizadas |
| Botón no dispara | `GCP_*`, `etl-trigger`, `run.developer` |

## Checklist de cierre de F4/F7

- [ ] Comandos verificados.
- [ ] Logs enlazados.
- [ ] Procedimiento de rotación probado.
- [ ] Documentación actualizada.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial | — |
