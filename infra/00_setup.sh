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

# `bq add-iam-policy-binding` requiere allowlisting en algunos proyectos.
# Se usa `bq update` sobre el JSON del dataset, que es idempotente y conserva
# los accesos existentes.
grant_dataset_role() {
  local dataset="$1"
  local member="$2"
  local role="$3"
  local tmp
  tmp=$(mktemp)
  bq show --format=prettyjson "$PROJECT_ID:$dataset" > "$tmp"
  python3 - "$tmp" "$member" "$role" <<'PY'
import json
import sys

path, member, role = sys.argv[1], sys.argv[2], sys.argv[3]
with open(path, encoding="utf-8") as handle:
    data = json.load(handle)
access = data.setdefault("access", [])
exists = any(
    entry.get("userByEmail") == member and entry.get("role") == role
    for entry in access
)
if not exists:
    access.append({"role": role, "userByEmail": member})
with open(path, "w", encoding="utf-8") as handle:
    json.dump(data, handle, indent=2, ensure_ascii=False)
PY
  bq update --source "$tmp" "$PROJECT_ID:$dataset"
  rm -f "$tmp"
}

create_sa etl-runner "ETL Data Mart BigQuery"
create_sa bi-reader "Dashboard BI BigQuery (solo lectura)"
create_sa etl-trigger "Disparo del Cloud Run Job desde Dokploy"
create_sa scheduler-invoker "Cloud Scheduler invoca etl-mart"

# ETL: escribe staging y mart, ejecuta jobs y lee el token.
grant_dataset_role "$STG_DATASET" "etl-runner@$PROJECT_ID.iam.gserviceaccount.com" "WRITER"
grant_dataset_role "$MART_DATASET" "etl-runner@$PROJECT_ID.iam.gserviceaccount.com" "WRITER"
gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:etl-runner@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/bigquery.jobUser" --quiet

# BI: el ETL crea las vistas y bi-reader solo las lee.
grant_dataset_role "$BI_DATASET" "etl-runner@$PROJECT_ID.iam.gserviceaccount.com" "WRITER"
grant_dataset_role "$BI_DATASET" "bi-reader@$PROJECT_ID.iam.gserviceaccount.com" "READER"
gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:bi-reader@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/bigquery.jobUser" --quiet

# Autoriza las vistas de `bi` sobre el dataset del Mart. Sin esto, `bi-reader`
# puede leer la vista pero no las tablas DIM_*/FACT_* que la componen.
# Ejecutar este script de nuevo después del primer `etl-mart` si las vistas aún
# no existían al configurar el proyecto.
authorize_view() {
  local view="$1"
  local tmp
  tmp=$(mktemp)
  bq show --format=prettyjson "$PROJECT_ID:$MART_DATASET" > "$tmp"
  python3 - "$tmp" "$PROJECT_ID" "$BI_DATASET" "$view" <<'PY'
import json
import sys

path, project, dataset, table = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
with open(path, encoding="utf-8") as handle:
    data = json.load(handle)
access = data.setdefault("access", [])
entry = {"view": {"projectId": project, "datasetId": dataset, "tableId": table}}
if not any(item.get("view") == entry["view"] for item in access):
    access.append(entry)
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(data, handle, indent=2, ensure_ascii=False)
PY
  bq update --source "$tmp" "$PROJECT_ID:$MART_DATASET" >/dev/null
  rm -f "$tmp"
}

for view in \
  v_IndicadoresSemanales \
  v_ControlesDetalle \
  v_IndicadorFCM \
  v_Indicadores \
  v_ResumenIndicadores \
  v_ActividadPorTipo; do
  if bq show "$PROJECT_ID:$BI_DATASET.$view" >/dev/null 2>&1; then
    authorize_view "$view"
  else
    echo "[infra] AVISO: $view no existe aún; vuelve a ejecutar este script después del primer etl-mart."
  fi
done

# Trigger: ejecuta jobs y lee ETL_RUNS.
gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:etl-trigger@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/run.developer" --quiet
grant_dataset_role "$MART_DATASET" "etl-trigger@$PROJECT_ID.iam.gserviceaccount.com" "READER"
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
