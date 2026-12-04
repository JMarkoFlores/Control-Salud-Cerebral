# Plan de implementación — Data Mart BigQuery + ETL Cloud Run Jobs

> **Estado:** implementado en código el 2026-12-02; despliegue en GCP/Dokploy pendiente.  
> **Última actualización:** 2026-12-02.  
> **Nota:** este documento es la copia del plan usado para implementar el repositorio. Las evidencias de despliegue se registran en `docs/10-pruebas-aceptacion.md`.
>
> **Ejecución 2026-12-03:** en el proyecto `inteligenciadenegocios-516004` se crearon datasets, service accounts, roles de proyecto, IAM de dataset, claves de `etl-trigger`/`bi-reader` y el secreto `extract-api-token`. Se desplegó `etl-extract`, se ejecutó `etl-mart` con éxito (`ETL_RUNS=OK`, 36 hábitos y 36 controles), se crearon y autorizaron las 5 vistas, y `verify:bq` confirmó que `bi-reader` lee las vistas pero no `DIM_PERSONA`. Pendiente: redesplegar el dashboard en Dokploy y probar el disparo manual.
> **Alcance:** mover el Data Mart dimensional de SQL Server a BigQuery, manteniendo el OLTP en SQL Server/Dokploy y el dashboard React + Google Charts.  
> **Regla de oro:** ninguna fase se marca como terminada hasta que su documentación esté actualizada y enlazada. Cada vez que se ejecute un comando o se tome una decisión, se registra en la documentación de la fase.

---

## 0. Decisiones cerradas

| Tema | Decisión |
|---|---|
| OLTP | SQL Server en Dokploy, sin cambios |
| Extracción | Servicio `etl-extract` en Dokploy, login SQL `etl_reader` de solo lectura y token |
| Data Mart | BigQuery: datasets `mart_stg`, `prevencion_cognitiva_mart`, `bi` |
| Nombres | Se conservan `DIM_*`, `FACT_*`, `bi.v_*` |
| ETL | Cloud Run Job `etl-mart` + Cloud Scheduler |
| Dashboard | React + `react-google-charts`, sin cambios visuales |
| BI backend | Se queda en Dokploy, con credenciales GCP en variables/secreto |
| Disparo | Manual desde “Actualizar Data Mart” + cron diario |
| Documentación | Obligatoria al cierre de cada fase; se actualiza después de cada ejecución relevante |

---

## 1. Arquitectura objetivo

```text
┌────────────────────────── Dokploy / VPS ──────────────────────────┐
│  App transaccional ──► SQL Server (OLTP)                          │
│                              ▲                                    │
│                              │ SELECT (login etl_reader)          │
│                       ┌──────┴────────┐                           │
│                       │ etl-extract   │  HTTPS + Bearer token     │
│                       │ (Node/TS)     │  NDJSON                   │
│                       └──────┬────────┘                           │
└──────────────────────────────┼────────────────────────────────────┘
                               │
                    ┌──────────▼───────────┐
                    │ Cloud Run Job        │
                    │ etl-mart (Node/TS)   │
                    │ @google-cloud/bigquery│
                    └──────────┬───────────┘
                               │ batch load + SQL
                    ┌──────────▼─────────────────────────┐
                    │ BigQuery                           │
                    │  mart_stg  (staging)               │
                    │  prevencion_cognitiva_mart         │
                    │  bi        (vistas autorizadas)    │
                    └──────────▲─────────────────────────┘
                               │ BigQuery client
                    ┌──────────┴───────────┐
                    │ bi-backend (Node/TS) │  Dokploy
                    └──────────▲───────────┘
                               │ HTTPS /api
                    ┌──────────┴───────────┐
                    │ bi-frontend (React)  │
                    │ Google Charts        │
                    └──────────────────────┘

Cloud Scheduler ──► Cloud Run Job (cron diario, America/Lima)
```

---

## 2. Mapa de documentación

Toda la documentación nueva vive en `docs/`. Cada documento debe enlazarse desde `docs/README.md` y, cuando corresponda, desde el `README.md` raíz.

| Documento | Propósito | Se crea/actualiza en |
|---|---|---|
| `docs/README.md` | Índice, mapa de lectura y estado de la implementación | F0, F7 |
| `docs/01-arquitectura.md` | Diagrama, componentes, flujo de datos, decisiones (ADR) | F0, F7 |
| `docs/02-bigquery-modelo.md` | Datasets, tablas, columnas, claves, particiones, vistas y mapeo con la Tabla 4 | F2 |
| `docs/03-etl-extract.md` | Servicio `etl-extract`, endpoints, auth, login SQL, token, troubleshooting | F1 |
| `docs/04-etl-mart.md` | Cloud Run Job, pasos, SQL, variables, validaciones, auditoría, idempotencia | F3 |
| `docs/05-despliegue-dokploy.md` | Cambios en compose, variables, dominios, despliegue y rollback | F1, F5, F6 |
| `docs/06-despliegue-gcp.md` | Proyecto, APIs, datasets, service accounts, IAM, job, scheduler, secretos | F0, F4 |
| `docs/07-dashboard-bi.md` | Cambios del BI backend, BigQuery, vistas autorizadas, costo, Google Charts | F5 |
| `docs/08-disparo-manual.md` | Flujo del botón, endpoints, polling, errores y permisos | F6 |
| `docs/09-operacion-runbook.md` | Ejecutar ETL, ver logs, reintentar, rotar token/clave, incidentes | F4, F7 |
| `docs/10-pruebas-aceptacion.md` | Casos de prueba, evidencias, resultados esperados | F3, F7 |
| `docs/11-migracion-legado.md` | Qué se retira (`db-mart-init`, scripts T-SQL legados), transición y rollback | F7 |
| `docs/12-costos.md` | Free tier, presupuesto, límites, control de costos | F0 |
| `docs/13-seguridad.md` | Secretos, IAM, datos de salud, rotación, mínimo privilegio | F0, F1, F5 |
| `docs/plantillas/plantilla-fase.md` | Plantilla para documentar cada fase | F0 |
| `bd-bq/README.md` | Orden de scripts y mapeo T-SQL → GoogleSQL | F2 |
| `dashboard-bi/README.md` | Actualización de variables y despliegue con BigQuery | F5 |

### Regla de actualización

Después de **cada comando relevante** o **cada decisión**, actualizar el documento de la fase con:

1. Fecha y entorno.
2. Comando ejecutado.
3. Resultado esperado.
4. Resultado obtenido.
5. Decisión tomada o pendiente.
6. Enlace a evidencia (log, captura o salida de terminal).
7. Confirmación de que no se incluyeron secretos.

---

## 3. Convenciones de documentación

- Idioma: español.
- Formato: Markdown.
- No incluir secretos, tokens, contraseñas ni claves de service account.
- Usar placeholders: `<PROJECT_ID>`, `<REGION>`, `<TOKEN>`, `<PASSWORD>`.
- Cada documento inicia con:
  ```markdown
  # Título
  > Propósito:
  > Audiencia:
  > Prerrequisitos:
  > Última actualización:
  > Dueño:
  ```
- Cada documento termina con una tabla de cambios:
  ```markdown
  ## Cambios
  | Fecha | Cambio | Autor |
  |---|---|---|
  ```
- Los comandos deben ir en bloques `bash` y acompañados de “Resultado esperado”.
- Los diagramas usan bloques `text` o Mermaid.
- Las capturas de pantalla van en `docs/evidencias/` y no deben contener datos personales.
- Todo documento nuevo se enlaza desde `docs/README.md`.
- Si un documento queda obsoleto, se marca como `LEGADO` y se enlaza al reemplazo.

---

## 4. Plantilla de cierre de fase

Copiar esta plantilla al final de cada fase y completarla antes de avanzar.

```markdown
### Gate de documentación — F<N>

- [ ] Documento(s) de la fase creados/actualizados: `<rutas>`
- [ ] Comandos ejecutados registrados con resultado esperado y obtenido
- [ ] Decisiones y pendientes registrados
- [ ] Evidencias enlazadas (logs/capturas)
- [ ] Sin secretos ni datos personales en la documentación
- [ ] `docs/README.md` actualizado
- [ ] `README.md` raíz actualizado si cambió la arquitectura
- [ ] Cambios revisados por otra persona (si aplica)
- [ ] Fase marcada como completada en `docs/README.md`

> **No avanzar a la siguiente fase hasta que este gate esté completo.**
```

---

## 5. Fases de implementación

### F0 — Preparación GCP y base documental (0.5–1 día)

**Objetivo:** dejar proyecto, datasets, service accounts, presupuesto y documentación base listos.

**Tareas paso a paso:**

1. Crear/seleccionar el proyecto GCP y registrar `PROJECT_ID`, `PROJECT_NUMBER`, región y ubicación de BigQuery.
2. Habilitar APIs:
   ```bash
   gcloud services enable \
     bigquery.googleapis.com \
     run.googleapis.com \
     cloudscheduler.googleapis.com \
     secretmanager.googleapis.com \
     artifactregistry.googleapis.com \
     cloudbuild.googleapis.com
   ```
3. Crear datasets:
   ```bash
   bq mk --location=US mart_stg
   bq mk --location=US prevencion_cognitiva_mart
   bq mk --location=US bi
   ```
4. Crear service accounts:
   - `etl-runner`
   - `bi-reader`
   - `etl-trigger`
   - `scheduler-invoker`
5. Asignar roles según `docs/06-despliegue-gcp.md`.
6. Crear presupuesto con alerta en USD 0/1.
7. Crear `docs/` y los documentos base:
   - `docs/README.md`
   - `docs/01-arquitectura.md`
   - `docs/06-despliegue-gcp.md`
   - `docs/12-costos.md`
   - `docs/13-seguridad.md`
   - `docs/plantillas/plantilla-fase.md`
8. Documentar todos los IDs, nombres y comandos ejecutados.

**Documentación de la fase:**

- `docs/06-despliegue-gcp.md`: proyecto, APIs, datasets, SAs, roles, presupuesto.
- `docs/12-costos.md`: free tier y límites.
- `docs/13-seguridad.md`: modelo de permisos.
- `docs/01-arquitectura.md`: diagrama y decisiones.
- `docs/README.md`: índice inicial.

**Gate de documentación F0:**

```markdown
- [ ] docs/06-despliegue-gcp.md completo con IDs y comandos
- [ ] docs/12-costos.md con presupuesto y límites
- [ ] docs/13-seguridad.md con SAs y roles
- [ ] docs/01-arquitectura.md con diagrama
- [ ] docs/README.md enlaza los documentos
- [ ] Sin secretos
```

> **Al terminar F0:** actualizar `docs/06-despliegue-gcp.md` con la salida real de `bq ls` y `gcloud iam service-accounts list`; luego marcar el gate.

---

### F1 — `etl-extract` + login de lectura (2–3 días)

**Objetivo:** exponer las 9 tablas del OLTP como NDJSON seguro, sin abrir el puerto 1433.

**Tareas paso a paso:**

1. Crear `deploy/etl-login.sql` con el login `etl_reader` y `db_datareader`.
2. Actualizar `deploy/init.sh`:
   - mantener `init_oltp`;
   - eliminar `init_mart`;
   - ejecutar `etl-login.sql`.
3. Crear `etl-extract/` con Node 24 + TypeScript + `mssql` + Express/Fastify.
4. Implementar:
   - `GET /health`;
   - `GET /v1/extract/:tabla` con allowlist;
   - NDJSON;
   - `Authorization: Bearer <EXTRACT_TOKEN>`;
   - rate limit, timeout y `Cache-Control: no-store`.
5. Agregar el servicio a `docker-compose.yml` y `docker-compose.prod.yml`.
6. Configurar dominio HTTPS en Dokploy hacia `etl-extract:4100`.
7. Probar con `curl` cada tabla.
8. Verificar que `etl_reader` no puede escribir.

**Documentación de la fase:**

- `docs/03-etl-extract.md`: endpoints, auth, login, token, ejemplos `curl`, errores.
- `docs/05-despliegue-dokploy.md`: servicio, variables, dominio.
- `docs/13-seguridad.md`: login de solo lectura, token y rotación.
- `docs/10-pruebas-aceptacion.md`: pruebas de extracción.

**Gate de documentación F1:**

```markdown
- [ ] docs/03-etl-extract.md con endpoints y ejemplos curl
- [ ] docs/05-despliegue-dokploy.md con el nuevo servicio
- [ ] docs/13-seguridad.md con el modelo de token
- [ ] docs/10-pruebas-aceptacion.md con pruebas de extracción
- [ ] Evidencia de curl guardada
- [ ] Sin secretos
```

> **Al terminar F1:** actualizar `docs/03-etl-extract.md` con la URL real, la salida de `curl` y el procedimiento de rotación del token.

---

### F2 — Modelo BigQuery (2–3 días)

**Objetivo:** crear el star schema con nombres exactos y las vistas del dashboard.

**Tareas paso a paso:**

1. Crear `bd-bq/00_datasets.sql`.
2. Crear `bd-bq/01_DDL.sql` con las 6 dimensiones, 2 hechos, `ETL_RUNS` y `VALIDACIONES`.
3. Crear `bd-bq/02_Dimensiones.sql` con los `MERGE`.
4. Crear `bd-bq/03_Hechos.sql` con `CREATE OR REPLACE TABLE ... AS SELECT`.
5. Crear `bd-bq/04_Vistas.sql` con las 5 vistas de `bi`.
6. Crear `bd-bq/05_Validacion.sql` con `ASSERT` y conciliaciones.
7. Ejecutar en orden y validar con `bq query --dry_run`.
8. Comparar columnas con las que consume `dashboard-bi/backend/src/repositories/sqlserver.ts`.

**Documentación de la fase:**

- `docs/02-bigquery-modelo.md`: datasets, tablas, columnas, claves, particiones, restricciones y mapeo con la Tabla 4.
- `bd-bq/README.md`: orden de ejecución y mapeo T-SQL → GoogleSQL.
- `docs/10-pruebas-aceptacion.md`: validaciones de DDL.

**Gate de documentación F2:**

```markdown
- [ ] docs/02-bigquery-modelo.md completo
- [ ] bd-bq/README.md con orden de scripts
- [ ] docs/10-pruebas-aceptacion.md con dry-run y validaciones
- [ ] Evidencia de `bq ls` y `bq query --dry_run`
- [ ] Sin secretos
```

> **Al terminar F2:** actualizar `docs/02-bigquery-modelo.md` con el DDL final y las diferencias respecto del modelo T-SQL anterior.

---

### F3 — ETL `etl-mart` (3–4 días)

**Objetivo:** extraer, cargar, transformar, validar y auditar en un solo job.

**Tareas paso a paso:**

1. Crear `etl/` con Dockerfile, `src/` y `sql/`.
2. Implementar `extract.ts`, `load.ts`, `sql.ts`, `validate.ts`, `audit.ts`, `index.ts`.
3. Cargar staging con `bigquery.tables.load` y `WRITE_TRUNCATE`.
4. Ejecutar `MERGE` de dimensiones y `CREATE OR REPLACE` de hechos.
5. Implementar `ASSERT` de grano, M5/M6, estados, huérfanos y periodos futuros.
6. Insertar/actualizar `ETL_RUNS` con `execution_id`, estado y filas.
7. Ejecutar localmente contra `etl-extract` y corregir.
8. Documentar el flujo y los errores encontrados.

**Documentación de la fase:**

- `docs/04-etl-mart.md`: flujo, variables, SQL, validaciones, auditoría, idempotencia.
- `docs/10-pruebas-aceptacion.md`: pruebas del ETL.
- `docs/09-operacion-runbook.md`: ejecución manual y logs (borrador).

**Gate de documentación F3:**

```markdown
- [ ] docs/04-etl-mart.md completo
- [ ] docs/10-pruebas-aceptacion.md con pruebas del ETL
- [ ] docs/09-operacion-runbook.md con borrador de ejecución
- [ ] Evidencia de ejecución local y ETL_RUNS
- [ ] Sin secretos
```

> **Al terminar F3:** actualizar `docs/04-etl-mart.md` con los SQL finales, variables y resultados de validación.

---

### F4 — Cloud Run Job + Scheduler (1–2 días)

**Objetivo:** desplegar el job, programarlo y monitorearlo.

**Tareas paso a paso:**

1. Crear repositorio en Artifact Registry.
2. Construir y subir la imagen.
3. Crear/actualizar `etl-mart` con CPU, memoria, timeout, reintentos y SA.
4. Montar `EXTRACT_API_TOKEN` desde Secret Manager.
5. Crear el cron de Cloud Scheduler.
6. Configurar alerta de fallo en Cloud Monitoring.
7. Ejecutar manualmente y verificar `ETL_RUNS`.

**Documentación de la fase:**

- `docs/06-despliegue-gcp.md`: job, scheduler, IAM, secretos.
- `docs/09-operacion-runbook.md`: ejecutar, reintentar, ver logs, rotar token.

**Gate de documentación F4:**

```markdown
- [ ] docs/06-despliegue-gcp.md con job y scheduler
- [ ] docs/09-operacion-runbook.md con comandos operativos
- [ ] Evidencia de ejecución manual y programada
- [ ] Sin secretos
```

> **Al terminar F4:** actualizar `docs/09-operacion-runbook.md` con los comandos reales y los enlaces a Cloud Logging.

---

### F5 — BI backend en Dokploy (2 días)

**Objetivo:** cambiar el repositorio de SQL Server a BigQuery sin tocar los gráficos.

**Tareas paso a paso:**

1. Agregar `@google-cloud/bigquery` y quitar `mssql`.
2. Actualizar `config/env.ts` con `DATA_SOURCE=bigquery`, `BQ_*` y `BQ_CREDENTIALS_JSON`.
3. Crear `repositories/bigquery.ts`.
4. Normalizar `BigQueryDate`, `BigQueryTimestamp`, `BigQueryNumeric` e `INT64` string.
5. Actualizar `repositories/index.ts`, `types.ts` y `verify-bigquery.ts`.
6. Crear/actualizar `docker-compose.yml` para `bi-backend`.
7. Configurar vistas autorizadas o permisos mínimos.
8. Probar el dashboard completo.

**Documentación de la fase:**

- `docs/07-dashboard-bi.md`: cambios, variables, permisos, costo y Google Charts.
- `dashboard-bi/README.md`: nuevas variables y despliegue.
- `docs/10-pruebas-aceptacion.md`: pruebas del dashboard.

**Gate de documentación F5:**

```markdown
- [ ] docs/07-dashboard-bi.md completo
- [ ] dashboard-bi/README.md actualizado
- [ ] docs/10-pruebas-aceptacion.md con pruebas del dashboard
- [ ] Evidencia de login, filtros y gráficos
- [ ] Sin secretos
```

> **Al terminar F5:** actualizar `docs/07-dashboard-bi.md` con la configuración real y el resultado de `verify-bigquery`.

---

### F6 — Disparo manual desde “Actualizar Data Mart” (1.5 días)

**Objetivo:** que el botón actual inicie el Cloud Run Job y muestre el resultado.

**Tareas paso a paso:**

1. Agregar `@google-cloud/run` y `@google-cloud/bigquery` al backend de la app.
2. Configurar `GCP_*`, `ETL_JOB_NAME` y `GCP_CREDENTIALS_JSON`.
3. Implementar `triggerRefresh()` con `runId` y override `RUN_ID`.
4. Implementar `getRefreshStatus(runId)` contra `ETL_RUNS`.
5. Agregar rutas `POST /admin/datamart/refresh` y `GET /admin/datamart/refresh/:runId`.
6. Actualizar `ReportesAdmin.tsx` para hacer polling.
7. Probar éxito, error y timeout.

**Documentación de la fase:**

- `docs/08-disparo-manual.md`: flujo, endpoints, polling, errores, permisos.
- `docs/05-despliegue-dokploy.md`: variables del backend.
- `docs/10-pruebas-aceptacion.md`: pruebas del disparo.

**Gate de documentación F6:**

```markdown
- [ ] docs/08-disparo-manual.md completo
- [ ] docs/05-despliegue-dokploy.md actualizado
- [ ] docs/10-pruebas-aceptacion.md con pruebas del disparo
- [ ] Evidencia de botón, polling y resultado
- [ ] Sin secretos
```

> **Al terminar F6:** actualizar `docs/08-disparo-manual.md` con el flujo real y los mensajes de error.

---

### F7 — Integración, limpieza y documentación final (2 días)

**Objetivo:** retirar el Mart SQL Server, validar el flujo completo y dejar documentación de operación.

**Tareas paso a paso:**

1. Mantener `db-mart-init` y `DATA_SOURCE=sqlserver` hasta validar BigQuery.
2. Cambiar `DATA_SOURCE=bigquery` y verificar el dashboard.
3. Quitar `db-mart-init` del compose y `init_mart` de `deploy/init.sh`.
4. Reemplazar `deploy/bi-login.sql` por `etl-login.sql`.
5. Eliminar los scripts T-SQL legados del repositorio.
6. Actualizar `README.md` raíz y `docs/README.md`.
7. Ejecutar pruebas finales y registrar evidencias.
8. Revisar costos y presupuesto.

**Documentación de la fase:**

- `docs/01-arquitectura.md`: versión final.
- `docs/11-migracion-legado.md`: qué se retiró y cómo volver atrás.
- `docs/09-operacion-runbook.md`: versión final.
- `docs/10-pruebas-aceptacion.md`: evidencias finales.
- `README.md`: arquitectura y enlaces.

**Gate de documentación F7:**

```markdown
- [ ] docs/01-arquitectura.md final
- [ ] docs/11-migracion-legado.md completo
- [ ] docs/09-operacion-runbook.md final
- [ ] docs/10-pruebas-aceptacion.md con evidencias
- [ ] README.md raíz actualizado
- [ ] docs/README.md con estado final
- [ ] Sin secretos
```

> **Al terminar F7:** actualizar `docs/README.md` con el estado “implementado” y enlazar todas las evidencias.

---

## 6. Variables de entorno

### `etl-extract` (Dokploy)

```env
ETL_DB_SERVER=sqlserver
ETL_DB_PORT=1433
ETL_DB_DATABASE=prevencion_cognitiva_oltp
ETL_DB_USER=etl_reader
ETL_DB_PASSWORD=<PASSWORD>
EXTRACT_TOKEN=<TOKEN>
PORT=4100
TZ=America/Lima
```

### `etl-mart` (Cloud Run Job)

```env
EXTRACT_API_URL=https://etl.<DOMINIO>/v1/extract
EXTRACT_API_TOKEN=<SECRETO>
BQ_PROJECT_ID=<PROJECT_ID>
BQ_LOCATION=US
BQ_DATASET_STG=mart_stg
BQ_DATASET_MART=prevencion_cognitiva_mart
BQ_DATASET_BI=bi
TZ=America/Lima
```

### `bi-backend` (Dokploy)

```env
DATA_SOURCE=bigquery
BQ_PROJECT_ID=<PROJECT_ID>
BQ_LOCATION=US
BQ_DATASET_BI=bi
BQ_CREDENTIALS_JSON=<BASE64_SA_BI_READER>
```

### `backend` (app transaccional, Dokploy)

```env
GCP_PROJECT_ID=<PROJECT_ID>
GCP_REGION=us-central1
ETL_JOB_NAME=etl-mart
GCP_CREDENTIALS_JSON=<BASE64_SA_ETL_TRIGGER>
BQ_DATASET_MART=prevencion_cognitiva_mart
```

---

## 7. Runbook mínimo

```bash
# Ejecutar ETL manualmente
gcloud run jobs execute etl-mart --region=us-central1 --wait

# Ver últimas ejecuciones
gcloud run jobs executions list --job=etl-mart --region=us-central1 --limit=5

# Ver logs
gcloud logging read 'resource.type="cloud_run_job" AND resource.labels.job_name="etl-mart"' --limit=50

# Ver auditoría en BigQuery
bq query --use_legacy_sql=false \
  'SELECT * FROM `prevencion_cognitiva_mart.ETL_RUNS` ORDER BY inicio DESC LIMIT 5'

# Verificar vistas
bq query --use_legacy_sql=false \
  'SELECT * FROM `bi.v_Indicadores` LIMIT 10'
```

Cada comando del runbook debe tener su resultado esperado documentado en `docs/09-operacion-runbook.md`.

---

## 8. Pruebas de aceptación

| Prueba | Resultado esperado | Documento |
|---|---|---|
| `curl` sin token a `etl-extract` | 401 | `docs/03-etl-extract.md` |
| `curl` con token a cada tabla | NDJSON válido | `docs/03-etl-extract.md` |
| `etl_reader` intenta escribir | Error de permisos | `docs/13-seguridad.md` |
| `gcloud run jobs execute --wait` | Código 0; `ETL_RUNS=OK` | `docs/04-etl-mart.md` |
| Conteos OLTP vs staging vs hechos | Iguales | `docs/10-pruebas-aceptacion.md` |
| Grano duplicado | `ASSERT` falla | `docs/04-etl-mart.md` |
| `SELECT * FROM bi.v_Indicadores` | Devuelve datos | `docs/07-dashboard-bi.md` |
| Dashboard: login, filtros, gráficos | Funciona | `docs/07-dashboard-bi.md` |
| Botón “Actualizar Data Mart” | Inicia job y muestra filas | `docs/08-disparo-manual.md` |
| Scheduler | Ejecuta a las 02:00 America/Lima | `docs/06-despliegue-gcp.md` |
| Costos | Sin cargos fuera de free tier | `docs/12-costos.md` |

---

## 9. Riesgos y mitigaciones

| Riesgo | Mitigación | Documento |
|---|---|---|
| Token de `etl-extract` filtrado | Rotación, TLS, rate limit, logs sin datos | `docs/13-seguridad.md` |
| Job sin acceso a Dokploy | `etl-extract` por HTTPS; probar desde Cloud Shell | `docs/03-etl-extract.md` |
| BigQuery no aplica PK/UNIQUE/CHECK | `ASSERT`, validaciones y `MERGE` deduplicado | `docs/04-etl-mart.md` |
| Llaves de persona inestables | Mapeo persistente; no regenerar | `docs/02-bigquery-modelo.md` |
| Consultas costosas | `maximumBytesBilled`, particiones, clústeres, caché | `docs/12-costos.md` |
| Botón colgado | Trigger asíncrono + polling con timeout | `docs/08-disparo-manual.md` |
| Clave SA en Dokploy | Rotación, permisos mínimos, fase 2: mover BI a Cloud Run | `docs/13-seguridad.md` |
| Pérdida del Mart SQL Server | Mantener `db-mart-init` hasta validar BigQuery | `docs/11-migracion-legado.md` |
| Residencia de datos | Documentar `US`; evaluar región para datos reales | `docs/13-seguridad.md` |

---

## 10. Cronograma

| Fase | Días | Documentación asociada |
|---|---|---|
| F0 Preparación GCP | 0.5–1 | `docs/06`, `docs/12`, `docs/13`, `docs/01`, `docs/README` |
| F1 `etl-extract` + login | 2–3 | `docs/03`, `docs/05`, `docs/13`, `docs/10` |
| F2 Modelo BigQuery | 2–3 | `docs/02`, `bd-bq/README`, `docs/10` |
| F3 ETL | 3–4 | `docs/04`, `docs/09`, `docs/10` |
| F4 Job + Scheduler | 1–2 | `docs/06`, `docs/09` |
| F5 BI backend | 2 | `docs/07`, `dashboard-bi/README`, `docs/10` |
| F6 Disparo manual | 1.5 | `docs/08`, `docs/05`, `docs/10` |
| F7 Integración/limpieza/docs | 2 | `docs/01`, `docs/09`, `docs/10`, `docs/11`, `README` |
| **Total** | **14–18** | |

MVP demostrable (F0–F5): **7–9 días**.

---

## 11. Definition of Done

- [ ] `etl-extract` desplegado con HTTPS y token; SQL Server no expone 1433.
- [ ] `etl_reader` solo puede leer.
- [ ] BigQuery tiene las 6 dimensiones, 2 hechos, `ETL_RUNS` y `VALIDACIONES` con nombres exactos.
- [ ] Las 5 vistas de `bi` existen y devuelven las columnas del dashboard.
- [ ] `etl-mart` corre manualmente y por Scheduler; deja auditoría.
- [ ] El dashboard en Dokploy usa `DATA_SOURCE=bigquery` y Google Charts funciona.
- [ ] El botón “Actualizar Data Mart” dispara el job y muestra el resultado.
- [ ] `db-mart-init` y `02_ETL.sql` ya no se ejecutan en despliegue.
- [ ] Presupuesto y `maximumBytesBilled` configurados.
- [ ] **Toda la documentación de `docs/` está actualizada, enlazada y sin secretos.**
- [ ] **Cada fase tiene su gate de documentación completo.**

---

## 12. Bitácora de cambios del plan

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial del plan con fases, arquitectura y criterios de aceptación | — |
| 2026-12-02 | Se agrega mapa de documentación, plantilla de cierre de fase y gates obligatorios por fase | — |
