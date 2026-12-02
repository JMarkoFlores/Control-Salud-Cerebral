-- =============================================================================
-- G1 | BIGQUERY 01. DDL DEL DATA MART
-- Se conservan los nombres DIM_* y FACT_* del informe (Tabla 4).
-- BigQuery no aplica PRIMARY KEY/UNIQUE/CHECK; las PK son solo documentales.
-- =============================================================================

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
  ciudad         STRING,
  distrito       STRING NOT NULL,
  id_ubicacion   INT64 NOT NULL,
  PRIMARY KEY (key_ubicacion) NOT ENFORCED
);

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.DIM_TIPO_SEGUIMIENTO` (
  key_tipo_seguimiento  STRING NOT NULL,
  periodicidad          STRING NOT NULL,
  tipo_seguimiento      STRING NOT NULL,
  tipo_control          STRING,
  unidad_medida         STRING NOT NULL,
  id_tipo_seguimiento   STRING NOT NULL,
  PRIMARY KEY (key_tipo_seguimiento) NOT ENFORCED
);

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.DIM_ORIGEN_RESULTADO` (
  key_origen_resultado   STRING NOT NULL,
  origen_resultado       STRING NOT NULL,
  estado_validacion      STRING NOT NULL,
  resultado_referencia   BOOL,
  id_origen_resultado    STRING NOT NULL,
  PRIMARY KEY (key_origen_resultado) NOT ENFORCED
);

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.DIM_META` (
  key_meta       STRING NOT NULL,
  tipo_meta      STRING NOT NULL,
  criterio_meta  STRING,
  unidad         STRING,
  origen_meta    STRING,
  version_meta   INT64,
  vigencia       BOOL,
  id_meta        STRING NOT NULL,
  PRIMARY KEY (key_meta) NOT ENFORCED
);

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.FACT_HABITOS_SEMANALES` (
  key_persona           INT64 NOT NULL,
  key_tiempo            INT64 NOT NULL,
  key_ubicacion         INT64 NOT NULL,
  key_tipo_seguimiento  STRING NOT NULL,
  key_meta              STRING NOT NULL,
  periodo               DATE NOT NULL,
  minutos_realizados    INT64,
  meta_minutos_semanal  INT64,
  dias_con_contacto     INT64,
  meta_dias_semanal     INT64,
  estado_datos          STRING NOT NULL,
  fecha_corte           DATE NOT NULL,
  PRIMARY KEY (key_persona, periodo, key_ubicacion, key_tipo_seguimiento, key_meta) NOT ENFORCED
)
PARTITION BY DATE_TRUNC(periodo, MONTH)
CLUSTER BY key_persona, key_tipo_seguimiento;

CREATE TABLE IF NOT EXISTS `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES` (
  key_persona            INT64 NOT NULL,
  key_tiempo             INT64 NOT NULL,
  key_ubicacion          INT64 NOT NULL,
  key_tipo_seguimiento   STRING NOT NULL,
  key_origen_resultado   STRING NOT NULL,
  key_meta               STRING NOT NULL,
  periodo                DATE NOT NULL,
  factores_dentro_meta   INT64 NOT NULL,
  factores_previstos     INT64 NOT NULL,
  estado_datos           STRING NOT NULL,
  fecha_corte            DATE NOT NULL,
  PRIMARY KEY (key_persona, periodo, key_ubicacion, key_tipo_seguimiento, key_origen_resultado, key_meta) NOT ENFORCED
)
PARTITION BY DATE_TRUNC(periodo, MONTH)
CLUSTER BY key_persona, key_tipo_seguimiento;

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
