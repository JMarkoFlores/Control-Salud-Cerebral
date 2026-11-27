# Control de Salud Cerebral — Prevención del Deterioro Cognitivo (G1)
> **Plataforma Web de Salud Digital, Analítica Preventiva y Gestión de Hábitos • Piloto Trujillo (Perú) para Adultos de 30 a 65 años**

Sistema integral de salud digital diseñado bajo principios de Arquitectura Limpia en Capas (**Node.js / Express + TypeScript**) y una interfaz de usuario moderna, reactiva y accesible (**React 18 + Vite + Tailwind CSS + Recharts + Lucide**), conectado a una base de datos relacional robusta en **Microsoft SQL Server**.

---

## 📌 Tabla de Contenidos
1. [Descripción General](#1-descripción-general)
2. [Stack Tecnológico](#2-stack-tecnológico)
3. [Roles del Sistema y Gestión Clínica](#3-roles-del-sistema-y-gestión-clínica)
4. [Credenciales de Prueba (Demo)](#4-credenciales-de-prueba-demo)
5. [Instalación y Despliegue Local](#5-instalación-y-despliegue-local)
6. [Quickstart de Despliegue en VPS (Dokploy)](#6-quickstart-de-despliegue-en-vps-dokploy)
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

### Base de Datos (`/bd-sql`)
- **Motor:** Microsoft SQL Server (Transact-SQL).
- **Base de Datos:** `prevencion_cognitiva_oltp`.
- **17 Tablas Normalizadas (3FN):**
  `ubicacion`, `persona`, `cuenta_rol`, `meta_semanal`, `sesion_fisica`, `contacto_social`, `confirmacion_diaria`, `control_programado`, `resultado_control`, `regla_alerta`, `ejecucion_regla`, `alerta`, `evaluacion_salud_cerebral`, `simulacion_riesgo`, `recordatorio`, `catalogo_logro`, `logro_obtenido`.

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

---

## 6. Quickstart de Despliegue en VPS (Dokploy)

Topología: `Traefik → frontend (nginx :80) → backend :4000 → sqlserver :1433`. Ningún puerto se publica al host; solo el frontend tiene dominio HTTPS.

### 6.1 Prerrequisitos
- VPS con **4 GB de RAM mínimo** (SQL Server 2022 reserva ~1.5 GB).
- DNS: registro `A` de `saludcerebral.giansmd.dev` hacia la IP del VPS. Si el dominio está en Cloudflare, dejar la nube en **DNS only** hasta que Let's Encrypt emita el certificado.
- Repositorio privado `giansmd/Control-Salud-Cerebral-VPS` (el repo público original queda como `upstream`).

### 6.2 Variables de entorno en Dokploy
| Variable | Ejemplo / valor |
| :--- | :--- |
| `MSSQL_SA_PASSWORD` | contraseña fuerte, mínimo 8 caracteres con mayúscula, minúscula, número y símbolo |
| `JWT_SECRET` | cadena aleatoria de 32+ caracteres (nunca reutilizar el ejemplo del repo) |
| `CORS_ORIGINS` | vacío (solo mismo origen); lista por comas solo si el frontend vive en otro dominio |
| `SEED_DATA` | `true` solo para la primera carga de datos demo; luego `false` |
| `DEMO_LOGIN_ENABLED` | `true` para mostrar y habilitar los botones de acceso demo (sin contraseñas en el cliente) |
| `RESET_DB` | `false` en operación normal. `true` elimina ambas bases y sus datos al desplegar |
| `RESET_MART` | `false` en operación normal. `true` elimina y reconstruye el Data Mart |
| `DB_DATABASE` | `prevencion_cognitiva_oltp` |
| `MSSQL_MEMORY_LIMIT_MB` | `1536` |
| `TZ` | `America/Lima` |
| `BI_DB_USER` | `bi_lector` (opcional; usuario SQL de solo lectura) |
| `BI_DB_PASSWORD` | contraseña fuerte para el login BI, obligatoria |
| `BI_ADMIN_USER` | usuario administrador único del dashboard, obligatorio |
| `BI_ADMIN_PASSWORD_HASH` | hash bcrypt del administrador, obligatorio |
| `BI_JWT_SECRET` | secreto JWT propio del dashboard, 32+ caracteres, obligatorio |
| `VITE_GOOGLE_MAPS_API_KEY` | opcional; clave pública restringida al subdominio del dashboard |

Define las variables BI en Dokploy **antes del primer despliegue**. El hash bcrypt
contiene `$`; introdúcelo entre comillas simples en el campo de variables de
Dokploy para conservarlo íntegro (por ejemplo, `'$2b$...'`). No pegues la
contraseña en lugar del hash. Ningún secreto se guarda en una imagen o en Git.

### 6.3 Pasos
1. En Dokploy: **Create Project → Compose**, conectar el repo privado y usar `docker-compose.prod.yml`.
2. Pegar las variables de la tabla en **Environment** y desplegar. Se construyen `sqlserver`, `backend`, `frontend`, `bi-backend` y `bi-frontend`.
3. **Domains**: dos entradas sobre el mismo host.
   - `/` → servicio `frontend`, container port `80`.
   - `/api` → servicio `backend`, container port `4000`.
   Traefik resuelve por prefijo y evita depender del proxy interno de nginx.
4. `db-init` se ejecuta automáticamente en cada despliegue (perfil `init`). Crea OLTP solo si no existe, carga el Data Mart con los pasos `01`–`07` y crea/actualiza el login `BI_DB_USER`, con permiso `SELECT` solo en el esquema `bi`. `bi-backend` espera que termine correctamente; el backend transaccional no depende de `db-init` ni del dashboard. Para lanzarlo a mano:
   ```text
   compose -p <appName> -f ./docker-compose.prod.yml --profile init run --rm db-init
   ```
5. Si necesitas datos demo, define `SEED_DATA=true` **antes del primer despliegue**. El seed solo se carga al crear OLTP; en operación normal déjalo en `false`. `RESET_DB` y `RESET_MART` deben permanecer en `false`: con `true`, el siguiente despliegue borrará respectivamente ambas bases o el Data Mart.
6. **Domains**: conserva las rutas actuales de la app transaccional y añade un subdominio propio para el BI:
   - `saludcerebral.giansmd.dev` → `frontend`, puerto `80` (la ruta `/api` actual continúa hacia `backend:4000`).
   - `bi-saludcerebral.giansmd.dev` → `bi-frontend`, puerto `80`.
   No compartas el dominio transaccional con el dashboard: ambos usan `/api` para servicios distintos.
7. Verifica que `db-init` finalice con código 0, que los servicios queden saludables y que el dashboard abra en su subdominio.

### 6.4 Actualizar el Data Mart
En **Reportes Analíticos** (rol ADMIN) está el botón **Actualizar Data Mart**. Ejecuta `02_ETL.sql` (vistas de preparación, dimensiones y hechos) desde la base transaccional y devuelve filas cargadas, duración y fecha de corte. El endpoint es `POST /api/v1/admin/datamart/refresh` y rechaza ejecuciones simultáneas.

### 6.5 Panel de bases de datos (CloudBeaver)
- URL: `https://db-saludcerebral.giansmd.dev` (contenedor `cloudbeaver`, puerto interno 8978).
- **Riesgo:** el panel maneja credenciales `sa` y está en Internet. Debe tener una segunda capa: basic auth de Traefik o allowlist de IP en el middleware del dominio. Sin eso, cualquiera que descubra el host llega al login del panel.
- Usuario administrador `cbadmin`; contraseña en el gestor de secretos del equipo, nunca en el repo.
- Una sola conexión compartida `SQL Server (salud cerebral)` sobre `sqlserver:1433`, con base por defecto `prevencion_cognitiva_oltp`. El Data Mart se abre desde el árbol de bases o con el prefijo `prevencion_cognitiva_mart.dbo.`.
- En el primer uso de la conexión se piden usuario y contraseña de SQL Server; al marcar "Guardar credenciales para todos los usuarios con acceso" quedan cifradas en el volumen `cloudbeaver-data`.
- Las conexiones viven en el volumen, así que sobreviven a redeploys. El entrypoint solo siembra la plantilla en el primer arranque.

Alternativa por terminal dentro del VPS:
```bash
docker exec -it control-salud-cerebral-lmb9cv-sqlserver-1 bash
/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -d prevencion_cognitiva_oltp
```

### 6.6 Copias de seguridad y recuperación
- Programa copias de seguridad SQL de `prevencion_cognitiva_oltp` y `prevencion_cognitiva_mart` y almacénalas fuera del VPS. Por ejemplo, desde SQL Server:
  ```sql
  BACKUP DATABASE [prevencion_cognitiva_oltp]
    TO DISK = N'/var/opt/mssql/data/prevencion_cognitiva_oltp.bak' WITH INIT, COMPRESSION;
  BACKUP DATABASE [prevencion_cognitiva_mart]
    TO DISK = N'/var/opt/mssql/data/prevencion_cognitiva_mart.bak' WITH INIT, COMPRESSION;
  ```
  Copia los `.bak` fuera del contenedor/volumen y rota los nombres para conservar versiones. Comprueba periódicamente que una copia se pueda restaurar.
- Si `db-init` falla, consulta sus logs desde el primer error. No elimina datos automáticamente. Corrige la causa y vuelve a desplegar; si la inicialización dejó una base incompleta, revisa el estado de las bases o restaura una copia antes de elegir una reparación. No uses `RESET_DB=true` salvo que realmente quieras borrar OLTP y Data Mart.

### 6.7 Notas
- `msnodesqlv8` (autenticación Windows) queda como dependencia opcional: en el servidor se usa autenticación SQL con `sa`.
- Los cambios de esquema se aplican volviendo a ejecutar el job `db-init`; los scripts `01` a `07` son idempotentes.
- El VPS debe ser Linux x86-64 y contar con al menos 4 GB de RAM.
- Los cambios del Data Mart se aplican al redesplegar; las tablas de hechos se recargan en una transacción y las dimensiones se actualizan por sus identificadores de origen.


### 6.7 Seguridad (repo público)
Este repositorio es público: nada de lo que se commitea aquí es secreto.

- **Secretos solo en Dokploy / `.env` local.** `JWT_SECRET` (32+ caracteres aleatorios) y `MSSQL_SA_PASSWORD` nunca se commitean. `backend/.env` está en `.gitignore` y en `.dockerignore`.
- **Sin valores por defecto para secretos.** Si falta `JWT_SECRET`, el backend no arranca (fail-closed).
- **CORS cerrado:** solo mismo origen. Si se necesita otro dominio, declararlo en `CORS_ORIGINS`.
- **Rate limiting:** 300 req/15 min por IP en la API, 10 intentos/15 min en login y registro, 30/15 min en el chatbot.
- **Contraseñas:** mínimo 8 caracteres con letra y número; hash `bcrypt` con costo 12.
- **Panel de BD (CloudBeaver):** maneja credenciales `sa`; protegerlo con basic auth de Traefik o allowlist de IP. Nunca dejarlo sin segunda capa.
- **Cuentas demo:** las contraseñas del seed son públicas. No cargar `SEED_DATA=true` en producción o cambiar las claves de inmediato.
- **Historial de git:** versiones antiguas del repo contienen un `JWT_SECRET` de ejemplo. No reutilizar ese valor; rotar el secreto de producción invalida todas las sesiones.
- **Cabeceras:** Helmet en la API y CSP, HSTS, `X-Frame-Options`, `nosniff`, `Referrer-Policy` y `Permissions-Policy` en nginx.

---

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
└── README.md                      # Documentación completa del sistema
```