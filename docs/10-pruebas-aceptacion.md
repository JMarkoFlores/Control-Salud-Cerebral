# Pruebas de aceptación

> **Propósito:** registrar casos, resultados esperados y evidencias.
> **Audiencia:** QA y jurado.
> **Última actualización:** 2026-12-02.

| # | Prueba | Resultado esperado | Estado | Evidencia |
|---|---|---|---|---|
| 1 | `etl-extract` sin token | HTTP 401 | pendiente | — |
| 2 | `etl-extract` con token, 9 tablas | NDJSON válido | pendiente | — |
| 3 | `etl_reader` intenta `INSERT` | Error de permisos | pendiente | — |
| 4 | `etl-mart` manual | `ETL_RUNS=OK` | pendiente | — |
| 5 | Conteos OLTP vs staging | Iguales | pendiente | — |
| 6 | Conteos staging vs hechos | Iguales | pendiente | — |
| 7 | Grano duplicado | `ASSERT` falla | pendiente | — |
| 8 | M5 > M6 | `ASSERT` falla | pendiente | — |
| 9 | `SELECT * FROM bi.v_Indicadores` | Devuelve datos | pendiente | — |
| 10 | Dashboard: login | Acceso correcto | pendiente | — |
| 11 | Dashboard: filtros | Respuesta coherente | pendiente | — |
| 12 | Dashboard: Google Charts | Renderiza | pendiente | — |
| 13 | Botón “Actualizar Data Mart” | Inicia job y muestra resultado | pendiente | — |
| 14 | Scheduler | Ejecuta 02:00 America/Lima | pendiente | — |
| 15 | Lectura directa `DIM_PERSONA` por `bi-reader` | Denegada | pendiente | — |

## Preparación GCP (2026-12-02)

| Prueba | Resultado | Evidencia |
|---|---|---|
| Datasets `mart_stg`, `prevencion_cognitiva_mart`, `bi` | OK | `bq ls` |
| Service accounts `etl-runner`, `bi-reader`, `etl-trigger`, `scheduler-invoker` | OK | `gcloud iam service-accounts list` |
| Roles de proyecto | OK | IAM actualizado |
| IAM de dataset | OK | `bq show --format=prettyjson` |
| Secreto `extract-api-token` | OK, versión 1 | Secret Manager |
| Claves de `etl-trigger` y `bi-reader` | OK (guardadas fuera del repo) | IDs de clave |
| `etl-mart` ejecutado | OK (`ETL_RUNS=OK`, 36 hábitos / 36 controles) | `etl-mart-mcdm2` |
| `VALIDACIONES` | OK, 12 pruebas con 0 errores | BigQuery |
| Vistas `bi.*` creadas | OK, 5 vistas | `bq ls bi` |
| Vistas autorizadas | OK, 5 vistas | `bq show` |
| `bi-reader` consulta `bi.v_Indicadores` | OK (CAF 18, CCS 18, FCM 9) | `verify:bq` |
| `bi-reader` no lee `DIM_PERSONA` | OK, acceso denegado | `verify:bq` |

## Evidencias

Guardar capturas o logs en `docs/evidencias/` sin datos personales. Enlazar aquí.

## Checklist de cierre de F3/F7

- [ ] Todas las pruebas ejecutadas.
- [ ] Evidencias enlazadas.
- [ ] Pendientes justificados.
- [ ] Documentación actualizada.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial | — |
