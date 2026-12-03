# Despliegue en Google Cloud

> **Propósito:** documentar la preparación del proyecto GCP, IAM, job y Scheduler.
> **Audiencia:** administrador de GCP.
> **Última actualización:** 2026-12-02.

## 1. Proyecto y APIs

```bash
export PROJECT_ID="<PROJECT_ID>"
export LOCATION="US"
export REGION="us-central1"
gcloud config set project "$PROJECT_ID"
gcloud services enable \
  bigquery.googleapis.com run.googleapis.com cloudscheduler.googleapis.com \
  secretmanager.googleapis.com artifactregistry.googleapis.com cloudbuild.googleapis.com
```

## 2. Datasets

```bash
bq --location="$LOCATION" mk --dataset "$PROJECT_ID:mart_stg"
bq --location="$LOCATION" mk --dataset "$PROJECT_ID:prevencion_cognitiva_mart"
bq --location="$LOCATION" mk --dataset "$PROJECT_ID:bi"
```

## 3. Service accounts

| SA | Rol |
|---|---|
| `etl-runner` | `bigquery.dataEditor` en `mart_stg`, `prevencion_cognitiva_mart` y `bi`; `bigquery.jobUser`; `secretmanager.secretAccessor` |
| `bi-reader` | `bigquery.dataViewer` en `bi`; `bigquery.jobUser`; vistas autorizadas |
| `etl-trigger` | `run.developer`; `bigquery.dataViewer` en `prevencion_cognitiva_mart`; `bigquery.jobUser` |
| `scheduler-invoker` | `run.invoker` sobre `etl-mart` |

El script `infra/00_setup.sh` crea datasets, SAs y permisos base.

> **Estado de ejecución (2026-12-03, proyecto `inteligenciadenegocios-516004`):**
> datasets y SAs creados; roles de proyecto aplicados; dataset IAM verificado
> (`etl-runner` WRITER en `mart_stg`, `prevencion_cognitiva_mart` y `bi`,
> `etl-trigger` READER en el mart, `bi-reader` READER en `bi`);
> `extract-api-token` creado y `etl-runner` con `secretmanager.secretAccessor`.
> `etl-mart` ejecutado correctamente (`ETL_RUNS=OK`, 36 hábitos y 36 controles),
> 5 vistas creadas y autorizadas; `bi-reader` consulta `bi.v_Indicadores` y no
> puede leer `DIM_PERSONA`. Pendiente: redesplegar el dashboard en Dokploy.
>
> **Nota:** `bq add-iam-policy-binding` requiere allowlisting en este proyecto.
> `00_setup.sh` usa `bq update` sobre el JSON del dataset para asignar IAM de dataset,
> que es idempotente y no depende de esa feature.

## 4. Secreto del token

```bash
read -r -s EXTRACT_TOKEN
printf '%s' "$EXTRACT_TOKEN" | gcloud secrets create extract-api-token --data-file=-
```

El mismo valor va en Dokploy como `EXTRACT_TOKEN`.

## 5. Job

```bash
PROJECT_ID="$PROJECT_ID" \
EXTRACT_API_URL="https://etl.<DOMINIO>/v1/extract" \
./infra/01_deploy_etl.sh
```

## 6. Scheduler

```bash
PROJECT_ID="$PROJECT_ID" ./infra/02_scheduler.sh
```

## 7. Verificación

```bash
gcloud run jobs executions list --job=etl-mart --region=us-central1 --limit=5
bq query --use_legacy_sql=false \
  'SELECT * FROM `prevencion_cognitiva_mart.ETL_RUNS` ORDER BY inicio DESC LIMIT 5'
```

## Checklist de cierre de F0/F4

- [ ] APIs habilitadas.
- [ ] Datasets creados.
- [ ] SAs y roles aplicados.
- [ ] Secreto creado.
- [ ] Job y Scheduler existen.
- [ ] Ejecución manual y programada verificadas.
- [ ] Presupuesto con alerta configurado.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial | — |
