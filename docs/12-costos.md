# Costos y free tier

> **Propósito:** documentar límites gratuitos y controles de costo.
> **Audiencia:** administrador de facturación.
> **Última actualización:** 2026-12-02.

## Free tier relevante

| Servicio | Límite gratuito |
|---|---|
| BigQuery consultas | 1 TiB/mes |
| BigQuery storage | 10 GiB/mes |
| Cloud Run Jobs | 240.000 vCPU-s + 450.000 GiB-s/mes |
| Cloud Run services | 180.000 vCPU-s + 360.000 GiB-s + 2M requests/mes (request-based) |
| Cloud Scheduler | 3 jobs por cuenta de facturación |
| Cloud Build | 2.500 min/mes |
| Artifact Registry | 0.5 GB/mes |
| Cloud Storage | 5 GB en regiones US |
| Secret Manager | 6 versiones activas + 10.000 accesos/mes |
| Cloud Logging | 50 GiB/proyecto/mes |

## Estimación del piloto

- Hechos: cientos de personas × semanas/meses → megabytes.
- Consultas del dashboard: < 1 GB/mes.
- Job diario de 1 minuto: ~1.800 vCPU-s/mes.
- Costo esperado: **USD 0** dentro del free tier.

## Controles obligatorios

1. Presupuesto con alerta en USD 0/1.
2. `BQ_MAX_BYTES_BILLED` en el ETL y en el BI.
3. Particiones y clústeres en hechos.
4. Evitar `SELECT *` en el backend.
5. Batch load, no streaming inserts.
6. `max-instances` bajo en Cloud Run.
7. Limpieza de imágenes viejas en Artifact Registry.

## Costos ocultos

- Cloud NAT si se necesita IP estática (no aplica con `etl-extract` por HTTPS).
- Egress de Cloud Run hacia internet.
- Consultas sin caché.
- Almacenamiento de imágenes.

## Checklist de cierre de F0

- [ ] Presupuesto creado.
- [ ] `BQ_MAX_BYTES_BILLED` definido.
- [ ] Consultas con partición/clúster.
- [ ] Evidencia de facturación en USD 0.

## Cambios

| Fecha | Cambio | Autor |
|---|---|---|
| 2026-12-02 | Versión inicial | — |
