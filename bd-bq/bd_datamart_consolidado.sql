-- =============================================================================
-- ENTRADA: CREACIÓN DEL DATA MART EN BIGQUERY
-- Incluye los datasets y las tablas dimensionales/técnicas.
-- Requiere permiso bigquery.datasets.create para crear datasets.
-- =============================================================================

-- SECCIÓN 1: DATASETS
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
-- =============================================================================
-- SECCIÓN 2: TABLAS DEL DATA MART
-- =============================================================================
-- G1 | BIGQUERY 01. DDL DEL DATA MART (7 DIMENSIONES Y 3 HECHOS 1-A-1)
-- Modelo 1-a-1 con el OLTP:
--   7 Dimensiones:
--     D1. DIM_PERSONA
--     D2. DIM_TIEMPO
--     D3. DIM_UBICACION
--     D4. DIM_SECCION_FISICA (sin origen)
--     D5. DIM_CONTROL_SOCIAL
--     D6. DIM_CONTROL_CARDIOMETABOLICO (centraliza origen_resultado y estado_validacion)
--     D7. DIM_META (sin version_meta ni origen_meta, sin filas repetidas)
--   3 Tablas de Hechos (1 fila por cada registro de su tabla OLTP):
--     H1. FACT_SECCION_FISICA                        <-> sesion_fisica
--     H2. FACT_CONTROL_SOCIAL                        <-> contacto_social
--     H3. FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES <-> resultado_control
-- BigQuery no aplica PRIMARY KEY/UNIQUE/CHECK; las PK son documentales.
-- =============================================================================

-- Limpiar tablas obsoletas del modelo anterior si existieran.
DROP TABLE IF EXISTS `{{PROJECT_ID}}.{{MART}}.FACT_HABITOS_SEMANALES`;
DROP TABLE IF EXISTS `{{PROJECT_ID}}.{{MART}}.DIM_TIPO_SEGUIMIENTO`;
DROP TABLE IF EXISTS `{{PROJECT_ID}}.{{MART}}.DIM_ORIGEN_RESULTADO`;

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` (
  key_persona       INT64 NOT NULL,
  estado            STRING NOT NULL,
  grupo_edad        STRING NOT NULL,
  fecha_nacimiento  DATE NOT NULL,
  fecha_alta        DATETIME NOT NULL,
  sexo              STRING,
  nombres           STRING NOT NULL,
  id_persona        INT64 NOT NULL,
  PRIMARY KEY (key_persona) NOT ENFORCED
);

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` (
  key_tiempo   INT64 NOT NULL,
  anio         INT64 NOT NULL,
  trimestre    INT64 NOT NULL,
  mes          INT64 NOT NULL,
  semana       INT64 NOT NULL,
  dia          INT64 NOT NULL,
  dia_semana   STRING NOT NULL,
  id_tiempo    DATE NOT NULL,
  PRIMARY KEY (key_tiempo) NOT ENFORCED
);

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` (
  key_ubicacion  INT64 NOT NULL,
  pais           STRING NOT NULL,
  departamento   STRING NOT NULL,
  provincia      STRING NOT NULL,
  ciudad         STRING NOT NULL,
  distrito       STRING NOT NULL,
  id_ubicacion   INT64 NOT NULL,
  PRIMARY KEY (key_ubicacion) NOT ENFORCED
);

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.DIM_SECCION_FISICA` (
  key_seccion_fisica   INT64 NOT NULL,
  periodicidad         STRING NOT NULL,
  tipo_seccion_fisica  STRING NOT NULL,
  unidad_medida        STRING NOT NULL,
  id_seccion_fisica    STRING NOT NULL,
  PRIMARY KEY (key_seccion_fisica) NOT ENFORCED
);

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.DIM_CONTROL_SOCIAL` (
  key_control_social   INT64 NOT NULL,
  periodicidad         STRING NOT NULL,
  modalidad            STRING NOT NULL,
  origen               STRING NOT NULL,
  unidad_medida        STRING NOT NULL,
  id_control_social    STRING NOT NULL,
  PRIMARY KEY (key_control_social) NOT ENFORCED
);

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.DIM_CONTROL_CARDIOMETABOLICO` (
  key_control_cardiometabolico  INT64 NOT NULL,
  periodicidad                  STRING NOT NULL,
  tipo_control                  STRING NOT NULL,
  unidad_medida                 STRING NOT NULL,
  origen_resultado              STRING NOT NULL,
  estado_validacion             STRING NOT NULL,
  id_control_cardiometabolico   STRING NOT NULL,
  PRIMARY KEY (key_control_cardiometabolico) NOT ENFORCED
);

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.DIM_META` (
  key_meta       INT64 NOT NULL,
  tipo_meta      STRING NOT NULL,
  periodicidad   STRING NOT NULL,
  criterio_meta  STRING,
  unidad         STRING,
  vigencia       BOOL,
  id_meta        STRING NOT NULL,
  PRIMARY KEY (key_meta) NOT ENFORCED
);

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.FACT_SECCION_FISICA` (
  key_persona           INT64 NOT NULL,
  key_tiempo            INT64 NOT NULL,
  key_ubicacion         INT64 NOT NULL,
  key_seccion_fisica    INT64 NOT NULL,
  key_meta              INT64 NOT NULL,
  id_sesion             INT64 NOT NULL,
  duracion_minutos      INT64 NOT NULL,
  meta_minutos_semanal  INT64,
  estado_registro       STRING NOT NULL,
  fecha_hora_registro   DATETIME NOT NULL,
  fecha_registro        DATE NOT NULL,
  fecha_corte           DATE NOT NULL,
  PRIMARY KEY (key_persona, key_tiempo, key_ubicacion, key_seccion_fisica, key_meta, id_sesion) NOT ENFORCED
)
PARTITION BY DATE_TRUNC(fecha_registro, MONTH)
CLUSTER BY key_persona, key_seccion_fisica;

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.FACT_CONTROL_SOCIAL` (
  key_persona           INT64 NOT NULL,
  key_tiempo            INT64 NOT NULL,
  key_ubicacion         INT64 NOT NULL,
  key_control_social    INT64 NOT NULL,
  key_meta              INT64 NOT NULL,
  id_contacto           INT64 NOT NULL,
  cantidad_contactos    INT64 NOT NULL,
  dia_aportado          INT64 NOT NULL,
  meta_dias_semanal     INT64,
  estado_registro       STRING NOT NULL,
  fecha_hora_registro   DATETIME NOT NULL,
  fecha_registro        DATE NOT NULL,
  fecha_corte           DATE NOT NULL,
  PRIMARY KEY (key_persona, key_tiempo, key_ubicacion, key_control_social, key_meta, id_contacto) NOT ENFORCED
)
PARTITION BY DATE_TRUNC(fecha_registro, MONTH)
CLUSTER BY key_persona, key_control_social;

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES` (
  key_persona                   INT64 NOT NULL,
  key_tiempo                    INT64 NOT NULL,
  key_ubicacion                 INT64 NOT NULL,
  key_control_cardiometabolico  INT64 NOT NULL,
  key_meta                      INT64 NOT NULL,
  id_resultado                  INT64 NOT NULL,
  valor_numerico                NUMERIC,
  valor_sistolica               NUMERIC,
  valor_diastolica              NUMERIC,
  valor_meta_min                NUMERIC,
  valor_meta_max                NUMERIC,
  valor_meta_max_diast          NUMERIC,
  es_referencia                 BOOL NOT NULL,
  dentro_de_meta                BOOL,
  estado_datos                  STRING NOT NULL,
  fecha_medicion                DATETIME NOT NULL,
  fecha_registro                DATE NOT NULL,
  fecha_corte                   DATE NOT NULL,
  PRIMARY KEY (key_persona, key_tiempo, key_ubicacion, key_control_cardiometabolico, key_meta, id_resultado) NOT ENFORCED
)
PARTITION BY DATE_TRUNC(fecha_registro, MONTH)
CLUSTER BY key_persona, key_control_cardiometabolico;

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.ETL_RUNS` (
  execution_id    STRING NOT NULL,
  inicio          TIMESTAMP,
  fin             TIMESTAMP,
  estado          STRING NOT NULL,
  filas_habitos   INT64,
  filas_controles INT64,
  fecha_corte     DATE,
  duracion_ms     INT64,
  mensaje         STRING
);

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.VALIDACIONES` (
  execution_id  STRING NOT NULL,
  prueba        STRING NOT NULL,
  errores       INT64 NOT NULL,
  estado        STRING NOT NULL,
  detalle       STRING
);
