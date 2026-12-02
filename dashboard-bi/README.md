# Dashboard BI · Salud Cerebral

> Tablero de solo lectura sobre el Data Mart dimensional en **BigQuery**.
> **Stack:** React 18 + Vite + TypeScript + Tailwind + `react-google-charts`; backend Express + TypeScript + `@google-cloud/bigquery`.
> **Documentación general:** [`../docs/README.md`](../docs/README.md).

## Arquitectura

```text
BigQuery (bi.v_IndicadoresSemanales, bi.v_IndicadorFCM, bi.v_ControlesDetalle)
  → bi-backend (Node + BigQuery)
  → JSON con chart.data: unknown[][]
  → React + Google Charts
```

El frontend no cambia respecto de la versión SQL Server. El backend reemplaza `mssql` por `@google-cloud/bigquery`.

## Variables del backend

```env
NODE_ENV=production
PORT=4001
TZ=America/Lima
DATA_SOURCE=bigquery
BQ_PROJECT_ID=<PROJECT_ID>
BQ_LOCATION=US
BQ_DATASET_BI=bi
BQ_DATASET_MART=prevencion_cognitiva_mart
BQ_CREDENTIALS_JSON=<BASE64_SA_BI_READER>
BQ_MAX_BYTES_BILLED=100000000
ADMIN_USER=<USUARIO>
ADMIN_PASSWORD_HASH=<HASH_BCRYPT>
JWT_SECRET=<SECRETO_32+>
JWT_EXPIRES_IN=8h
```

`BQ_CREDENTIALS_JSON` es la service account `bi-reader` codificada en base64. En Dokploy se guarda como secreto. No se usa en el navegador.

## Desarrollo local

```bash
cd dashboard-bi/backend
pnpm install --frozen-lockfile
pnpm hash -- "UnaContraseñaSegura"
DATA_SOURCE=bigquery pnpm verify:bq
pnpm dev
```

```bash
cd dashboard-bi/frontend
pnpm install --frozen-lockfile
pnpm dev
```

Para una demo sin BigQuery: `DATA_SOURCE=mock` (badge “Datos de prueba”).

## Despliegue

- `bi-backend` y `bi-frontend` se despliegan en Dokploy.
- `bi-frontend` publica la SPA y hace proxy `/api/` hacia `bi-backend:4001`.
- Dominio propio para el dashboard; no compartir con la app transaccional.
- Variables en Dokploy según `.env.example`.

## Verificación

```bash
cd dashboard-bi/backend
DATA_SOURCE=bigquery pnpm verify:bq
pnpm build
```

Comprueba que los totales de la API coinciden con `bi.v_Indicadores` y que el SA no puede leer `DIM_PERSONA` directamente (o advierte si falta la vista autorizada).

## Reglas de cálculo

- Porcentaje agregado: `100 × SUM(numerador) / SUM(denominador)` con filas evaluables.
- Sin denominador o sin filas evaluables: `null` ("Sin datos").
- CAF: Óptimo ≥ 100 %, Bueno ≥ 70 %, Regular ≥ 50 %, Malo < 50 %.
- CCS y FCM: Bueno = 100 %, Regular > 0 %, Malo = 0 %.
- Pendientes de FCM no entran al porcentaje agregado.
- Filtros fijos: país Perú y edad 30–65.
- Solo se expone `key_persona` como “Participante #N”.

## Google Charts

- `ChartPanel.tsx` sigue igual.
- El `Map` requiere `VITE_GOOGLE_MAPS_API_KEY`; sin clave se muestra el detalle por distrito en tablas.

## Privacidad

- El backend aplica JWT y permisos.
- `bi-reader` solo debe ver las vistas `bi.*`.
- No se consultan nombres ni apellidos.
- No se ponen credenciales de BigQuery en el frontend.
