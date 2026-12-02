# Arquitectura — Data Mart BigQuery

> **Propósito:** describir la arquitectura objetivo y las decisiones cerradas.
> **Audiencia:** equipo técnico y jurado.
> **Última actualización:** 2026-12-02.

## Diagrama

```text
Dokploy / VPS
┌─────────────────────────────────────────────────────────────┐
│ App transaccional ──► SQL Server (OLTP)                     │
│                              ▲                              │
│                              │ SELECT (etl_reader)          │
│                       ┌──────┴────────┐                     │
│                       │ etl-extract   │ HTTPS + Bearer token │
│                       │ Node/TS       │ NDJSON               │
│                       └──────┬────────┘                     │
└──────────────────────────────┼──────────────────────────────┘
                               │
                    ┌──────────▼───────────┐
                    │ Cloud Run Job        │
                    │ etl-mart             │
                    └──────────┬───────────┘
                               │ batch load + SQL
                    ┌──────────▼─────────────────────────┐
                    │ BigQuery                           │
                    │  mart_stg                          │
                    │  prevencion_cognitiva_mart         │
                    │  bi                                │
                    └──────────▲─────────────────────────┘
                               │ BigQuery client
                    ┌──────────┴───────────┐
                    │ bi-backend (Dokploy) │
                    └──────────▲───────────┘
                               │ HTTPS /api
                    ┌──────────┴───────────┐
                    │ bi-frontend (React)  │
                    │ Google Charts        │
                    └──────────────────────┘

Cloud Scheduler ──► Cloud Run Job (02:00 America/Lima)
App backend ──────► Cloud Run Job (disparo manual)
```

## Decisiones

| Tema | Decisión |
|---|---|
| OLTP | SQL Server en Dokploy, sin cambios |
| Extracción | `etl-extract` con login `etl_reader` de solo lectura y token |
| Data Mart | BigQuery con datasets `mart_stg`, `prevencion_cognitiva_mart`, `bi` |
| Nombres | Se conservan `DIM_*`, `FACT_*`, `bi.v_*` |
| ETL | Cloud Run Job `etl-mart` + Cloud Scheduler |
| BI | `bi-backend` en Dokploy, `bi-frontend` React + Google Charts |
| Disparo | Manual desde el panel admin + cron diario |
| Seguridad | Sin exponer 1433; token y service accounts de mínimo privilegio |

## Flujo

1. `etl-extract` lee las 9 tablas del OLTP y devuelve NDJSON.
2. `etl-mart` carga staging en BigQuery con batch load.
3. Ejecuta `02_Dimensiones.sql`, `03_Hechos.sql`, `04_Vistas.sql` y `05_Validacion.sql`.
4. Registra la ejecución en `mart.ETL_RUNS`.
5. `bi-backend` consulta las vistas `bi.*` y entrega JSON a Google Charts.
6. El botón “Actualizar Data Mart” dispara el job y consulta `ETL_RUNS`.

## Checklist de cierre de F0

- [ ] Diagrama validado con el equipo.
- [ ] Decisiones registradas.
- [ ] Enlaces a `docs/06-despliegue-gcp.md`, `docs/12-costos.md` y `docs/13-seguridad.md`.
- [ ] Sin secretos.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial | — |
