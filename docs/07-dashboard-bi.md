# Dashboard BI con BigQuery

> **Propósito:** documentar el cambio de `sqlserver` a `bigquery` sin tocar Google Charts.
> **Audiencia:** equipo BI.
> **Última actualización:** 2026-12-02.

## Arquitectura

```text
BigQuery (bi.v_*)
  → bi-backend (Node + @google-cloud/bigquery)
  → JSON chart.data: unknown[][]
  → React + react-google-charts
```

`ChartPanel.tsx` no se modifica. Google Charts sigue renderizando en el navegador.

## Variables

```env
DATA_SOURCE=bigquery
BQ_PROJECT_ID=<PROJECT_ID>
BQ_LOCATION=US
BQ_DATASET_BI=bi
BQ_DATASET_MART=prevencion_cognitiva_mart
BQ_CREDENTIALS_JSON=<BASE64_SA_BI_READER>
BQ_MAX_BYTES_BILLED=100000000
```

## Permisos

- `bi-reader` solo `dataViewer` sobre `bi`.
- Las vistas `bi.*` se autorizan para leer `prevencion_cognitiva_mart`.
- Si no se usan vistas autorizadas, se puede dar `dataViewer` temporal sobre el mart; documentar la excepción.

## Tipos

`normalizeRow` convierte:
- `BigQueryDate` / `BigQueryTimestamp` → string.
- `BigQueryNumeric` → número.
- `INT64` como string → número.
- `BOOL` → 1/0 en columnas numéricas.

## Google Charts

- No requiere cambios.
- El `Map` sigue necesitando `VITE_GOOGLE_MAPS_API_KEY`.
- Sin clave, se muestra el mensaje actual de detalle por distrito.

## Verificación

```bash
cd dashboard-bi/backend
DATA_SOURCE=bigquery pnpm verify:bq
```

Resultado esperado: totales de API = `bi.v_Indicadores`; lectura directa de `DIM_PERSONA` denegada (o advertencia si aún no se configuraron vistas autorizadas).

## Checklist de cierre de F5

- [ ] `pnpm build` del backend.
- [ ] `pnpm verify:bq` ejecutado.
- [ ] Dashboard con login, filtros y gráficos.
- [ ] Badge “BigQuery” visible.
- [ ] Evidencia enlazada.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial | — |
