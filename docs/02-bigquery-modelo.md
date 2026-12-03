# Modelo BigQuery

> **Propósito:** documentar datasets, tablas, claves, particiones y vistas.
> **Audiencia:** equipo de datos y BI.
> **Última actualización:** 2026-12-02.

## Datasets

| Dataset | Contenido | Acceso |
|---|---|---|
| `mart_stg` | Copia de las 9 tablas del OLTP | Solo `etl-runner` |
| `prevencion_cognitiva_mart` | 6 dimensiones, 2 hechos, `ETL_RUNS`, `VALIDACIONES` | `etl-runner` escribe; `bi-reader` no accede directo |
| `bi` | 5 vistas analíticas | `etl-runner` con Data Editor (crea vistas); `bi-reader` con Data Viewer |

## Tablas

| Tabla | Grano | Clave / partición |
|---|---|---|
| `DIM_PERSONA` | Una persona | `key_persona`; `id_persona` único lógico |
| `DIM_TIEMPO` | Un día | `key_tiempo = YYYYMMDD`; `id_tiempo` fecha |
| `DIM_UBICACION` | Una ubicación | `key_ubicacion = id_ubicacion` |
| `DIM_TIPO_SEGUIMIENTO` | Un tipo de seguimiento | `key_tipo_seguimiento` (código) |
| `DIM_ORIGEN_RESULTADO` | Una combinación origen/validación/referencia | `key_origen_resultado` (código) |
| `DIM_META` | Una meta semanal o control | `key_meta` (`SEM:` / `CTRL:` / `SIN_META`) |
| `FACT_HABITOS_SEMANALES` | Persona × semana × hábito | PK lógica; `PARTITION BY DATE_TRUNC(periodo, MONTH)`; `CLUSTER BY key_persona, key_tipo_seguimiento` |
| `FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES` | Persona × mes × factor | PK lógica; misma partición/clúster |
| `ETL_RUNS` | Una ejecución | `execution_id` |
| `VALIDACIONES` | Una prueba por ejecución | `execution_id`, `prueba` |

## Claves

- `key_tiempo = CAST(FORMAT_DATE('%Y%m%d', fecha) AS INT64)`.
- `key_persona`: mapeo estable; se asigna una sola vez y no se regenera.
- `key_ubicacion = id_ubicacion`.
- `key_tipo_seguimiento`, `key_origen_resultado`, `key_meta`: `STRING` con los códigos actuales.

## Restricciones

BigQuery **no aplica** `UNIQUE` ni `CHECK`; las PK/FK son `NOT ENFORCED`. La integridad se valida en `05_Validacion.sql`:
- grano duplicado,
- M5 ≤ M6,
- estados coherentes,
- huérfanos,
- semanas con 2 hábitos y meses con 4 factores,
- periodos futuros.

## Vistas

| Vista | Uso |
|---|---|
| `bi.v_IndicadoresSemanales` | CAF/CCS por persona/semana |
| `bi.v_ControlesDetalle` | Detalle mensual de factores |
| `bi.v_IndicadorFCM` | FCM por persona/mes |
| `bi.v_Indicadores` | Unión semanal + mensual |
| `bi.v_ResumenIndicadores` | Resumen poblacional |

## Mapeo con la Tabla 4

| Tabla del informe | Tabla BigQuery |
|---|---|
| D1 `DIM_PERSONA` | `prevencion_cognitiva_mart.DIM_PERSONA` |
| D2 `DIM_TIEMPO` | `prevencion_cognitiva_mart.DIM_TIEMPO` |
| D3 `DIM_UBICACION` | `prevencion_cognitiva_mart.DIM_UBICACION` |
| D4 `DIM_TIPO_SEGUIMIENTO` | `prevencion_cognitiva_mart.DIM_TIPO_SEGUIMIENTO` |
| D5 `DIM_ORIGEN_RESULTADO` | `prevencion_cognitiva_mart.DIM_ORIGEN_RESULTADO` |
| D6 `DIM_META` | `prevencion_cognitiva_mart.DIM_META` |
| H1 `FACT_HABITOS_SEMANALES` | `prevencion_cognitiva_mart.FACT_HABITOS_SEMANALES` |
| H2 `FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES` | `prevencion_cognitiva_mart.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES` |

## Checklist de cierre de F2

- [ ] `bq ls` muestra los tres datasets.
- [ ] Las 8 tablas y 2 tablas técnicas existen.
- [ ] Las 5 vistas existen.
- [ ] Todos los scripts pasan `bq query --dry_run`.
- [ ] Evidencia registrada.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial | — |
