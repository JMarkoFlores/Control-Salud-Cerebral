-- =============================================================================
-- G1 | BIGQUERY 00. DATASETS
-- Ejecutar con un usuario/servicio que tenga bigquery.datasets.create.
-- Los placeholders {{PROJECT_ID}} y {{LOCATION}} se reemplazan en el job ETL.
-- =============================================================================

CREATE SCHEMA IF NOT EXISTS `{{PROJECT_ID}}.{{STG}}`
OPTIONS (location = '{{LOCATION}}');

CREATE SCHEMA IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}`
OPTIONS (location = '{{LOCATION}}');

CREATE SCHEMA IF NOT EXISTS `{{PROJECT_ID}}.{{BI}}`
OPTIONS (location = '{{LOCATION}}');
