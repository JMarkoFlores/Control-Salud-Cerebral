# Documentación — Data Mart BigQuery

> **Propósito:** índice de la implementación del Data Mart dimensional en BigQuery, manteniendo el OLTP en SQL Server/Dokploy y el dashboard React + Google Charts.
> **Audiencia:** equipo del proyecto, administradores de Dokploy y GCP, jurado académico.
> **Última actualización:** 2026-12-02.
> **Estado:** implementación en curso; sustituir “pendiente” por evidencia real al ejecutar cada fase.

## Regla de actualización

Después de cada comando o decisión relevante:

1. Registrar fecha y entorno.
2. Registrar comando y resultado esperado/obtenido.
3. Registrar decisión o pendiente.
4. Enlazar evidencia (log o captura) sin datos personales.
5. Confirmar que no se incluyeron secretos.

Ninguna fase se cierra sin completar su **gate de documentación**.

## Mapa de documentos

| Documento | Contenido | Fase |
|---|---|---|
| [01-arquitectura.md](01-arquitectura.md) | Diagrama, componentes y decisiones | F0 |
| [02-bigquery-modelo.md](02-bigquery-modelo.md) | Datasets, tablas, claves, particiones y vistas | F2 |
| [03-etl-extract.md](03-etl-extract.md) | Servicio `etl-extract`, auth y login SQL | F1 |
| [04-etl-mart.md](04-etl-mart.md) | Cloud Run Job, SQL, validaciones y auditoría | F3 |
| [05-despliegue-dokploy.md](05-despliegue-dokploy.md) | Compose, variables, dominios y rollback | F1/F5/F6 |
| [06-despliegue-gcp.md](06-despliegue-gcp.md) | Proyecto, datasets, IAM, job y Scheduler | F0/F4 |
| [07-dashboard-bi.md](07-dashboard-bi.md) | BI backend, BigQuery, vistas autorizadas y Google Charts | F5 |
| [08-disparo-manual.md](08-disparo-manual.md) | Botón, endpoints, polling y errores | F6 |
| [09-operacion-runbook.md](09-operacion-runbook.md) | Ejecución, logs, reintentos y rotación | F4/F7 |
| [10-pruebas-aceptacion.md](10-pruebas-aceptacion.md) | Casos de prueba y evidencias | F3/F7 |
| [11-migracion-legado.md](11-migracion-legado.md) | Retiro de `db-mart-init` y scripts T-SQL legados | F7 |
| [12-costos.md](12-costos.md) | Free tier y control de costos | F0 |
| [13-seguridad.md](13-seguridad.md) | Secretos, IAM y datos de salud | F0/F1/F5 |
| [14-plan-implementacion.md](14-plan-implementacion.md) | Plan completo usado para implementar el repositorio | F0–F7 |
| [15-guia-despliegue.md](15-guia-despliegue.md) | Guía paso a paso, orden de ejecución y troubleshooting | F0–F7 |
| [plantillas/plantilla-fase.md](plantillas/plantilla-fase.md) | Plantilla de cierre de fase | F0 |

## Estado por fase

| Fase | Código | Despliegue / evidencia |
|---|---|---|
| F0 Preparación GCP | completado | IAM, datasets, SAs y secreto |
| F1 `etl-extract` + login | completado | `curl` 200 + NDJSON |
| F2 Modelo BigQuery | completado | 8 tablas + 5 vistas |
| F3 ETL `etl-mart` | completado | `ETL_RUNS=OK`, 36+36 filas, validaciones 0 |
| F4 Job + Scheduler | completado | job `etl-mart`, cron `etl-mart-diario` |
| F5 BI backend BigQuery | código verificado | `verify:bq` OK; falta redeploy en Dokploy |
| F6 Disparo manual | código listo | pendiente de probar en Dokploy |
| F7 Integración y limpieza | parcial | `db-mart-init` retirado; falta dashboard final |

> El código y la documentación están implementados. Las fases se marcan como completadas cuando se ejecuten en GCP/Dokploy y se adjunten evidencias.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Creación del índice y de la estructura documental | — |
