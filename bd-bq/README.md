# `bd-bq` — SQL del Data Mart en BigQuery

> **Propósito:** scripts GoogleSQL que reemplazan a `bd-dim-sql`.
> **Orden:** `00_setup.sh` crea los datasets (`00_datasets.sql`). El job `etl-mart` ejecuta `01` → `05`.
> **Última actualización:** 2026-12-02.

## Archivos

| Archivo | Contenido |
|---|---|
| `00_datasets.sql` | Crea `mart_stg`, `prevencion_cognitiva_mart`, `bi` (solo infraestructura; el job inicia en `01`) |
| `01_DDL.sql` | 6 dimensiones, 2 hechos, `ETL_RUNS`, `VALIDACIONES` |
| `02_Dimensiones.sql` | `MERGE` de dimensiones |
| `03_Hechos.sql` | Reemplazo de hechos |
| `04_Vistas.sql` | 5 vistas de `bi` |
| `05_Validacion.sql` | `ASSERT` y registro en `VALIDACIONES` |

## Placeholders

El job reemplaza:

- `{{PROJECT_ID}}`
- `{{LOCATION}}`
- `{{STG}}`
- `{{MART}}`
- `{{BI}}`
- `{{RUN_ID}}`

No los edites a mano en producción; el job los sustituye.

## Mapeo T-SQL → GoogleSQL

| T-SQL | GoogleSQL |
|---|---|
| `IDENTITY` | `ROW_NUMBER()` / clave determinista |
| `DATETRUNC(ISO_WEEK, ...)` | `DATE_TRUNC(..., ISOWEEK)` |
| `DATEPART(ISO_WEEK, ...)` | `EXTRACT(ISOWEEK FROM ...)` |
| `EOMONTH` | `LAST_DAY` |
| `DATEADD` | `DATE_ADD` |
| `ISNULL` | `IFNULL` |
| `CONVERT` | `CAST` |
| `TOP (1)` | `ROW_NUMBER() ... = 1` |
| `MERGE ... HOLDLOCK` | `MERGE` (sin hint) |
| `DELETE` + `INSERT` | `CREATE OR REPLACE TABLE ... AS SELECT` |
| `THROW` | `ASSERT` / `ERROR()` |
| `sys.tables` | `INFORMATION_SCHEMA.TABLES` |

## Validación local

```bash
bq query --use_legacy_sql=false --dry_run < bd-bq/01_DDL.sql
```

Sustituye los placeholders antes de ejecutar manualmente.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial | — |
