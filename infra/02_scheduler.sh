#!/usr/bin/env bash
# Crea o actualiza el cron diario de Cloud Scheduler.
# Uso: PROJECT_ID=mi-proyecto ./infra/02_scheduler.sh
set -euo pipefail

PROJECT_ID="${PROJECT_ID:?define PROJECT_ID}"
REGION="${REGION:-us-central1}"
SCHEDULE="${SCHEDULE:-0 2 * * *}"
TIME_ZONE="${TIME_ZONE:-America/Lima}"
JOB_NAME="${JOB_NAME:-etl-mart-diario}"
INVOKER="scheduler-invoker@$PROJECT_ID.iam.gserviceaccount.com"
URI="https://run.googleapis.com/v2/projects/$PROJECT_ID/locations/$REGION/jobs/etl-mart:run"

if gcloud scheduler jobs describe "$JOB_NAME" --location="$REGION" >/dev/null 2>&1; then
  gcloud scheduler jobs update http "$JOB_NAME" \
    --location="$REGION" \
    --schedule="$SCHEDULE" \
    --time-zone="$TIME_ZONE" \
    --uri="$URI" \
    --http-method=POST \
    --oauth-service-account-email="$INVOKER" \
    --message-body='{}'
else
  gcloud scheduler jobs create http "$JOB_NAME" \
    --location="$REGION" \
    --schedule="$SCHEDULE" \
    --time-zone="$TIME_ZONE" \
    --uri="$URI" \
    --http-method=POST \
    --oauth-service-account-email="$INVOKER" \
    --message-body='{}'
fi

echo "[scheduler] $JOB_NAME programado: $SCHEDULE ($TIME_ZONE)"
