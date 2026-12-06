#!/usr/bin/env bash
# Inicialización del OLTP y del login de solo lectura para el ETL de BigQuery.
#
# Modos:
#   INIT_MODE=oltp  Crea/verifica la base transaccional y, si corresponde, carga el seed.
#   INIT_MODE=all   Igual que oltp (se conserva por compatibilidad).
set -euo pipefail

trap 'status=$?; echo "[db-init] ERROR: inicialización interrumpida (código $status). No se borraron datos automáticamente; revise el primer error anterior."; exit "$status"' ERR

MODE="${INIT_MODE:-oltp}"
SQLCMD=/opt/mssql-tools18/bin/sqlcmd
if [ ! -x "$SQLCMD" ]; then
  SQLCMD=/opt/mssql-tools/bin/sqlcmd
fi

# sqlcmd lee la contraseña de esta variable; no se pasa por argv.
export SQLCMDPASSWORD="${MSSQL_SA_PASSWORD:-}"

run() {
  echo "[db-init] ejecutando $1"
  "$SQLCMD" -S sqlserver -U sa -C -b -I -i "$1"
}

wait_for_sqlserver() {
  echo "[db-init] esperando a sqlserver..."
  until "$SQLCMD" -S sqlserver -U sa -C -b -I -Q "SELECT 1" >/dev/null 2>&1; do
    sleep 3
  done
}

database_exists() {
  local name="$1"
  local result
  result=$("$SQLCMD" -S sqlserver -U sa -C -b -I -h -1 -W \
    -Q "SET NOCOUNT ON; SELECT ISNULL(DB_ID(N'${name}'), 0);" | tr -d '[:space:]')
  [ -n "$result" ] && [ "$result" != "0" ]
}

drop_database() {
  local name="$1"
  "$SQLCMD" -S sqlserver -U sa -C -b -I -Q \
    "IF DB_ID(N'${name}') IS NOT NULL BEGIN ALTER DATABASE [${name}] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [${name}]; END;"
}

init_extract_login() {
  if [ -z "${ETL_DB_USER:-}" ] || [ -z "${ETL_DB_PASSWORD:-}" ]; then
    echo "[db-init] ETL_DB_USER/ETL_DB_PASSWORD no definidos: se omite el login etl_reader."
    return
  fi
  if [[ ! "$ETL_DB_USER" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
    echo "[db-init] ETL_DB_USER solo puede contener letras, números y guion bajo; debe comenzar con letra o guion bajo" >&2
    exit 1
  fi

  local etl_password_sql
  etl_password_sql=$(printf '%s' "$ETL_DB_PASSWORD" | sed "s/'/''/g")
  "$SQLCMD" -S sqlserver -U sa -C -b -I \
    -v "ETL_DB_USER=$ETL_DB_USER" "ETL_DB_PASSWORD=$etl_password_sql" \
    -i /scripts/etl-login.sql
}

init_oltp() {
  if [ "${RESET_DB:-false}" = "true" ]; then
    echo "[db-init] RESET_DB=true: eliminando OLTP"
    drop_database "prevencion_cognitiva_oltp"
  fi

  if database_exists "prevencion_cognitiva_oltp"; then
    echo "[db-init] OLTP existente: se omite creación"
  else
    run /scripts/bd-sql/bd-transaccional.sql
  fi

  # Migraciones idempotentes para OLTPs creados con versiones anteriores
  # (p. ej. ubicacion.ciudad, requerida por el ETL hacia BigQuery).
  run /scripts/bd-sql/00_migraciones.sql

  # En modo demostración el seed se ejecuta también sobre una base existente.
  # Es idempotente: sus INSERT usan IF NOT EXISTS / NOT EXISTS, y el objetivo
  # del KPI (SEED_BI_TARGET) se pasa como variable de sqlcmd.
  if [ "${SEED_DATA:-false}" = "true" ]; then
    SEED_BI_TARGET="${SEED_BI_TARGET:-1049}"
    if [[ ! "$SEED_BI_TARGET" =~ ^[0-9]+$ ]]; then
      echo "[db-init] SEED_BI_TARGET inválido: '$SEED_BI_TARGET' (se esperaba un entero)" >&2
      exit 1
    fi
    echo "[db-init] SEED_DATA=true: ejecutando seed de demostración (idempotente, objetivo $SEED_BI_TARGET)"
    "$SQLCMD" -S sqlserver -U sa -C -b -I -v "SEED_BI_TARGET=$SEED_BI_TARGET" -i /scripts/bd-sql/seed-data.sql
  fi

  init_extract_login
}

case "$MODE" in
  oltp|all)
    wait_for_sqlserver
    init_oltp
    echo "[db-init] OLTP y login de extracción inicializados"
    ;;
  *)
    echo "[db-init] INIT_MODE inválido: $MODE (use oltp o all)" >&2
    exit 1
    ;;
esac
