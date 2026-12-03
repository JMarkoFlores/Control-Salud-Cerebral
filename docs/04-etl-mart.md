# `etl-mart` — Cloud Run Job

> **Propósito:** documentar el job que carga el Data Mart en BigQuery.
> **Audiencia:** equipo de datos y operadores GCP.
> **Última actualización:** 2026-12-02.

## Flujo

1. Ejecuta `01_DDL.sql` (los datasets ya los crea `infra/00_setup.sh`).
2. Registra `ETL_RUNS` en `EN_EJECUCION`.
3. Extrae las 9 tablas desde `etl-extract` a `/tmp`.
4. Carga staging con batch load (`WRITE_TRUNCATE`).
5. Ejecuta `02_Dimensiones.sql` (MERGE).
6. Ejecuta `03_Hechos.sql` (`CREATE OR REPLACE TABLE ... AS SELECT`).
7. Ejecuta `04_Vistas.sql`.
8. Ejecuta `05_Validacion.sql` (`ASSERT`).
9. Actualiza `ETL_RUNS` a `OK` o `ERROR`.

## Variables

```env
EXTRACT_API_URL=https://etl.<DOMINIO>/v1/extract
EXTRACT_API_TOKEN=<SECRETO>
BQ_PROJECT_ID=<PROJECT_ID>
BQ_LOCATION=US
BQ_DATASET_STG=mart_stg
BQ_DATASET_MART=prevencion_cognitiva_mart
BQ_DATASET_BI=bi
BQ_MAX_BYTES_BILLED=2000000000
TZ=America/Lima
```

## Ejecución manual

```bash
gcloud run jobs execute etl-mart --region=us-central1 --wait
```

En local, el job busca los SQL en `etl/sql`. Para ejecutarlo contra `bd-bq/`:

```bash
SQL_DIR=../bd-bq pnpm dev
```

## Auditoría

```sql
SELECT * FROM `prevencion_cognitiva_mart.ETL_RUNS`
ORDER BY inicio DESC
LIMIT 5;
```

```sql
SELECT * FROM `prevencion_cognitiva_mart.VALIDACIONES`
WHERE execution_id = '<RUN_ID>'
ORDER BY prueba;
```

## Validaciones

- Grano duplicado en hábitos/controles.
- M5 > M6.
- M5 incoherente con `estado_datos`.
- Huérfanos en dimensiones.
- Semana sin 2 hábitos; mes sin 4 factores.
- Periodos futuros.
- Porcentaje sin denominador.
- FCM evaluable incompleto.

Si una validación falla, el job termina con código ≠ 0 y `ETL_RUNS.estado = ERROR`.

## Idempotencia

- Dimensiones: `MERGE` por ID de negocio.
- Hechos: reemplazo atómico con `CREATE OR REPLACE TABLE`.
- Staging: `WRITE_TRUNCATE`.
- `key_persona`: estable; nunca se regenera.

## Checklist de cierre de F3

- [ ] Job ejecutado de punta a punta.
- [ ] `ETL_RUNS` en `OK`.
- [ ] `VALIDACIONES` sin errores.
- [ ] Evidencia de counts y consultas.
- [ ] Documentación actualizada.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial | — |
