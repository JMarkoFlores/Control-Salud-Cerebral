# Migración y legado

> **Propósito:** documentar qué se retiró, qué se conserva y cómo volver atrás.
> **Audiencia:** equipo de operaciones.
> **Última actualización:** 2026-12-02.

## Retirado del despliegue

| Elemento | Estado | Motivo |
|---|---|---|
| `db-mart-init` | eliminado de `docker-compose.yml` | El Mart ya no vive en SQL Server |
| `init_mart` en `deploy/init.sh` | eliminado | Ya no se ejecutan `01`–`05` T-SQL |
| `deploy/bi-login.sql` | reemplazado por `deploy/etl-login.sql` | El BI lee BigQuery, no el Mart SQL Server |
| `bd-dim-sql/` | conservado como legado | Referencia académica; no se ejecuta |
| `DATAMART_SCRIPTS_DIR` | eliminado del backend | El ETL corre en Cloud Run |
| `BI_DB_*` | eliminado del `bi-backend` | Se reemplaza por `BQ_*` |

## Conservado

- `bd-sql/bd-transaccional.sql` y `bd-sql/seed-data.sql`.
- `sqlserver`, `db-init`, `backend`, `frontend`, `bi-frontend`, `cloudbeaver`.
- El dashboard React + Google Charts.

## Rollback

Si BigQuery falla y se necesita volver al Mart SQL Server:

1. Restaurar `db-mart-init` y `deploy/bi-login.sql` desde el historial de Git.
2. Volver `DATA_SOURCE=sqlserver` en `bi-backend` con `BI_DB_*`.
3. Ejecutar `01`–`05` de `bd-dim-sql` sobre SQL Server.
4. Redesplegar.
5. Documentar el incidente y la causa.

## Checklist de cierre de F7

- [ ] `db-mart-init` ya no aparece en compose.
- [ ] `bd-dim-sql` marcado como legado.
- [ ] `README.md` actualizado.
- [ ] Rollback documentado y probado en local si es posible.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial | — |
