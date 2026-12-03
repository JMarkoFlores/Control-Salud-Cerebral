# Control de Salud Cerebral — Prevención del Deterioro Cognitivo (G1)
> **Plataforma Web de Salud Digital, Analítica Preventiva y Gestión de Hábitos • Piloto Trujillo (Perú) para Adultos de 30 a 65 años**

Sistema integral de salud digital diseñado bajo principios de Arquitectura Limpia en Capas (**Node.js / Express + TypeScript**) y una interfaz de usuario moderna, reactiva y accesible (**React 18 + Vite + Tailwind CSS + Recharts + Lucide**), conectado a una base de datos relacional robusta en **Microsoft SQL Server**.

> **Nueva arquitectura analítica (2026):** el OLTP sigue en SQL Server/Dokploy, pero el Data Mart dimensional vive en **BigQuery**. El ETL corre en **Cloud Run Jobs + Cloud Scheduler**, la extracción se hace con `etl-extract` (solo lectura) y el dashboard React + Google Charts se conserva. Consulta [`docs/README.md`](docs/README.md) y [`bd-bq/README.md`](bd-bq/README.md).

---

## 📌 Tabla de Contenidos
1. [Descripción General](#1-descripción-general)
2. [Stack Tecnológico](#2-stack-tecnológico)
3. [Roles del Sistema y Gestión Clínica](#3-roles-del-sistema-y-gestión-clínica)
4. [Credenciales de Prueba (Demo)](#4-credenciales-de-prueba-demo)
5. [Instalación y Despliegue Local](#5-instalación-y-despliegue-local)
6. [Despliegue en VPS (Dokploy) + BigQuery](#6-despliegue-en-vps-dokploy--bigquery)
7. [Reglas de Negocio y Algoritmos Clínicos](#7-reglas-de-negocio-y-algoritmos-clínicos)
8. [Estructura del Proyecto](#8-estructura-del-proyecto)

---

## 1. Descripción General

El proyecto **Control de Salud Cerebral** tiene como objetivo prevenir y mitigar el riesgo de deterioro cognitivo y demencias en adultos de 30 a 65 años mediante el fortalecimiento de tres pilares fundamentales de la reserva neurocognitiva:

1. **Actividad Física Regular:** Registro y control de minutos semanales de ejercicio (caminata, deportes, entrenamientos).
2. **Contacto Social Significativo:** Seguimiento de interacciones cara a cara, familiares y comunitarias para estimulación afectiva y cognitiva.
3. **Control Cardiometabólico:** Vigilancia periódica de factores de riesgo vascular (presión arterial sistólica/diastólica, glucosa en ayunas, colesterol LDL e IMC).

---

## 2. Stack Tecnológico

### Backend (`/backend`)
- **Runtime:** Node.js (v24) con TypeScript en modo estricto.
- **Framework:** Express con arquitectura modular basada en Capas (Rutas $\rightarrow$ Controladores $\rightarrow$ Servicios $\rightarrow$ Repositorios).
- **Base de Datos:** Microsoft SQL Server (`mssql`), Connection Pooling y consultas 100% parametrizadas (protección contra SQL Injection).
- **Seguridad:** Autenticación JWT (`jsonwebtoken`), hash de contraseñas con salting (`bcryptjs`) y control de acceso basado en roles (RBAC).
- **Automatización de Tareas:** `node-cron` para evaluación de alertas matutinas, nocturnas y cierres semanales.
- **Zona Horaria y Región:** `America/Lima` (Perú) / Formato de semana de Lunes a Domingo.

### Frontend (`/frontend`)
- **Librería UI:** React 18 + Vite + TypeScript.
- **Estilos:** Tailwind CSS con paleta temática *Health-Tech* (Azul Petróleo `#0F4C5C`, Verde Esmeralda `#10B981`, Ámbar `#F59E0B`, Coral `#EF4444`).
- **Visualización de Datos:** Recharts (tendencias, gráficos de barras y comparativas) + Anillo SVG Gauge de Salud Cerebral.
- **Iconografía:** Lucide React.
- **Asistente:** Widget interactivo de asistencia en tiempo real.

### Base de Datos transaccional (`/bd-sql`)
- **Motor:** Microsoft SQL Server (Transact-SQL).
- **Base de Datos:** `prevencion_cognitiva_oltp`.
- **17 Tablas Normalizadas (3FN):**
  `ubicacion`, `persona`, `cuenta_rol`, `meta_semanal`, `sesion_fisica`, `contacto_social`, `confirmacion_diaria`, `control_programado`, `resultado_control`, `regla_alerta`, `ejecucion_regla`, `alerta`, `evaluacion_salud_cerebral`, `simulacion_riesgo`, `recordatorio`, `catalogo_logro`, `logro_obtenido`.

### Analítica dimensional (`/bd-bq`, `/etl`, `/etl-extract`, `/infra`)
- **Data Mart:** Google BigQuery, datasets `mart_stg`, `prevencion_cognitiva_mart` y `bi`.
- **ETL:** Cloud Run Job `etl-mart`, programado con Cloud Scheduler.
- **Extracción:** servicio `etl-extract` en Dokploy, login `etl_reader` de solo lectura.
- **Dashboard:** `dashboard-bi` con `@google-cloud/bigquery`; React + Google Charts sin cambios visuales.
- **Documentación:** [`docs/README.md`](docs/README.md).

---

## 3. Roles del Sistema y Gestión Clínica

El sistema cuenta con un modelo estricto de dos roles autorizados:

### 👤 Titular del Programa (Paciente / Participante)
- **Mi Dashboard:** Puntaje global de salud cerebral (0–100 pts), desglose por pilares y estado de la semana activa.
- **Hábitos y Metas:** Registro de sesiones de actividad física, contactos sociales y panel de confirmación diaria.
  - **Supervisión Protegida:** Las metas semanales son **solo lectura** para el titular. No pueden ser alteradas por el paciente para garantizar la validez de los resultados médicos.
- **Controles de Salud:** Registro de mediciones clínicas reales comparadas contra los rangos meta mensuales.
- **Simulador Interactivo:** Proyección de reducción de riesgo a 10 y 20 años según hábitos adoptados.
- **Mi Perfil y Seguridad:** Información del participante (correo de acceso protegido no modificable) con módulo seguro para cambio de contraseña personal.

### 🛡️ Administrador del Piloto (Médico / Especialista Clínico)
- **Dashboard Global:** Métricas consolidadas del piloto, adherencia general y alertas poblacionales de Trujillo.
- **Gestión de Participantes:** Registro y edición completa de titulares.
  - **Definición de Metas e Indicadores Clínicos:** Al crear o editar un titular, el administrador define y ajusta las metas de actividad física, contacto social y los rangos de presión arterial, glucosa, colesterol e IMC. Incluye valores clínicos por defecto recomendados para agilizar el registro.
- **Reportes Analíticos:** Exportación y visualización del avance por hábitos y controles de salud.
- **Motor de Reglas:** Configuración de umbrales para disparo de alertas preventivas.

---

## 4. Credenciales de Prueba (Demo)

> **Este repositorio es público.** Estas cuentas existen solo para la demo local del piloto.
> En producción (`SEED_DATA=false`) no deben habilitarse; si se cargan, cambia las contraseñas
> en el primer ingreso y desactiva las cuentas de ejemplo.

El sistema incluye cuentas precargadas en `seed-data.sql` con hashes reales de `bcrypt`:

| Rol | Correo Electrónico | Contraseña (solo demo local) | Descripción / Participante |
| :--- | :--- | :--- | :--- |
| **ADMIN** | `admin@saludcerebral.pe` | `Admin123!` | Administrador Central del Piloto en Trujillo |
| **TITULAR** | `carlos.mendoza@gmail.com` | `Titular123!` | Carlos Mendoza (`P-001`), 50 años, Trujillo |
| **TITULAR 2** | `maria.flores@gmail.com` | `Titular123!` | María Flores (`P-002`), 58 años, Víctor Larco |

> **Acceso Rápido:** En `/login` hay botones de demo para entrar como Titular o Administrador. El frontend no guarda ni muestra contraseñas: llama a `POST /api/v1/auth/demo-login` y el backend firma la sesión. Requiere `DEMO_LOGIN_ENABLED=true`; si está en `false` el endpoint responde 404 y la app muestra un aviso.

---

## 5. Instalación y Despliegue Local

### Requisitos Previos
- Node.js v24 y pnpm instalado.
- Microsoft SQL Server y SQL Server Management Studio (SSMS).
- Git.

### Paso 1: Configurar la Base de Datos en SQL Server
1. Abre **SSMS** y conéctate a tu instancia local de SQL Server.
2. Abre y ejecuta el script de creación:
   ```text
   bd-sql/bd-transaccional.sql
   ```
3. A continuación, abre y ejecuta el script de datos semilla:
   ```text
   bd-sql/seed-data.sql
   ```

### Paso 2: Configurar Variables de Entorno del Backend
En `backend/.env`, verifica los parámetros de conexión:
```env
PORT=4000
NODE_ENV=development

# Autenticación con Windows (SSMS):
DB_AUTH_TYPE=windows
DB_SERVER=.
DB_DATABASE=prevencion_cognitiva_oltp
DB_ODBC_DRIVER={ODBC Driver 18 for SQL Server}

# Seguridad JWT (obligatorio: 32+ caracteres aleatorios)
# Generar con: node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"
JWT_SECRET=cambia-esto-por-un-secreto-aleatorio-de-32-o-mas-caracteres
JWT_EXPIRES_IN=7d

# CORS: vacío = solo mismo origen (recomendado). Lista separada por comas si hace falta.
CORS_ORIGINS=

# Localización
TZ=America/Lima
LOCALE=es-PE
```

### Paso 3: Validar Conexión a la Base de Datos
Comprueba que el backend se comunica con las 17 tablas:
```bash
cd backend
pnpm test:db
```

### Paso 4: Levantar los Servidores

#### Terminal 1 — Backend (API en Puerto 4000)
```bash
cd backend
pnpm dev
```

#### Terminal 2 — Frontend (Vite en Puerto 5173)
```bash
cd frontend
pnpm dev
```

Abre tu navegador en: **`http://localhost:5173`**

### Paso 5: Levantar ambas aplicaciones y ambas bases con Docker

El monorepo tiene dos aplicaciones: la transaccional y el dashboard dimensional. Con Docker se levanta SQL Server para el OLTP, `etl-extract` para la extracción de solo lectura y el dashboard BI que lee BigQuery:

```bash
cp .env.example .env
# Completar MSSQL_SA_PASSWORD, JWT_SECRET y las variables BI.
docker compose -f docker-compose.yml -f docker-compose.dev.yml --env-file .env up -d --build
```

- Transaccional: `http://localhost:8080`
- Dashboard BI: `http://localhost:8081`
- SQL Server: `localhost:1433`

`db-init` crea/verifica el OLTP, carga el seed opcional y configura `etl_reader`. El Data Mart se carga en BigQuery con `etl-mart` (Cloud Run Job). Si `SEED_DATA=false`, el dashboard mostrará exactamente los participantes que existan en el OLTP; no carga datos demo.

### Paso 6: Dashboard BI con datos reales

```bash
cd dashboard-bi/backend
cp .env.example .env
# DATA_SOURCE=bigquery, BQ_*, ADMIN_*, JWT_SECRET
pnpm install --frozen-lockfile
pnpm hash -- "TuContraseñaSegura"   # copiar el hash a ADMIN_PASSWORD_HASH
pnpm verify:bq
pnpm dev
```

En otra terminal:

```bash
cd dashboard-bi/frontend
pnpm install --frozen-lockfile
pnpm dev
```

Abre `http://localhost:5174`. Más detalle en `dashboard-bi/README.md`.

---

## 6. Despliegue en VPS (Dokploy) + BigQuery

La arquitectura vigente mantiene el **OLTP en SQL Server/Dokploy** y mueve el **Data Mart dimensional a BigQuery**. El dashboard React + Google Charts se conserva. La guía detallada está en [`docs/15-guia-despliegue.md`](docs/15-guia-despliegue.md), con referencias a [`docs/05-despliegue-dokploy.md`](docs/05-despliegue-dokploy.md) y [`docs/06-despliegue-gcp.md`](docs/06-despliegue-gcp.md).

Topología:

```text
Traefik → frontend / bi-frontend (nginx :80)
        → backend :4000  ──► sqlserver :1433
        → bi-backend :4001 ──► BigQuery
        → etl-extract :4100 ──► sqlserver :1433 (solo lectura)
Cloud Scheduler / backend → Cloud Run Job etl-mart → BigQuery + etl-extract
```

### 6.1 Prerrequisitos

- VPS Linux x86-64 con **4 GB de RAM mínimo** (8 GB recomendable para SQL Server).
- DNS: `saludcerebral.<dominio>`, `bi-saludcerebral.<dominio>` y `etl.<dominio>` hacia el VPS.
- Dokploy con Docker Compose v2.20 o superior.
- Proyecto GCP con BigQuery, Cloud Run, Cloud Scheduler, Secret Manager y Artifact Registry.
- Repositorio privado en Dokploy; el repo público original queda como `upstream`.

### 6.2 Variables de entorno en Dokploy

| Variable | Valor |
|---|---|
| `MSSQL_SA_PASSWORD` | contraseña fuerte de SQL Server |
| `MSSQL_PID` | `Developer` |
| `MSSQL_MEMORY_LIMIT_MB` | `1536` (o `2048` con 8 GB) |
| `TZ` | `America/Lima` |
| `JWT_SECRET` | 32+ caracteres |
| `JWT_EXPIRES_IN` | `7d` |
| `CORS_ORIGINS` | vacío o lista por comas |
| `DEMO_LOGIN_ENABLED` | `false` en producción real |
| `DB_DATABASE` | `prevencion_cognitiva_oltp` |
| `SEED_DATA` | `true` solo para demo |
| `RESET_DB` | `false` |
| `ETL_DB_USER` | `etl_reader` |
| `ETL_DB_PASSWORD` | contraseña fuerte del login de solo lectura |
| `EXTRACT_TOKEN` | token de 32+ caracteres para `etl-extract` |
| `GCP_PROJECT_ID` | proyecto GCP |
| `GCP_REGION` | `us-central1` |
| `ETL_JOB_NAME` | `etl-mart` |
| `GCP_CREDENTIALS_JSON` | base64 del SA `etl-trigger` |
| `BQ_PROJECT_ID` | proyecto GCP |
| `BQ_LOCATION` | `US` |
| `BQ_DATASET_BI` | `bi` |
| `BQ_DATASET_MART` | `prevencion_cognitiva_mart` |
| `BQ_CREDENTIALS_JSON` | base64 del SA `bi-reader` |
| `BQ_MAX_BYTES_BILLED` | `100000000` |
| `BI_ADMIN_USER` | administrador único del dashboard |
| `BI_ADMIN_PASSWORD_HASH` | hash bcrypt entre comillas simples |
| `BI_JWT_SECRET` | 32+ caracteres |
| `BI_JWT_EXPIRES_IN` | `8h` |
| `VITE_GOOGLE_MAPS_API_KEY` | opcional |

Notas:

- No existen `RESET_MART`, `BI_DB_USER` ni `BI_DB_PASSWORD`: el Mart ya no vive en SQL Server.
- `ETL_DB_PASSWORD` se usa para crear `etl_reader` con `db_datareader`.
- Los secretos GCP se guardan como variables de Dokploy; nunca en el repositorio ni en el frontend.

### 6.3 Servicios y orden de arranque

1. `sqlserver`: OLTP.
2. `db-init`: crea el OLTP, carga el seed opcional y configura `etl_reader`.
3. `etl-extract`: servicio de extracción de solo lectura.
4. `backend`: app transaccional + disparo del ETL.
5. `frontend`: app transaccional.
6. `bi-backend`: lee BigQuery.
7. `bi-frontend`: dashboard React + Google Charts.
8. `cloudbeaver`: administración del OLTP; proteger con segunda capa.

Comandos:

```bash
# Local
docker compose -f docker-compose.yml -f docker-compose.dev.yml --env-file .env up -d --build

# Producción / Dokploy
docker compose -f docker-compose.prod.yml --env-file .env up -d --build
```

### 6.4 Domains en Dokploy

- `saludcerebral.<dominio>` → `frontend:80`.
- `bi-saludcerebral.<dominio>` → `bi-frontend:80`.
- `etl.<dominio>` → `etl-extract:4100`.

No compartas dominios: las apps usan `/api` para backends distintos. No publiques `sqlserver:1433`.

### 6.5 Actualizar el Data Mart

- **Automático:** Cloud Scheduler ejecuta `etl-mart` a las 02:00 America/Lima.
- **Manual:** **Reportes Analíticos → Actualizar Data Mart**. El backend dispara el job, recibe un `runId` y consulta `ETL_RUNS` hasta `OK` o `ERROR`.
- **Terminal:**
  ```bash
  gcloud run jobs execute etl-mart --region=us-central1 --wait
  ```
- El dashboard cachea metadatos, filtros y respuestas durante cinco minutos (`CACHE_TTL_MS=300000`).
- Si una validación falla, revisa `mart.VALIDACIONES` y Cloud Logging.

### 6.6 Panel de bases de datos (CloudBeaver)

- CloudBeaver queda para el **OLTP**. BigQuery se administra desde la consola de GCP o `bq`.
- Protege CloudBeaver con basic auth de Traefik o allowlist de IP.
- La conexión usa `sqlserver:1433` dentro de la red de Docker.

### 6.7 Copias de seguridad y recuperación

- Programa copias de `prevencion_cognitiva_oltp`:
  ```sql
  BACKUP DATABASE [prevencion_cognitiva_oltp]
    TO DISK = N'/var/opt/mssql/data/prevencion_cognitiva_oltp.bak' WITH INIT, COMPRESSION;
  ```
- BigQuery tiene time travel y snapshots; documenta la retención.
- Si `db-init` falla, revisa logs y no uses `RESET_DB=true` salvo que quieras borrar el OLTP.

### 6.8 Notas

- `msnodesqlv8` sigue como dependencia opcional; en el servidor se usa autenticación SQL.
- El dashboard solo lee las vistas `bi.*`; `bi-reader` no debe leer `DIM_PERSONA`.
- El ETL es idempotente: dimensiones con `MERGE`, hechos con reemplazo atómico.
- Los scripts T-SQL de `bd-dim-sql/` quedan como legado; los vigentes están en `bd-bq/`.

### 6.9 Seguridad

- Secretos solo en Dokploy/Secret Manager; nunca en el repo.
- `JWT_SECRET` es obligatorio (fail-closed).
- CORS cerrado por defecto.
- Rate limiting en la API y en `etl-extract`.
- No exponer 1433; el único acceso externo al OLTP es `etl-extract` por HTTPS con token.
- CloudBeaver protegido con segunda capa.
- Revisa los permisos de los service accounts en [`docs/13-seguridad.md`](docs/13-seguridad.md).

## 7. Reglas de Negocio y Algoritmos Clínicos

1. **Los 3 Indicadores de Cumplimiento (KPIs):**
   - **CAF (Actividad Física):** $(\text{Minutos válidos en la semana} \div \text{Meta semanal}) \times 100$.
   - **CCS (Contacto Social):** $(\text{Días únicos con contacto en la semana} \div \text{Meta semanal}) \times 100$. Múltiples interacciones en el mismo día contabilizan como un único día de estimulación.
   - **FCM (Cardiometabólico):** $(\text{Controles dentro de meta} \div \text{Total controles programados vigentes}) \times 100$.

2. **Cero Confirmado vs. Datos Pendientes:**
   - La tabla `confirmacion_diaria` almacena la confirmación explícita del participante día por día.
   - Si existen días pasados sin confirmar, el estado semanal es **`Datos pendientes`** y el indicador muestra **`—`** para evitar reportes falsos.
   - Si el participante confirma que no realizó actividad, el estado es **`0% confirmado`**.

3. **Simulador Heurístico de Riesgo a 10 y 20 Años:**
   - Ubicado en [simulador.service.ts](backend/src/services/simulador.service.ts).
   - Utiliza la **curva actuarial CAIDE** para estimar el riesgo basal por edad:
     $$\text{Riesgo Base a 10 años} = \max\left(3,\ \left(\frac{\text{edad}}{30}\right)^{2.2} \times 3\right)$$
   - Aplica el **modelo de intervención multidominio FINGER** como factores de reducción relativa del riesgo:
     - Actividad física (hasta 35% de beneficio relativo con $\ge 150$ min).
     - Contacto social (hasta 25% con $\ge 3$ días).
     - Factores cardiometabólicos (hasta 30% con 4/4 parámetros bajo control).
   - Multiplicador de riesgo acumulativo con umbral de seguridad:
     $$\text{Multiplicador} = \max(0.20,\ (1 - f_{\text{actividad}}) \times (1 - f_{\text{social}}) \times (1 - f_{\text{cardio}}))$$

4. **Integridad y Trazabilidad:**
   - Las sesiones de actividad y contactos admiten anulación lógica (`estado = 'ANULADO'`) conservando el historial de auditoría.
   - Las metas quedan registradas con versionado secuencial (`version_meta`) y origen institucional (`origen_meta = 'PROFESIONAL_SALUD'`).

---

## 8. Estructura del Proyecto

```text
Control-Salud-Cerebral/
├── bd-sql/
│   ├── bd-transaccional.sql       # Creación de tablas, claves foráneas e índices únicos
│   └── seed-data.sql              # Semillas de prueba, reglas y distritos de Trujillo
├── backend/
│   ├── src/
│   │   ├── config/                # Conexión mssql pool, variables de entorno y constantes
│   │   ├── controllers/           # Controladores REST (Auth, Hábitos, Admin, Simulador, Controles)
│   │   ├── jobs/                  # Tareas programadas con node-cron
│   │   ├── middlewares/           # Autenticación JWT y autorización RBAC
│   │   ├── repositories/          # Consultas SQL parametrizadas a las 17 tablas
│   │   ├── routes/                # Enrutador de la API (/api/v1/...)
│   │   ├── services/              # Lógica de negocio (Evaluación cerebral, KPIs, Simulador)
│   │   └── server.ts              # Servidor principal Express
│   ├── package.json
│   └── tsconfig.json
├── frontend/
│   ├── src/
│   │   ├── api/                   # Cliente Axios configurado con interceptores JWT
│   │   ├── components/            # Sidebar, Navbar, Buzón de alertas, Gauge SVG, Chatbot
│   │   ├── context/               # AuthContext (autenticación y estado de sesión)
│   │   ├── pages/
│   │   │   ├── auth/              # Inicio de sesión (1-Click Demo) y Registro
│   │   │   ├── titular/           # Dashboard, Hábitos, Controles, Simulador, Perfil y Seguridad
│   │   │   └── admin/             # Dashboard Global, Gestión de Usuarios, Reportes, Reglas
│   │   ├── types/                 # Interfaces TypeScript
│   │   ├── App.tsx                # Enrutador principal de vistas
│   │   └── main.tsx
│   ├── package.json
│   ├── tailwind.config.js
│   └── vite.config.ts
├── bd-bq/                         # Data Mart BigQuery: 00 datasets, 01 DDL, 02 dims, 03 hechos, 04 vistas, 05 validación
├── bd-dim-sql/                    # LEGADO T-SQL del Data Mart (referencia, no se ejecuta)
├── etl-extract/                   # Servicio de extracción NDJSON de solo lectura (Dokploy)
├── etl/                           # Cloud Run Job que carga el Data Mart en BigQuery
├── infra/                         # Scripts gcloud: setup, deploy del job y Scheduler
├── docs/                          # Arquitectura, modelo, despliegue, runbook y pruebas
├── dashboard-bi/                  # Segunda aplicación: dashboard dimensional
│   ├── backend/                   # Express + @google-cloud/bigquery, solo lectura de bi.*
│   └── frontend/                  # React + Vite + Google Charts
├── deploy/
│   ├── Dockerfile                 # Imagen one-shot del OLTP
│   ├── init.sh                    # Crea OLTP, seed y login etl_reader
│   └── etl-login.sql              # Login SQL de solo lectura para etl-extract
├── docker-compose.yml             # Apps + OLTP + etl-extract
├── docker-compose.dev.yml         # Puertos locales 8080/8081/4100
├── docker-compose.prod.yml        # Dokploy, sin puertos publicados
└── README.md                      # Documentación completa del sistema
```