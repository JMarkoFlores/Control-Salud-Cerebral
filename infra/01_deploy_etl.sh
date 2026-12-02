#!/usr/bin/env bash
# Construye y despliega el Cloud Run Job etl-mart.
# Uso: PROJECT_ID=mi-proyecto EXTRACT_API_URL=https://etl... ./infra/01_deploy_etl.sh
set -euo pipefail

PROJECT_ID="${PROJECT_ID:?define PROJECT_ID}"
REGION="${REGION:-us-central1}"
REPO="${ARTIFACT_REPO:-control-salud-cerebral}"
IMAGE="${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/etl:latest"
EXTRACT_API_URL="${EXTRACT_API_URL:?define EXTRACT_API_URL}"
BQ_LOCATION="${BQ_LOCATION:-US}"
STG_DATASET="${STG_DATASET:-mart_stg}"
MART_DATASET="${MART_DATASET:-prevencion_cognitiva_mart}"
BI_DATASET="${BI_DATASET:-bi}"
MAX_BYTES="${BQ_MAX_BYTES_BILLED:-2000000000}"

echo "[etl] construyendo $IMAGE"
gcloud builds submit \
  --config=infra/cloudbuild-etl.yaml \
  --substitutions="_IMAGE=$IMAGE" \
  .

echo "[etl] desplegando job etl-mart"
gcloud run jobs deploy etl-mart \
  --image="$IMAGE" \
  --region="$REGION" \
  --service-account="etl-runner@$PROJECT_ID.iam.gserviceaccount.com" \
  --cpu=1 \
  --memory=1Gi \
  --task-timeout=3600s \
  --max-retries=1 \
  --parallelism=1 \
  --set-env-vars="EXTRACT_API_URL=$EXTRACT_API_URL,BQ_PROJECT_ID=$PROJECT_ID,BQ_LOCATION=$BQ_LOCATION,BQ_DATASET_STG=$STG_DATASET,BQ_DATASET_MART=$MART_DATASET,BQ_DATASET_BI=$BI_DATASET,BQ_MAX_BYTES_BILLED=$MAX_BYTES,TZ=America/Lima" \
  --set-secrets="EXTRACT_API_TOKEN=extract-api-token:latest"

echo "[etl] job desplegado. Ejecuta:"
echo "  gcloud run jobs execute etl-mart --region=$REGION --wait"
