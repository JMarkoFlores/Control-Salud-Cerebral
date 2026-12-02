#!/usr/bin/env bash
# Prepara el proyecto GCP para el Data Mart en BigQuery.
# Uso: PROJECT_ID=mi-proyecto ./infra/00_setup.sh
set -euo pipefail

PROJECT_ID="${PROJECT_ID:?define PROJECT_ID}"
LOCATION="${BQ_LOCATION:-US}"
REGION="${REGION:-us-central1}"
REPO="${ARTIFACT_REPO:-control-salud-cerebral}"
STG_DATASET="${STG_DATASET:-mart_stg}"
MART_DATASET="${MART_DATASET:-prevencion_cognitiva_mart}"
BI_DATASET="${BI_DATASET:-bi}"

echo "[infra] proyecto=$PROJECT_ID location=$LOCATION region=$REGION"

gcloud config set project "$PROJECT_ID"

gcloud services enable \
  bigquery.googleapis.com \
  run.googleapis.com \
  cloudscheduler.googleapis.com \
  secretmanager.googleapis.com \
  artifactregistry.googleapis.com \
  cloudbuild.googleapis.com

bq --location="$LOCATION" mk --dataset "$PROJECT_ID:$STG_DATASET" 2>/dev/null || true
bq --location="$LOCATION" mk --dataset "$PROJECT_ID:$MART_DATASET" 2>/dev/null || true
bq --location="$LOCATION" mk --dataset "$PROJECT_ID:$BI_DATASET" 2>/dev/null || true

gcloud artifacts repositories describe "$REPO" --location="$REGION" >/dev/null 2>&1 || \
  gcloud artifacts repositories create "$REPO" \
    --repository-format=docker \
    --location="$REGION" \
    --description="Imágenes del ETL de Salud Cerebral"

create_sa() {
  local name="$1"
  local display="$2"
  gcloud iam service-accounts describe "$name@$PROJECT_ID.iam.gserviceaccount.com" >/dev/null 2>&1 || \
    gcloud iam service-accounts create "$name" --display-name="$display"
}

create_sa etl-runner "ETL Data Mart BigQuery"
create_sa bi-reader "Dashboard BI BigQuery (solo lectura)"
create_sa etl-trigger "Disparo del Cloud Run Job desde Dokploy"
create_sa scheduler-invoker "Cloud Scheduler invoca etl-mart"

# ETL: escribe staging y mart, ejecuta jobs y lee el token.
bq add-iam-policy-binding --member="serviceAccount:etl-runner@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/bigquery.dataEditor" "$PROJECT_ID:$STG_DATASET"
bq add-iam-policy-binding --member="serviceAccount:etl-runner@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/bigquery.dataEditor" "$PROJECT_ID:$MART_DATASET"
gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:etl-runner@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/bigquery.jobUser" --quiet

# BI: solo lectura del dataset de vistas. Las vistas deben autorizarse sobre el mart.
bq add-iam-policy-binding --member="serviceAccount:bi-reader@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/bigquery.dataViewer" "$PROJECT_ID:$BI_DATASET"
gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:bi-reader@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/bigquery.jobUser" --quiet

# Trigger: ejecuta jobs y lee ETL_RUNS.
gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:etl-trigger@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/run.developer" --quiet
bq add-iam-policy-binding --member="serviceAccount:etl-trigger@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/bigquery.dataViewer" "$PROJECT_ID:$MART_DATASET"
gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:etl-trigger@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/bigquery.jobUser" --quiet

# Scheduler: invoca el job. Se puede restringir al job cuando exista.
gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:scheduler-invoker@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/run.invoker" --quiet

# Secreto del token (si ya existe). Si aún no existe, se crea en el paso indicado abajo.
gcloud secrets add-iam-policy-binding extract-api-token \
  --member="serviceAccount:etl-runner@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/secretmanager.secretAccessor" --quiet 2>/dev/null || true

cat <<'EOF'

[infra] Siguiente paso: crear el secreto del token de extracción (no lo guardes en el repo):
  read -r -s EXTRACT_TOKEN
  printf '%s' "$EXTRACT_TOKEN" | gcloud secrets create extract-api-token --data-file=-

Luego despliega el job con infra/01_deploy_etl.sh y el cron con infra/02_scheduler.sh.
Configura un presupuesto con alerta en Cloud Billing (USD 0/1) y BQ_MAX_BYTES_BILLED.
EOF
