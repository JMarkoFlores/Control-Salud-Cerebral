# Guía de despliegue paso a paso — BigQuery + Cloud Run Jobs

> **Propósito:** llevar el repositorio desde cero hasta el dashboard funcionando con BigQuery.
> **Audiencia:** quien despliega en Dokploy y Google Cloud.
> **Última actualización:** 2026-12-02.
> **Documentos relacionados:** [`06-despliegue-gcp.md`](06-despliegue-gcp.md), [`05-despliegue-dokploy.md`](05-despliegue-dokploy.md), [`09-operacion-runbook.md`](09-operacion-runbook.md), [`14-plan-implementacion.md`](14-plan-implementacion.md).

## 0. Orden correcto (importante)

La lista de pasos es correcta en intención, pero **el orden práctico cambia** porque `GCP_CREDENTIALS_JSON` y `BQ_CREDENTIALS_JSON` son claves de service accounts que todavía no existen antes de `00_setup.sh`.

Orden recomendado:

```text
0. Preflight (cuenta, facturación, gcloud, dominio)
1. 00_setup.sh (proyecto, datasets, SAs, roles)
2. Crear claves de etl-trigger y bi-reader + base64
3. Variables en Dokploy (incluidas las claves)
4. Desplegar sqlserver + db-init + etl-extract y probar HTTPS
5. Crear secreto extract-api-token (mismo EXTRACT_TOKEN)
6. 01_deploy_etl.sh (Cloud Run Job)
7. 02_scheduler.sh (cron diario)
8. Ejecutar etl-mart una vez y validar
9. Desplegar bi-backend/bi-frontend y verificar dashboard
10. Desplegar backend/frontend con GCP_* y probar el botón manual
11. Presupuesto, evidencias y cierre de documentación
```

---

## 1. Preflight

### 1.1 Herramientas

En la máquina desde la que despliegas:

```bash
gcloud --version
bq --version
docker --version
pnpm --version
openssl version
```

### 1.2 Cuenta y proyecto

```bash
gcloud auth login
gcloud auth application-default login   # solo para pruebas locales de verify:bq
gcloud config set project <PROJECT_ID>
```

Comprueba facturación (BigQuery necesita billing para DML; el sandbox no sirve para el ETL):

```bash
gcloud billing projects describe <PROJECT_ID>
```

Si no tiene cuenta de facturación:

```bash
gcloud billing accounts list
gcloud billing projects link <PROJECT_ID> --billing-account=<BILLING_ACCOUNT_ID>
```

> No uses BigQuery Sandbox: no permite `MERGE/INSERT/UPDATE` y expira tablas a los 60 días.

### 1.3 Dominio

Necesitas un subdominio para la extracción:

```text
etl.<TU_DOMINIO>  →  etl-extract:4100
```

Configúralo en Dokploy **después** de desplegar el servicio. El certificado TLS lo emite Traefik/Let's Encrypt.

---

## 2. Ejecutar `00_setup.sh`

Desde la raíz del repositorio:

```bash
PROJECT_ID=<PROJECT_ID> \
BQ_LOCATION=US \
REGION=us-central1 \
./infra/00_setup.sh
```

Qué crea:

- APIs de BigQuery, Cloud Run, Scheduler, Secret Manager, Artifact Registry y Cloud Build.
- Datasets `mart_stg`, `prevencion_cognitiva_mart`, `bi`.
- Service accounts:
  - `etl-runner@...`
  - `bi-reader@...`
  - `etl-trigger@...`
  - `scheduler-invoker@...`
- Roles base y repositorio de imágenes.

Verifica:

```bash
bq ls
gcloud iam service-accounts list --filter="email:etl-runner OR email:bi-reader OR email:etl-trigger"
```

> Si `bq mk` responde `already exists`, es normal: el script es idempotente.
> El script usa `bq update` para el IAM de dataset porque
> `bq add-iam-policy-binding` puede requerir allowlisting.

### 2.1 Presupuesto

En **Cloud Billing → Budgets & alerts**, crea un presupuesto:

- Monto: USD 1.
- Alertas: 50 %, 90 %, 100 %.
- Opcional: deshabilitar servicios al 100 % (solo si estás seguro).

---

## 3. Crear claves de service account

> Estas claves son largas y sensibles. No las subas al repositorio, no las pegues en capturas y bórralas del disco después de guardarlas en el gestor de secretos.

```bash
gcloud iam service-accounts keys create /tmp/etl-trigger.json \
  --iam-account=etl-trigger@<PROJECT_ID>.iam.gserviceaccount.com

gcloud iam service-accounts keys create /tmp/bi-reader.json \
  --iam-account=bi-reader@<PROJECT_ID>.iam.gserviceaccount.com
```

Genera base64 **sin saltos de línea**:

```bash
base64 -w0 /tmp/etl-trigger.json
base64 -w0 /tmp/bi-reader.json
```

Guarda cada salida como secreto en tu gestor. Luego:

```bash
rm /tmp/etl-trigger.json /tmp/bi-reader.json
```

> `GCP_CREDENTIALS_JSON` = base64 de `etl-trigger`.
> `BQ_CREDENTIALS_JSON` = base64 de `bi-reader`.

---

## 4. Configurar variables en Dokploy

En Dokploy, abre el proyecto → **Environment** y carga:

| Variable | Dónde obtenerla |
|---|---|
| `MSSQL_SA_PASSWORD` | contraseña fuerte para SQL Server |
| `MSSQL_PID` | `Developer` |
| `MSSQL_MEMORY_LIMIT_MB` | `1536` |
| `TZ` | `America/Lima` |
| `JWT_SECRET` | `openssl rand -base64 48` |
| `JWT_EXPIRES_IN` | `7d` |
| `DB_DATABASE` | `prevencion_cognitiva_oltp` |
| `SEED_DATA` | `true` solo para demo |
| `RESET_DB` | `false` |
| `ETL_DB_USER` | `etl_reader` |
| `ETL_DB_PASSWORD` | contraseña fuerte para el login de lectura |
| `EXTRACT_TOKEN` | `openssl rand -base64 48` |
| `GCP_PROJECT_ID` | `<PROJECT_ID>` |
| `GCP_REGION` | `us-central1` |
| `ETL_JOB_NAME` | `etl-mart` |
| `GCP_CREDENTIALS_JSON` | base64 del SA `etl-trigger` |
| `BQ_PROJECT_ID` | `<PROJECT_ID>` |
| `BQ_LOCATION` | `US` |
| `BQ_DATASET_BI` | `bi` |
| `BQ_DATASET_MART` | `prevencion_cognitiva_mart` |
| `BQ_CREDENTIALS_JSON` | base64 del SA `bi-reader` |
| `BQ_MAX_BYTES_BILLED` | `100000000` |
| `BI_ADMIN_USER` | usuario administrador del dashboard |
| `BI_ADMIN_PASSWORD_HASH` | `pnpm hash -- "TuContraseña"` (entre comillas simples por los `$`) |
| `BI_JWT_SECRET` | `openssl rand -base64 48` |
| `BI_JWT_EXPIRES_IN` | `8h` |
| `VITE_GOOGLE_MAPS_API_KEY` | opcional |

Notas:

- Si usas un archivo `.env`, las claves base64 deben ir entre comillas simples.
- No existen `BI_DB_*`, `RESET_MART` ni `db-mart-init` en esta arquitectura.
- `ETL_DB_PASSWORD` debe cumplir la política de SQL Server (`CHECK_POLICY=ON`).

---

## 5. Desplegar SQL Server, `db-init` y `etl-extract`

En Dokploy despliega el stack. El orden interno es:

```text
sqlserver → db-init → etl-extract → backend/frontend
```

`db-init` crea el OLTP, carga el seed si `SEED_DATA=true` y configura `etl_reader`.

Si `db-init` ya había corrido antes de definir `ETL_DB_PASSWORD`, fuerza una ejecución:

```bash
docker compose -f docker-compose.prod.yml --env-file .env run --rm db-init
```

o ejecuta `deploy/etl-login.sql` manualmente con `sqlcmd`.

Luego crea el dominio de Dokploy:

```text
etl.<TU_DOMINIO> → servicio etl-extract → puerto 4100
```

Prueba:

```bash
curl -fsS https://etl.<TU_DOMINIO>/health
# {"ok":true,"service":"etl-extract",...}

curl -H "Authorization: Bearer $EXTRACT_TOKEN" \
  https://etl.<TU_DOMINIO>/v1/extract/persona | head
```

Resultado esperado: líneas JSON. Sin token: 401. Si falla, revisa logs de `etl-extract` y `etl_reader`.

---

## 6. Crear el secreto `extract-api-token`

Usa **el mismo** `EXTRACT_TOKEN` que pusiste en Dokploy.

Si el secreto no existe:

```bash
read -r -s EXTRACT_TOKEN
printf '%s' "$EXTRACT_TOKEN" | gcloud secrets create extract-api-token --data-file=-
```

Si ya existe:

```bash
printf '%s' "$EXTRACT_TOKEN" | gcloud secrets versions add extract-api-token --data-file=-
```

Da acceso al job:

```bash
gcloud secrets add-iam-policy-binding extract-api-token \
  --member=serviceAccount:etl-runner@<PROJECT_ID>.iam.gserviceaccount.com \
  --role=roles/secretmanager.secretAccessor
```

Verifica:

```bash
gcloud secrets versions access latest --secret=extract-api-token | head -c 8
```

---

## 7. Desplegar el Cloud Run Job

Desde la raíz del repositorio:

```bash
PROJECT_ID=<PROJECT_ID> \
EXTRACT_API_URL=https://etl.<TU_DOMINIO>/v1/extract \
./infra/01_deploy_etl.sh
```

El script:

1. Construye la imagen con `etl/Dockerfile`.
2. La sube a Artifact Registry.
3. Crea/actualiza `etl-mart` con `etl-runner`.
4. Monta `EXTRACT_API_TOKEN` desde Secret Manager.

Verifica:

```bash
gcloud run jobs describe etl-mart --region=us-central1
```

---

## 8. Crear el cron

```bash
PROJECT_ID=<PROJECT_ID> ./infra/02_scheduler.sh
```

Verifica:

```bash
gcloud scheduler jobs describe etl-mart-diario --location=us-central1
```

Zona: `America/Lima`. Horario: `0 2 * * *`.

---

## 9. Primera ejecución y validación

```bash
gcloud run jobs execute etl-mart --region=us-central1 --wait
```

Luego:

```bash
gcloud run jobs executions list --job=etl-mart --region=us-central1 --limit=5
```

Auditoría:

```bash
bq query --use_legacy_sql=false \
  'SELECT * FROM `prevencion_cognitiva_mart.ETL_RUNS` ORDER BY inicio DESC LIMIT 5'
```

Validaciones:

```bash
bq query --use_legacy_sql=false \
  'SELECT * FROM `prevencion_cognitiva_mart.VALIDACIONES` ORDER BY prueba'
```

Resultado esperado: `ETL_RUNS.estado = OK`; `VALIDACIONES.errores = 0` en todas las filas.

Si falla:

```bash
gcloud logging read \
  'resource.type="cloud_run_job" AND resource.labels.job_name="etl-mart"' \
  --limit=100 --format='value(timestamp,textPayload)'
```

Errores típicos:

| Error | Causa | Acción |
|---|---|---|
| HTTP 401 en extracción | Token distinto entre Dokploy y Secret Manager | Sincronizar `EXTRACT_TOKEN` |
| HTTP 500 en extracción | `etl_reader` sin permisos o SQL Server caído | Revisar `db-init`/logs |
| `Access Denied` BigQuery | SA `etl-runner` sin rol | Revisar `00_setup.sh` |
| Error de sintaxis SQL | Primera ejecución en BigQuery | Revisar log, corregir `bd-bq/` y redesplegar |
| `ETL_RUNS` vacío | Falló antes de auditar | Revisar Cloud Logging |

---

## 10. Autorizar las vistas y desplegar el dashboard

### 10.1 Vistas autorizadas

`bi-reader` solo tiene `dataViewer` sobre `bi`. Para que las vistas lean el mart:

1. BigQuery → dataset `prevencion_cognitiva_mart` → **Sharing** → **Authorize views**.
2. Agrega:
   - `bi.v_IndicadoresSemanales`
   - `bi.v_ControlesDetalle`
   - `bi.v_IndicadorFCM`
   - `bi.v_Indicadores`
   - `bi.v_ResumenIndicadores`

Alternativa temporal (menos mínimo privilegio): dar `dataViewer` a `bi-reader` sobre `prevencion_cognitiva_mart` y retirarlo después.

### 10.2 `bi-backend` y `bi-frontend`

Variables ya cargadas en Dokploy (`DATA_SOURCE=bigquery`, `BQ_*`). Redespliega ambos servicios.

Prueba local de la API:

```bash
cd dashboard-bi/backend
cp .env.example .env
# Completar DATA_SOURCE=bigquery, BQ_*, ADMIN_*, JWT_SECRET
pnpm verify:bq
```

Resultado esperado: totales de API = `bi.v_Indicadores`; lectura directa de `DIM_PERSONA` denegada (o advertencia si falta autorizar vistas).

En el navegador:

- Login del dashboard.
- Filtros por año/mes/semana/distrito/sexo/edad.
- Gráficos de Google Charts.
- Badge “BigQuery”.

---

## 11. Desplegar la app transaccional con disparo manual

Variables `GCP_*` ya cargadas. Redespliega `backend` y `frontend`.

Prueba:

1. Entra como administrador.
2. **Reportes Analíticos → Actualizar Data Mart**.
3. Debe responder “ETL iniciado…”, luego mostrar filas y fecha de corte.
4. Si falla:
   - 503: falta `GCP_PROJECT_ID`/credenciales.
   - 502: Cloud Run rechazó la ejecución; revisar `etl-trigger` y `run.developer`.
   - La UI espera 10 minutos; si expira, revisa Cloud Run Jobs.

---

## 12. Cierre y evidencias

Actualiza:

- `docs/10-pruebas-aceptacion.md`: marcar pruebas y enlazar evidencias.
- `docs/README.md`: estado de fases.
- `docs/09-operacion-runbook.md`: comandos verificados y logs.
- `docs/14-plan-implementacion.md`: notas de ejecución.

Checklist final:

```markdown
- [ ] `etl-extract` responde por HTTPS y exige token
- [ ] `etl_reader` solo puede leer
- [ ] `ETL_RUNS` tiene una ejecución OK
- [ ] `VALIDACIONES` sin errores
- [ ] `bi.v_Indicadores` devuelve datos
- [ ] Dashboard con Google Charts funciona
- [ ] Botón manual dispara el job
- [ ] Scheduler ejecuta a las 02:00 America/Lima
- [ ] Presupuesto y `BQ_MAX_BYTES_BILLED` configurados
- [ ] Documentación actualizada y sin secretos
```

---

## 13. Rollback

- **Dashboard BI:** volver a la imagen anterior o `DATA_SOURCE=mock` para una demo. Los datos de BigQuery no se pierden.
- **Job ETL:** desplegar una imagen anterior con `gcloud run jobs update etl-mart --image=<imagen-anterior> --region=us-central1`.
- **OLTP:** `db-init` solo gestiona el OLTP; no hay `db-mart-init`.
- **Mart SQL Server legado:** restaurar `db-mart-init` y los scripts T-SQL desde el historial de Git solo si realmente se necesita volver atrás; documentar la causa.

---

## 14. Notas de seguridad

- Las claves de service account son de larga duración. Rótalas y, cuando puedas, mueve `bi-backend` a Cloud Run para usar la service account de runtime sin clave.
- No expongas `sqlserver:1433`.
- No pongas `BQ_CREDENTIALS_JSON` ni `GCP_CREDENTIALS_JSON` en el frontend.
- No incluyas tokens, claves ni capturas con datos personales en `docs/evidencias/`.
