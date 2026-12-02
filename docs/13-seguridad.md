# Seguridad y datos de salud

> **Propósito:** documentar secretos, IAM y manejo de datos sensibles.
> **Audiencia:** equipo técnico y responsabilidad de datos.
> **Última actualización:** 2026-12-02.

## Principios

- Mínimo privilegio.
- Sin secretos en el repositorio, imágenes ni frontend.
- El navegador nunca consulta BigQuery ni SQL Server.
- TLS en todos los saltos.

## Secretos

| Secreto | Dónde vive | Rotación |
|---|---|---|
| `ETL_DB_PASSWORD` | Dokploy | periódica |
| `EXTRACT_TOKEN` | Dokploy + Secret Manager | periódica |
| `BQ_CREDENTIALS_JSON` | Dokploy (secreto) | periódica |
| `GCP_CREDENTIALS_JSON` | Dokploy (secreto) | periódica |
| `JWT_SECRET`, `BI_JWT_SECRET` | Dokploy | periódica |
| `MSSQL_SA_PASSWORD` | Dokploy | periódica |

## IAM

| SA | Permisos |
|---|---|
| `etl-runner` | BigQuery Data Editor en staging/mart, Job User, Secret Accessor |
| `bi-reader` | BigQuery Data Viewer en `bi`, Job User |
| `etl-trigger` | Run Developer, BigQuery Data Viewer en mart, Job User |
| `scheduler-invoker` | Run Invoker |

## Vistas autorizadas

- `bi-reader` no debe leer `DIM_PERSONA` ni nombres.
- Las vistas `bi.*` se autorizan para leer `prevencion_cognitiva_mart`.
- Verificar con `verify:bq`.

## Datos de salud

- No hay región GCP en Perú; se documenta `US`.
- Para datos reales, evaluar residencia, acuerdos y cifrado.
- No incluir nombres en logs ni capturas.
- `key_persona` es pseudonimizado, no anónimo.

## Checklist de cierre de F0/F1/F5

- [ ] Secretos solo en Dokploy/Secret Manager.
- [ ] `etl_reader` solo lectura.
- [ ] `bi-reader` sin acceso directo a nombres.
- [ ] Logs sin datos personales.
- [ ] Rotación documentada.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial | — |
