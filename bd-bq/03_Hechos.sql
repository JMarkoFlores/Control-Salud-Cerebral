-- =============================================================================
-- G1 | BIGQUERY 03. CARGA DE HECHOS (GRANULARIDAD 1-A-1 CON EL OLTP)
-- Cada tabla de hechos contiene exactamente 1 fila por cada registro de su tabla
-- transaccional en mart_stg (las dimensiones deben estar cargadas previamente).
-- =============================================================================

DECLARE fecha_corte DATE DEFAULT CURRENT_DATE('America/Lima');

-- H1. FACT_SECCION_FISICA (1 fila = 1 fila de sesion_fisica) ------------------
DROP TABLE IF EXISTS `{{PROJECT_ID}}.{{MART}}.FACT_SECCION_FISICA`;

CREATE TABLE `{{PROJECT_ID}}.{{MART}}.FACT_SECCION_FISICA`
PARTITION BY DATE_TRUNC(fecha_registro, MONTH)
CLUSTER BY key_persona, key_seccion_fisica
AS
WITH sesion_con_meta AS (
  SELECT s.sesion_id,
         s.persona_id,
         s.fecha_hora,
         DATE(s.fecha_hora) AS fecha_registro,
         UPPER(
           CASE s.tipo_actividad
             WHEN 'Caminata'  THEN 'Caminata parque'
             WHEN 'Ejercicio' THEN 'Ejercicio en casa'
             WHEN 'Deporte'   THEN 'Fútbol'
             ELSE s.tipo_actividad
           END
         ) AS id_seccion_fisica,
         s.duracion_minutos,
         s.estado,
         m.meta_id,
         m.valor_meta,
         m.unidad AS meta_unidad,
         m.vigente AS meta_vigente
  FROM `{{PROJECT_ID}}.{{STG}}.sesion_fisica` AS s
  LEFT JOIN `{{PROJECT_ID}}.{{STG}}.meta_semanal` AS m
    ON m.persona_id = s.persona_id
   AND m.habito = 'ACTIVIDAD_FISICA'
   AND m.inicio_semana <= DATE_TRUNC(DATE(s.fecha_hora), ISOWEEK)
   AND m.vigente = TRUE
  QUALIFY ROW_NUMBER() OVER (
    PARTITION BY s.sesion_id
    ORDER BY m.inicio_semana DESC, m.version_meta DESC
  ) = 1
)
SELECT dp.key_persona,
       dt.key_tiempo,
       du.key_ubicacion,
       dsf.key_seccion_fisica,
       dm.key_meta,
       sm.sesion_id AS id_sesion,
       sm.duracion_minutos,
       sm.valor_meta AS meta_minutos_semanal,
       sm.estado AS estado_registro,
       sm.fecha_hora AS fecha_hora_registro,
       sm.fecha_registro,
       fecha_corte
FROM sesion_con_meta AS sm
JOIN `{{PROJECT_ID}}.{{STG}}.persona` AS p
  ON p.persona_id = sm.persona_id
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS dp
  ON dp.id_persona = p.persona_id
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS du
  ON du.id_ubicacion = p.ubicacion_id
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS dt
  ON dt.id_tiempo = sm.fecha_registro
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_SECCION_FISICA` AS dsf
  ON dsf.id_seccion_fisica = sm.id_seccion_fisica
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS dm
  ON dm.id_meta = IF(
    sm.meta_id IS NULL,
    'SIN_META',
    CONCAT('SECCION_FISICA|SEMANAL|', CAST(sm.valor_meta AS STRING), '|', TRIM(sm.meta_unidad), '|', IF(sm.meta_vigente, '1', '0'))
  )
ORDER BY sm.fecha_hora ASC, sm.sesion_id ASC;

-- H2. FACT_CONTROL_SOCIAL (1 fila = 1 fila de contacto_social) ----------------
DROP TABLE IF EXISTS `{{PROJECT_ID}}.{{MART}}.FACT_CONTROL_SOCIAL`;

CREATE TABLE `{{PROJECT_ID}}.{{MART}}.FACT_CONTROL_SOCIAL`
PARTITION BY DATE_TRUNC(fecha_registro, MONTH)
CLUSTER BY key_persona, key_control_social
AS
WITH contactos_base AS (
  SELECT c.contacto_id,
         c.persona_id,
         c.fecha_hora,
         DATE(c.fecha_hora) AS fecha_registro,
         DATE_TRUNC(DATE(c.fecha_hora), ISOWEEK) AS inicio_semana,
         CONCAT(UPPER(c.modalidad), '|', UPPER(c.origen)) AS id_control_social,
         c.estado,
         IF(
           c.estado = 'VALIDO'
           AND ROW_NUMBER() OVER (
             PARTITION BY c.persona_id, DATE(c.fecha_hora), c.estado
             ORDER BY c.fecha_hora ASC, c.contacto_id ASC
           ) = 1,
           1,
           0
         ) AS dia_aportado
  FROM `{{PROJECT_ID}}.{{STG}}.contacto_social` AS c
),
contacto_con_meta AS (
  SELECT cb.*,
         m.meta_id,
         m.valor_meta,
         m.unidad AS meta_unidad,
         m.vigente AS meta_vigente
  FROM contactos_base AS cb
  LEFT JOIN `{{PROJECT_ID}}.{{STG}}.meta_semanal` AS m
    ON m.persona_id = cb.persona_id
   AND m.habito = 'CONTACTO_SOCIAL'
   AND m.inicio_semana <= cb.inicio_semana
   AND m.vigente = TRUE
  QUALIFY ROW_NUMBER() OVER (
    PARTITION BY cb.contacto_id
    ORDER BY m.inicio_semana DESC, m.version_meta DESC
  ) = 1
)
SELECT dp.key_persona,
       dt.key_tiempo,
       du.key_ubicacion,
       dcs.key_control_social,
       dm.key_meta,
       cm.contacto_id AS id_contacto,
       1 AS cantidad_contactos,
       cm.dia_aportado,
       cm.valor_meta AS meta_dias_semanal,
       cm.estado AS estado_registro,
       cm.fecha_hora AS fecha_hora_registro,
       cm.fecha_registro,
       fecha_corte
FROM contacto_con_meta AS cm
JOIN `{{PROJECT_ID}}.{{STG}}.persona` AS p
  ON p.persona_id = cm.persona_id
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS dp
  ON dp.id_persona = p.persona_id
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS du
  ON du.id_ubicacion = p.ubicacion_id
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS dt
  ON dt.id_tiempo = cm.fecha_registro
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_CONTROL_SOCIAL` AS dcs
  ON dcs.id_control_social = cm.id_control_social
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS dm
  ON dm.id_meta = IF(
    cm.meta_id IS NULL,
    'SIN_META',
    CONCAT('CONTROL_SOCIAL|SEMANAL|', CAST(cm.valor_meta AS STRING), '|', TRIM(cm.meta_unidad), '|', IF(cm.meta_vigente, '1', '0'))
  )
ORDER BY cm.fecha_hora ASC, cm.contacto_id ASC;

-- H3. FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES (1 fila = 1 fila de resultado_control)
DROP TABLE IF EXISTS `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES`;

CREATE TABLE `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES`
PARTITION BY DATE_TRUNC(fecha_registro, MONTH)
CLUSTER BY key_persona, key_control_cardiometabolico
AS
SELECT dp.key_persona,
       dt.key_tiempo,
       du.key_ubicacion,
       ccm.key_control_cardiometabolico,
       dm.key_meta,
       r.resultado_id AS id_resultado,
       r.valor_numerico,
       r.valor_sistolica,
       r.valor_diastolica,
       cp.valor_meta_min,
       cp.valor_meta_max,
       cp.valor_meta_max_diast,
       r.es_referencia,
       r.dentro_de_meta,
       CASE
         WHEN NOT r.validado THEN 'PENDIENTE_VALIDACION'
         WHEN r.control_id IS NULL OR r.dentro_de_meta IS NULL THEN 'SIN_META'
         WHEN r.dentro_de_meta THEN 'DENTRO_META'
         ELSE 'FUERA_META'
       END AS estado_datos,
       r.fecha_medicion,
       DATE(r.fecha_medicion) AS fecha_registro,
       fecha_corte
FROM `{{PROJECT_ID}}.{{STG}}.resultado_control` AS r
JOIN `{{PROJECT_ID}}.{{STG}}.persona` AS p
  ON p.persona_id = r.persona_id
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS dp
  ON dp.id_persona = p.persona_id
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS du
  ON du.id_ubicacion = p.ubicacion_id
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS dt
  ON dt.id_tiempo = DATE(r.fecha_medicion)
LEFT JOIN `{{PROJECT_ID}}.{{STG}}.control_programado` AS cp
  ON cp.control_id = r.control_id
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_CONTROL_CARDIOMETABOLICO` AS ccm
  ON ccm.id_control_cardiometabolico = CONCAT(
    CASE r.tipo_control
      WHEN 'Presión arterial' THEN 'PRESION_ARTERIAL'
      WHEN 'Glucosa' THEN 'GLUCOSA'
      WHEN 'Colesterol LDL' THEN 'COLESTEROL_LDL'
      WHEN 'IMC' THEN 'IMC'
    END,
    '|', UPPER(r.origen), '|', IF(r.validado, '1', '0')
  )
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS dm
  ON dm.id_meta = IF(
    cp.control_id IS NULL,
    'SIN_META',
    CONCAT('CARDIOMETABOLICA|MENSUAL|', TRIM(cp.criterio_meta_texto), '|', TRIM(cp.unidad), '|', IF(cp.vigente, '1', '0'))
  )
ORDER BY r.fecha_medicion ASC, r.resultado_id ASC;
