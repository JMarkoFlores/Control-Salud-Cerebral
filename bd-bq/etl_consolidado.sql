-- =============================================================================
-- ENTRADA: ETL DEL DATA MART EN BIGQUERY
-- Ejecutar después de extraer las tablas OLTP y cargarlas en mart_stg.
-- Orden: dimensiones, hechos, vistas BI y validaciones.
-- Cada sección usa BEGIN/END para aislar sus variables DECLARE.
-- =============================================================================
-- SECCIÓN: CARGA DE DIMENSIONES
BEGIN
-- =============================================================================
-- G1 | BIGQUERY 02. CARGA DE DIMENSIONES (7 DIMENSIONES)
-- Se ejecuta después de cargar mart_stg desde etl-extract.
-- =============================================================================

DECLARE hoy DATE DEFAULT CURRENT_DATE('America/Lima');
DECLARE desde DATE;
DECLARE hasta DATE;

-- D1. DIM_PERSONA -------------------------------------------------------------
-- Las personas nuevas reciben una KEY secuencial estable. Las existentes la conservan.
CREATE TEMP TABLE nuevas_personas AS
SELECT s.*,
       (SELECT IFNULL(MAX(key_persona), 0) FROM `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA`)
       + ROW_NUMBER() OVER (ORDER BY s.id_persona) AS key_persona
FROM (
  SELECT p.persona_id AS id_persona,
         IF(p.activo, 'ACTIVO', 'INACTIVO') AS estado,
         CASE
           WHEN DATE_DIFF(hoy, p.fecha_nacimiento, YEAR)
                - IF(DATE_ADD(p.fecha_nacimiento, INTERVAL DATE_DIFF(hoy, p.fecha_nacimiento, YEAR) YEAR) > hoy, 1, 0)
                BETWEEN 30 AND 39 THEN '30-39'
           WHEN DATE_DIFF(hoy, p.fecha_nacimiento, YEAR)
                - IF(DATE_ADD(p.fecha_nacimiento, INTERVAL DATE_DIFF(hoy, p.fecha_nacimiento, YEAR) YEAR) > hoy, 1, 0)
                BETWEEN 40 AND 49 THEN '40-49'
           WHEN DATE_DIFF(hoy, p.fecha_nacimiento, YEAR)
                - IF(DATE_ADD(p.fecha_nacimiento, INTERVAL DATE_DIFF(hoy, p.fecha_nacimiento, YEAR) YEAR) > hoy, 1, 0)
                BETWEEN 50 AND 59 THEN '50-59'
           WHEN DATE_DIFF(hoy, p.fecha_nacimiento, YEAR)
                - IF(DATE_ADD(p.fecha_nacimiento, INTERVAL DATE_DIFF(hoy, p.fecha_nacimiento, YEAR) YEAR) > hoy, 1, 0)
                BETWEEN 60 AND 65 THEN '60-65'
           ELSE 'FUERA_RANGO'
         END AS grupo_edad,
         p.fecha_nacimiento,
         p.fecha_alta,
         p.sexo,
         TRIM(CONCAT(p.nombres, ' ', p.apellidos)) AS nombres
  FROM `{{PROJECT_ID}}.{{STG}}.persona` AS p
) AS s
LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS d
  ON d.id_persona = s.id_persona
WHERE d.id_persona IS NULL;

CREATE TEMP TABLE personas_preparadas AS
SELECT s.*, n.key_persona
FROM (
  SELECT p.persona_id AS id_persona,
         IF(p.activo, 'ACTIVO', 'INACTIVO') AS estado,
         CASE
           WHEN DATE_DIFF(hoy, p.fecha_nacimiento, YEAR)
                - IF(DATE_ADD(p.fecha_nacimiento, INTERVAL DATE_DIFF(hoy, p.fecha_nacimiento, YEAR) YEAR) > hoy, 1, 0)
                BETWEEN 30 AND 39 THEN '30-39'
           WHEN DATE_DIFF(hoy, p.fecha_nacimiento, YEAR)
                - IF(DATE_ADD(p.fecha_nacimiento, INTERVAL DATE_DIFF(hoy, p.fecha_nacimiento, YEAR) YEAR) > hoy, 1, 0)
                BETWEEN 40 AND 49 THEN '40-49'
           WHEN DATE_DIFF(hoy, p.fecha_nacimiento, YEAR)
                - IF(DATE_ADD(p.fecha_nacimiento, INTERVAL DATE_DIFF(hoy, p.fecha_nacimiento, YEAR) YEAR) > hoy, 1, 0)
                BETWEEN 50 AND 59 THEN '50-59'
           WHEN DATE_DIFF(hoy, p.fecha_nacimiento, YEAR)
                - IF(DATE_ADD(p.fecha_nacimiento, INTERVAL DATE_DIFF(hoy, p.fecha_nacimiento, YEAR) YEAR) > hoy, 1, 0)
                BETWEEN 60 AND 65 THEN '60-65'
           ELSE 'FUERA_RANGO'
         END AS grupo_edad,
         p.fecha_nacimiento,
         p.fecha_alta,
         p.sexo,
         TRIM(CONCAT(p.nombres, ' ', p.apellidos)) AS nombres
  FROM `{{PROJECT_ID}}.{{STG}}.persona` AS p
) AS s
LEFT JOIN nuevas_personas AS n
  ON n.id_persona = s.id_persona;

MERGE `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS T
USING personas_preparadas AS S
ON T.id_persona = S.id_persona
WHEN MATCHED THEN
  UPDATE SET
    estado = S.estado,
    grupo_edad = S.grupo_edad,
    fecha_nacimiento = S.fecha_nacimiento,
    fecha_alta = S.fecha_alta,
    sexo = S.sexo,
    nombres = S.nombres
WHEN NOT MATCHED THEN
  INSERT (key_persona, estado, grupo_edad, fecha_nacimiento, fecha_alta, sexo, nombres, id_persona)
  VALUES (S.key_persona, S.estado, S.grupo_edad, S.fecha_nacimiento, S.fecha_alta, S.sexo, S.nombres, S.id_persona);

-- D2. DIM_TIEMPO --------------------------------------------------------------
-- Cubre desde el inicio más antiguo hasta el máximo entre hoy y los registros del OLTP.
CREATE TEMP TABLE rango_fechas AS
SELECT MIN(fecha) AS inicio_seguimiento,
       MAX(fecha) AS fin_seguimiento
FROM (
  SELECT DATE(fecha_alta) AS fecha FROM `{{PROJECT_ID}}.{{STG}}.persona`
  UNION ALL SELECT inicio_semana FROM `{{PROJECT_ID}}.{{STG}}.meta_semanal`
  UNION ALL SELECT DATE(fecha_hora) FROM `{{PROJECT_ID}}.{{STG}}.sesion_fisica`
  UNION ALL SELECT DATE(fecha_hora) FROM `{{PROJECT_ID}}.{{STG}}.contacto_social`
  UNION ALL SELECT fecha FROM `{{PROJECT_ID}}.{{STG}}.confirmacion_diaria`
  UNION ALL SELECT mes_periodo FROM `{{PROJECT_ID}}.{{STG}}.control_programado`
  UNION ALL SELECT DATE(fecha_medicion) FROM `{{PROJECT_ID}}.{{STG}}.resultado_control`
);

SET desde = (
  SELECT DATE_TRUNC(DATE_TRUNC(IFNULL(MIN(inicio_seguimiento), hoy), MONTH), ISOWEEK)
  FROM rango_fechas
);
SET hasta = (
  SELECT GREATEST(hoy, IFNULL(MAX(fin_seguimiento), hoy))
  FROM rango_fechas
);

CREATE TEMP TABLE calendario AS
SELECT fecha
FROM UNNEST(GENERATE_DATE_ARRAY(desde, hasta)) AS fecha;

MERGE `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS T
USING (
  SELECT CAST(FORMAT_DATE('%Y%m%d', fecha) AS INT64) AS key_tiempo,
         EXTRACT(YEAR FROM fecha) AS anio,
         EXTRACT(QUARTER FROM fecha) AS trimestre,
         EXTRACT(MONTH FROM fecha) AS mes,
         EXTRACT(ISOWEEK FROM fecha) AS semana,
         EXTRACT(DAY FROM fecha) AS dia,
         CASE FORMAT_DATE('%A', fecha)
           WHEN 'Monday' THEN 'lunes'
           WHEN 'Tuesday' THEN 'martes'
           WHEN 'Wednesday' THEN 'miércoles'
           WHEN 'Thursday' THEN 'jueves'
           WHEN 'Friday' THEN 'viernes'
           WHEN 'Saturday' THEN 'sábado'
           WHEN 'Sunday' THEN 'domingo'
           ELSE FORMAT_DATE('%A', fecha)
         END AS dia_semana,
         fecha AS id_tiempo
  FROM calendario
) AS S
ON T.id_tiempo = S.id_tiempo
WHEN MATCHED THEN
  UPDATE SET
    anio = S.anio, trimestre = S.trimestre, mes = S.mes,
    semana = S.semana, dia = S.dia, dia_semana = S.dia_semana
WHEN NOT MATCHED THEN
  INSERT (key_tiempo, anio, trimestre, mes, semana, dia, dia_semana, id_tiempo)
  VALUES (S.key_tiempo, S.anio, S.trimestre, S.mes, S.semana, S.dia, S.dia_semana, S.id_tiempo);

-- D3. DIM_UBICACION -----------------------------------------------------------
MERGE `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS T
USING (
  SELECT ubicacion_id AS key_ubicacion, pais, departamento, provincia, ciudad, distrito, ubicacion_id AS id_ubicacion
  FROM `{{PROJECT_ID}}.{{STG}}.ubicacion`
) AS S
ON T.id_ubicacion = S.id_ubicacion
WHEN MATCHED THEN
  UPDATE SET
    pais = S.pais, departamento = S.departamento, provincia = S.provincia,
    ciudad = S.ciudad, distrito = S.distrito
WHEN NOT MATCHED THEN
  INSERT (key_ubicacion, pais, departamento, provincia, ciudad, distrito, id_ubicacion)
  VALUES (S.key_ubicacion, S.pais, S.departamento, S.provincia, S.ciudad, S.distrito, S.id_ubicacion);

-- D4. DIM_SECCION_FISICA (sin campo origen) -----------------------------------
CREATE OR REPLACE TABLE `{{PROJECT_ID}}.{{MART}}.DIM_SECCION_FISICA` AS
WITH catalogo AS (
  SELECT UPPER(tipo_seccion_fisica) AS id_seccion_fisica,
         'SEMANAL' AS periodicidad,
         tipo_seccion_fisica,
         'MINUTOS' AS unidad_medida
  FROM UNNEST([
    'Caminata parque',
    'Caminata ciudad',
    'Ejercicio en casa',
    'Gimnasio',
    'Fútbol',
    'Natación',
    'Vóley',
    'Otro'
  ]) AS tipo_seccion_fisica
)
SELECT ROW_NUMBER() OVER (ORDER BY id_seccion_fisica) AS key_seccion_fisica,
       periodicidad,
       tipo_seccion_fisica,
       unidad_medida,
       id_seccion_fisica
FROM catalogo;

-- D5. DIM_CONTROL_SOCIAL ------------------------------------------------------
CREATE OR REPLACE TABLE `{{PROJECT_ID}}.{{MART}}.DIM_CONTROL_SOCIAL` AS
WITH catalogo AS (
  SELECT CONCAT(UPPER(modalidad), '|', UPPER(origen)) AS id_control_social,
         'SEMANAL' AS periodicidad,
         modalidad,
         origen,
         'DIAS' AS unidad_medida
  FROM UNNEST(['Llamadas', 'Visita familiar', 'Conversación presencial', 'Videollamada', 'Otro']) AS modalidad
  CROSS JOIN UNNEST(['Autorreporte', 'Dispositivo', 'Otro']) AS origen
)
SELECT ROW_NUMBER() OVER (ORDER BY id_control_social) AS key_control_social,
       periodicidad,
       modalidad,
       origen,
       unidad_medida,
       id_control_social
FROM catalogo;

-- D6. DIM_CONTROL_CARDIOMETABOLICO (factor + origen_resultado + estado_validacion)
CREATE OR REPLACE TABLE `{{PROJECT_ID}}.{{MART}}.DIM_CONTROL_CARDIOMETABOLICO` AS
WITH catalogo_app AS (
  SELECT * FROM UNNEST([
    STRUCT('PRESION_ARTERIAL' AS id_factor, 'Presión arterial' AS tipo_control, 'mmHg' AS unidad_medida, 'Tensiómetro en casa' AS origen_resultado),
    STRUCT('PRESION_ARTERIAL', 'Presión arterial', 'mmHg', 'Consultorio médico'),
    STRUCT('PRESION_ARTERIAL', 'Presión arterial', 'mmHg', 'Farmacia'),
    STRUCT('PRESION_ARTERIAL', 'Presión arterial', 'mmHg', 'Otro'),
    STRUCT('GLUCOSA', 'Glucosa', 'mg/dL', 'Glucómetro en casa'),
    STRUCT('GLUCOSA', 'Glucosa', 'mg/dL', 'Examen de laboratorio'),
    STRUCT('GLUCOSA', 'Glucosa', 'mg/dL', 'Farmacia'),
    STRUCT('GLUCOSA', 'Glucosa', 'mg/dL', 'Otro'),
    STRUCT('COLESTEROL_LDL', 'Colesterol LDL', 'mg/dL', 'Examen de laboratorio'),
    STRUCT('COLESTEROL_LDL', 'Colesterol LDL', 'mg/dL', 'Consultorio médico'),
    STRUCT('COLESTEROL_LDL', 'Colesterol LDL', 'mg/dL', 'Farmacia'),
    STRUCT('COLESTEROL_LDL', 'Colesterol LDL', 'mg/dL', 'Otro'),
    STRUCT('IMC', 'IMC', 'kg/m²', 'Medición en casa'),
    STRUCT('IMC', 'IMC', 'kg/m²', 'Consultorio médico'),
    STRUCT('IMC', 'IMC', 'kg/m²', 'Farmacia'),
    STRUCT('IMC', 'IMC', 'kg/m²', 'Otro')
  ])
),
unificado AS (
  SELECT CONCAT(id_factor, '|', UPPER(origen_resultado), '|1') AS id_control_cardiometabolico,
         'MENSUAL' AS periodicidad,
         tipo_control,
         unidad_medida,
         origen_resultado,
         'VALIDADO' AS estado_validacion
  FROM catalogo_app

  UNION DISTINCT

  SELECT CONCAT(
           CASE r.tipo_control
             WHEN 'Presión arterial' THEN 'PRESION_ARTERIAL'
             WHEN 'Glucosa' THEN 'GLUCOSA'
             WHEN 'Colesterol LDL' THEN 'COLESTEROL_LDL'
             WHEN 'IMC' THEN 'IMC'
           END,
           '|', UPPER(r.origen), '|', IF(r.validado, '1', '0')
         ) AS id_control_cardiometabolico,
         'MENSUAL' AS periodicidad,
         r.tipo_control,
         CASE r.tipo_control
           WHEN 'Presión arterial' THEN 'mmHg'
           WHEN 'Glucosa' THEN 'mg/dL'
           WHEN 'Colesterol LDL' THEN 'mg/dL'
           WHEN 'IMC' THEN 'kg/m²'
         END AS unidad_medida,
         CASE UPPER(r.origen)
           WHEN 'GLUCÓMETRO EN CASA' THEN 'Glucómetro en casa'
           WHEN 'GLUCOMETRO EN CASA' THEN 'Glucómetro en casa'
           WHEN 'TENSIÓMETRO EN CASA' THEN 'Tensiómetro en casa'
           WHEN 'TENSIOMETRO EN CASA' THEN 'Tensiómetro en casa'
           WHEN 'MEDICIÓN EN CASA' THEN 'Medición en casa'
           WHEN 'MEDICION EN CASA' THEN 'Medición en casa'
           WHEN 'EXAMEN DE LABORATORIO' THEN 'Examen de laboratorio'
           WHEN 'CONSULTORIO MÉDICO' THEN 'Consultorio médico'
           WHEN 'CONSULTORIO MEDICO' THEN 'Consultorio médico'
           WHEN 'FARMACIA' THEN 'Farmacia'
           WHEN 'AUTORREPORTE' THEN 'Autorreporte'
           WHEN 'DISPOSITIVO' THEN 'Dispositivo'
           WHEN 'LABORATORIO' THEN 'Laboratorio'
           ELSE 'Otro'
         END AS origen_resultado,
         IF(r.validado, 'VALIDADO', 'PENDIENTE') AS estado_validacion
  FROM `{{PROJECT_ID}}.{{STG}}.resultado_control` AS r
)
SELECT ROW_NUMBER() OVER (ORDER BY id_control_cardiometabolico) AS key_control_cardiometabolico,
       periodicidad,
       tipo_control,
       unidad_medida,
       origen_resultado,
       estado_validacion,
       id_control_cardiometabolico
FROM unificado;

-- D7. DIM_META (sin version_meta ni origen_meta, sin filas repetidas) --------
CREATE OR REPLACE TABLE `{{PROJECT_ID}}.{{MART}}.DIM_META` AS
WITH unificado AS (
  SELECT DISTINCT
         CONCAT(
           CASE m.habito
             WHEN 'ACTIVIDAD_FISICA' THEN 'SECCION_FISICA'
             WHEN 'CONTACTO_SOCIAL' THEN 'CONTROL_SOCIAL'
           END,
           '|SEMANAL|', CAST(m.valor_meta AS STRING), '|', TRIM(m.unidad), '|', IF(m.vigente, '1', '0')
         ) AS id_meta,
         CASE m.habito
           WHEN 'ACTIVIDAD_FISICA' THEN 'SECCION_FISICA'
           WHEN 'CONTACTO_SOCIAL' THEN 'CONTROL_SOCIAL'
         END AS tipo_meta,
         'SEMANAL' AS periodicidad,
         CAST(m.valor_meta AS STRING) AS criterio_meta,
         TRIM(m.unidad) AS unidad,
         m.vigente AS vigencia
  FROM `{{PROJECT_ID}}.{{STG}}.meta_semanal` AS m

  UNION ALL

  SELECT DISTINCT
         CONCAT(
           'CARDIOMETABOLICA|MENSUAL|',
           TRIM(c.criterio_meta_texto), '|', TRIM(c.unidad), '|', IF(c.vigente, '1', '0')
         ) AS id_meta,
         'CARDIOMETABOLICA' AS tipo_meta,
         'MENSUAL' AS periodicidad,
         TRIM(c.criterio_meta_texto) AS criterio_meta,
         TRIM(c.unidad) AS unidad,
         c.vigente AS vigencia
  FROM `{{PROJECT_ID}}.{{STG}}.control_programado` AS c

  UNION ALL

  SELECT 'SIN_META' AS id_meta,
         'SIN_META' AS tipo_meta,
         'NO_APLICA' AS periodicidad,
         CAST(NULL AS STRING) AS criterio_meta,
         CAST(NULL AS STRING) AS unidad,
         CAST(NULL AS BOOL) AS vigencia
)
SELECT ROW_NUMBER() OVER (ORDER BY id_meta) AS key_meta,
       tipo_meta,
       periodicidad,
       criterio_meta,
       unidad,
       vigencia,
       id_meta
FROM unificado;
END;

-- SECCIÓN: CARGA DE HECHOS
BEGIN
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
  );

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
  );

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
  );
END;

-- SECCIÓN: CREACIÓN DE VISTAS BI
BEGIN
-- =============================================================================
-- G1 | BIGQUERY 04. VISTAS DE INDICADORES PARA DASHBOARD BI
-- Construidas exclusivamente desde los 3 FACT_* (solo semanas/meses con registros).
-- Se conservan los nombres y columnas que consume dashboard-bi.
-- =============================================================================

CREATE OR REPLACE VIEW `{{PROJECT_ID}}.{{BI}}.v_IndicadoresSemanales` AS
WITH SemanalBase AS (
  -- CAF: Actividad física agregada por persona y semana (solo registros válidos)
  SELECT p.key_persona, p.sexo, p.estado AS estado_persona, p.fecha_nacimiento,
         u.key_ubicacion, u.pais, u.departamento, u.provincia, u.ciudad, u.distrito,
         DATE_TRUNC(t.id_tiempo, ISOWEEK) AS periodo,
         'CAF' AS codigo_indicador,
         'Actividad física' AS tipo_seguimiento,
         'MINUTOS' AS unidad_medida,
         ARRAY_AGG(m.id_meta ORDER BY f.fecha_hora_registro DESC, f.id_sesion DESC LIMIT 1)[SAFE_OFFSET(0)] AS id_meta,
         SUM(f.duracion_minutos) AS minutos_realizados,
         ARRAY_AGG(
           f.meta_minutos_semanal
           ORDER BY IF(f.meta_minutos_semanal IS NULL, 1, 0), f.fecha_hora_registro DESC, f.id_sesion DESC
           LIMIT 1
         )[SAFE_OFFSET(0)] AS meta_minutos_semanal,
         CAST(NULL AS INT64) AS dias_con_contacto,
         CAST(NULL AS INT64) AS meta_dias_semanal,
         MAX(f.fecha_corte) AS fecha_corte
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_SECCION_FISICA` AS f
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS p
    ON p.key_persona = f.key_persona
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS t
    ON t.key_tiempo = f.key_tiempo
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS u
    ON u.key_ubicacion = f.key_ubicacion
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS m
    ON m.key_meta = f.key_meta
  WHERE f.estado_registro = 'VALIDO'
  GROUP BY p.key_persona, p.sexo, p.estado, p.fecha_nacimiento,
           u.key_ubicacion, u.pais, u.departamento, u.provincia, u.ciudad, u.distrito,
           DATE_TRUNC(t.id_tiempo, ISOWEEK)

  UNION ALL

  -- CCS: Contacto social agregado por persona y semana (solo registros válidos)
  SELECT p.key_persona, p.sexo, p.estado AS estado_persona, p.fecha_nacimiento,
         u.key_ubicacion, u.pais, u.departamento, u.provincia, u.ciudad, u.distrito,
         DATE_TRUNC(t.id_tiempo, ISOWEEK) AS periodo,
         'CCS' AS codigo_indicador,
         'Contacto social' AS tipo_seguimiento,
         'DIAS' AS unidad_medida,
         ARRAY_AGG(m.id_meta ORDER BY f.fecha_hora_registro DESC, f.id_contacto DESC LIMIT 1)[SAFE_OFFSET(0)] AS id_meta,
         CAST(NULL AS INT64) AS minutos_realizados,
         CAST(NULL AS INT64) AS meta_minutos_semanal,
         SUM(f.dia_aportado) AS dias_con_contacto,
         ARRAY_AGG(
           f.meta_dias_semanal
           ORDER BY IF(f.meta_dias_semanal IS NULL, 1, 0), f.fecha_hora_registro DESC, f.id_contacto DESC
           LIMIT 1
         )[SAFE_OFFSET(0)] AS meta_dias_semanal,
         MAX(f.fecha_corte) AS fecha_corte
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROL_SOCIAL` AS f
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS p
    ON p.key_persona = f.key_persona
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS t
    ON t.key_tiempo = f.key_tiempo
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS u
    ON u.key_ubicacion = f.key_ubicacion
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS m
    ON m.key_meta = f.key_meta
  WHERE f.estado_registro = 'VALIDO'
  GROUP BY p.key_persona, p.sexo, p.estado, p.fecha_nacimiento,
           u.key_ubicacion, u.pais, u.departamento, u.provincia, u.ciudad, u.distrito,
           DATE_TRUNC(t.id_tiempo, ISOWEEK)
),
Calculos AS (
  SELECT d.*,
         DATE_ADD(d.periodo, INTERVAL 6 DAY) AS fin_periodo,
         EXTRACT(YEAR FROM d.periodo) AS anio,
         EXTRACT(ISOWEEK FROM d.periodo) AS semana,
         IFNULL(d.minutos_realizados, d.dias_con_contacto) AS numerador,
         IFNULL(d.meta_minutos_semanal, d.meta_dias_semanal) AS denominador,
         DATE_DIFF(
           IF(DATE_ADD(d.periodo, INTERVAL 6 DAY) < d.fecha_corte, DATE_ADD(d.periodo, INTERVAL 6 DAY), d.fecha_corte),
           d.fecha_nacimiento,
           YEAR
         ) AS edad
  FROM SemanalBase AS d
),
Evaluado AS (
  SELECT c.*,
         IF(
           c.denominador IS NOT NULL,
           SAFE_DIVIDE(100.0 * c.numerador, NULLIF(c.denominador, 0)),
           NULL
         ) AS porcentaje_calculado
  FROM Calculos AS c
)
SELECT e.key_persona, e.sexo, e.estado_persona,
       e.key_ubicacion, e.pais, e.departamento, e.provincia, e.ciudad, e.distrito,
       e.periodo, e.fin_periodo, e.anio, e.semana, e.edad,
       CASE
         WHEN e.edad BETWEEN 30 AND 39 THEN '30-39'
         WHEN e.edad BETWEEN 40 AND 49 THEN '40-49'
         WHEN e.edad BETWEEN 50 AND 59 THEN '50-59'
         WHEN e.edad BETWEEN 60 AND 65 THEN '60-65'
         ELSE 'FUERA_RANGO'
       END AS grupo_edad,
       IF(e.edad BETWEEN 30 AND 65, 1, 0) AS en_rango_edad,
       e.codigo_indicador, e.tipo_seguimiento, e.unidad_medida,
       e.id_meta,
       CAST(NULL AS INT64) AS version_meta,
       CAST(NULL AS STRING) AS origen_meta,
       e.minutos_realizados, e.meta_minutos_semanal,
       e.dias_con_contacto, e.meta_dias_semanal,
       e.numerador, e.denominador,
       ROUND(e.porcentaje_calculado, 2) AS porcentaje,
       IF(e.denominador IS NULL, 'SIN_META', IF(e.fin_periodo >= e.fecha_corte, 'EN_CURSO', 'CONFIRMADO')) AS estado_datos,
       CASE
         WHEN e.denominador IS NULL THEN 'SIN_META'
         WHEN e.codigo_indicador = 'CAF' THEN
           CASE
             WHEN e.porcentaje_calculado >= 100 THEN 'OPTIMO'
             WHEN e.porcentaje_calculado >= 70 THEN 'BUENO'
             WHEN e.porcentaje_calculado >= 50 THEN 'REGULAR'
             ELSE 'MALO'
           END
         WHEN e.porcentaje_calculado >= 100 THEN 'BUENO'
         WHEN e.porcentaje_calculado > 0 THEN 'REGULAR'
         ELSE 'MALO'
       END AS estado_indicador,
       IF(e.porcentaje_calculado IS NOT NULL, 1, 0) AS es_evaluable,
       IF(e.fin_periodo < e.fecha_corte, 1, 0) AS periodo_cerrado,
       e.fecha_corte
FROM Evaluado AS e;

CREATE OR REPLACE VIEW `{{PROJECT_ID}}.{{BI}}.v_ControlesDetalle` AS
WITH Datos AS (
  -- Una fila por persona, mes y factor (priorizando el resultado de referencia o el más reciente del mes).
  SELECT p.key_persona, p.sexo, p.estado AS estado_persona,
         p.fecha_nacimiento,
         u.key_ubicacion, u.pais, u.departamento, u.provincia, u.ciudad, u.distrito,
         DATE_TRUNC(t.id_tiempo, MONTH) AS periodo,
         LAST_DAY(t.id_tiempo) AS fin_periodo,
         t.anio, t.trimestre, t.mes,
         IF(LAST_DAY(t.id_tiempo) < f.fecha_corte, LAST_DAY(t.id_tiempo), f.fecha_corte) AS fecha_edad,
         CASE ccm.tipo_control
           WHEN 'Presión arterial' THEN 'PRESION_ARTERIAL'
           WHEN 'Glucosa' THEN 'GLUCOSA'
           WHEN 'Colesterol LDL' THEN 'COLESTEROL_LDL'
           WHEN 'IMC' THEN 'IMC'
         END AS id_tipo_seguimiento,
         ccm.tipo_control,
         ccm.origen_resultado,
         ccm.estado_validacion,
         IF(f.es_referencia, 1, 0) AS resultado_referencia,
         m.id_meta, m.criterio_meta, m.unidad,
         IF(f.estado_datos = 'DENTRO_META', 1, 0) AS factores_dentro_meta,
         IF(f.estado_datos IN ('DENTRO_META', 'FUERA_META'), 1, 0) AS factores_previstos,
         IF(f.estado_datos = 'PENDIENTE_VALIDACION', 'PENDIENTE', f.estado_datos) AS estado_datos,
         f.fecha_corte
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES` AS f
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS p
    ON p.key_persona = f.key_persona
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS t
    ON t.key_tiempo = f.key_tiempo
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS u
    ON u.key_ubicacion = f.key_ubicacion
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_CONTROL_CARDIOMETABOLICO` AS ccm
    ON ccm.key_control_cardiometabolico = f.key_control_cardiometabolico
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS m
    ON m.key_meta = f.key_meta
  QUALIFY ROW_NUMBER() OVER (
    PARTITION BY f.key_persona, DATE_TRUNC(t.id_tiempo, MONTH), ccm.tipo_control
    ORDER BY f.es_referencia DESC, f.fecha_medicion DESC, f.id_resultado DESC
  ) = 1
),
CalculoEdad AS (
  SELECT d.*,
         DATE_DIFF(d.fecha_edad, d.fecha_nacimiento, YEAR) AS edad
  FROM Datos AS d
)
SELECT c.key_persona, c.sexo, c.estado_persona,
       c.key_ubicacion, c.pais, c.departamento, c.provincia, c.ciudad, c.distrito,
       c.periodo, c.fin_periodo, c.anio, c.trimestre, c.mes, c.edad,
       CASE
         WHEN c.edad BETWEEN 30 AND 39 THEN '30-39'
         WHEN c.edad BETWEEN 40 AND 49 THEN '40-49'
         WHEN c.edad BETWEEN 50 AND 59 THEN '50-59'
         WHEN c.edad BETWEEN 60 AND 65 THEN '60-65'
         ELSE 'FUERA_RANGO'
       END AS grupo_edad,
       IF(c.edad BETWEEN 30 AND 65, 1, 0) AS en_rango_edad,
       c.id_tipo_seguimiento, c.tipo_control, c.origen_resultado,
       c.estado_validacion, c.resultado_referencia,
       c.id_meta, c.criterio_meta, c.unidad,
       c.factores_dentro_meta, c.factores_previstos, c.estado_datos, c.fecha_corte
FROM CalculoEdad AS c;

CREATE OR REPLACE VIEW `{{PROJECT_ID}}.{{BI}}.v_IndicadorFCM` AS
WITH Mensual AS (
  SELECT key_persona, sexo, estado_persona,
         key_ubicacion, pais, departamento, provincia, ciudad, distrito,
         periodo, fin_periodo, anio, trimestre, mes,
         edad, grupo_edad, en_rango_edad, fecha_corte,
         SUM(CAST(factores_dentro_meta AS INT64)) AS numerador,
         SUM(CAST(factores_previstos AS INT64)) AS denominador,
         SUM(IF(estado_datos IN ('DENTRO_META', 'FUERA_META'), 1, 0)) AS factores_evaluados,
         SUM(IF(estado_datos = 'PENDIENTE', 1, 0)) AS factores_pendientes,
         SUM(IF(estado_datos = 'SIN_META', 1, 0)) AS factores_sin_seguimiento,
         0 AS factores_no_programados
  FROM `{{PROJECT_ID}}.{{BI}}.v_ControlesDetalle`
  GROUP BY key_persona, sexo, estado_persona,
           key_ubicacion, pais, departamento, provincia, ciudad, distrito,
           periodo, fin_periodo, anio, trimestre, mes,
           edad, grupo_edad, en_rango_edad, fecha_corte
),
Calculo AS (
  SELECT m.*,
         SAFE_DIVIDE(100.0 * m.numerador, NULLIF(m.denominador, 0)) AS porcentaje_calculado
  FROM Mensual AS m
)
SELECT c.key_persona, c.sexo, c.estado_persona,
       c.key_ubicacion, c.pais, c.departamento, c.provincia, c.ciudad, c.distrito,
       c.periodo, c.fin_periodo, c.anio, c.trimestre, c.mes,
       c.edad, c.grupo_edad, c.en_rango_edad, c.fecha_corte,
       c.numerador, c.denominador, c.factores_evaluados, c.factores_pendientes,
       c.factores_sin_seguimiento, c.factores_no_programados,
       'FCM' AS codigo_indicador, 'FACTORES' AS unidad_medida,
       IF(c.factores_evaluados > 0, ROUND(c.porcentaje_calculado, 2), NULL) AS porcentaje,
       CASE
         WHEN c.denominador = 0 THEN IF(c.factores_pendientes > 0, 'PENDIENTE', 'SIN_META')
         WHEN c.factores_pendientes > 0 THEN 'PENDIENTE'
         ELSE 'CONFIRMADO'
       END AS estado_datos,
       CASE
         WHEN c.denominador = 0 THEN IF(c.factores_pendientes > 0, 'DATOS_PENDIENTES', 'SIN_META')
         WHEN c.factores_pendientes > 0 OR c.factores_evaluados = 0 THEN 'DATOS_PENDIENTES'
         WHEN c.porcentaje_calculado = 100 THEN 'BUENO'
         WHEN c.porcentaje_calculado > 0 THEN 'REGULAR'
         ELSE 'MALO'
       END AS estado_indicador,
       -- Evaluable si hay factores previstos y ninguno quedó pendiente de validación.
       IF(c.denominador > 0 AND c.factores_pendientes = 0, 1, 0) AS es_evaluable,
       IF(c.fin_periodo < c.fecha_corte, 1, 0) AS periodo_cerrado
FROM Calculo AS c;

CREATE OR REPLACE VIEW `{{PROJECT_ID}}.{{BI}}.v_Indicadores` AS
SELECT key_persona, sexo, estado_persona,
       key_ubicacion, pais, departamento, provincia, ciudad, distrito,
       edad, grupo_edad, en_rango_edad, periodo, fin_periodo,
       'SEMANAL' AS periodicidad, codigo_indicador, unidad_medida,
       numerador, denominador, porcentaje, estado_datos, estado_indicador,
       es_evaluable, periodo_cerrado, fecha_corte
FROM `{{PROJECT_ID}}.{{BI}}.v_IndicadoresSemanales`
UNION ALL
SELECT key_persona, sexo, estado_persona,
       key_ubicacion, pais, departamento, provincia, ciudad, distrito,
       edad, grupo_edad, en_rango_edad, periodo, fin_periodo,
       'MENSUAL' AS periodicidad, codigo_indicador, unidad_medida,
       numerador, denominador, porcentaje, estado_datos, estado_indicador,
       es_evaluable, periodo_cerrado, fecha_corte
FROM `{{PROJECT_ID}}.{{BI}}.v_IndicadorFCM`;

CREATE OR REPLACE VIEW `{{PROJECT_ID}}.{{BI}}.v_ResumenIndicadores` AS
WITH Resumen AS (
  SELECT periodo, fin_periodo, periodicidad, codigo_indicador,
         unidad_medida, periodo_cerrado,
         COUNT(*) AS participantes_con_periodo,
         SUM(IF(es_evaluable = 1, 1, 0)) AS participantes_evaluables,
         SUM(IF(estado_datos = 'PENDIENTE', 1, 0)) AS participantes_pendientes,
         SUM(IF(es_evaluable = 1, numerador, NULL)) AS numerador,
         SUM(IF(es_evaluable = 1, denominador, NULL)) AS denominador
  FROM `{{PROJECT_ID}}.{{BI}}.v_Indicadores`
  WHERE en_rango_edad = 1 AND pais = 'Perú'
  GROUP BY periodo, fin_periodo, periodicidad, codigo_indicador,
           unidad_medida, periodo_cerrado
)
SELECT r.periodo, r.fin_periodo, r.periodicidad, r.codigo_indicador,
       r.unidad_medida, r.periodo_cerrado, r.participantes_con_periodo,
       r.participantes_evaluables, r.participantes_pendientes,
       r.numerador, r.denominador,
       ROUND(SAFE_DIVIDE(100.0 * r.numerador, NULLIF(r.denominador, 0)), 2) AS porcentaje
FROM Resumen AS r;

CREATE OR REPLACE VIEW `{{PROJECT_ID}}.{{BI}}.v_ActividadPorTipo` AS
WITH Sesiones AS (
  SELECT p.key_persona, p.sexo, p.estado AS estado_persona,
         u.key_ubicacion, u.pais, u.departamento, u.provincia, u.ciudad, u.distrito,
         p.fecha_nacimiento,
         DATE_TRUNC(t.id_tiempo, ISOWEEK) AS periodo,
         dsf.id_seccion_fisica,
         dsf.tipo_seccion_fisica,
         SUM(f.duracion_minutos) AS minutos_realizados,
         MAX(f.fecha_corte) AS fecha_corte
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_SECCION_FISICA` AS f
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS p
    ON p.key_persona = f.key_persona
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS t
    ON t.key_tiempo = f.key_tiempo
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS u
    ON u.key_ubicacion = f.key_ubicacion
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_SECCION_FISICA` AS dsf
    ON dsf.key_seccion_fisica = f.key_seccion_fisica
  WHERE f.estado_registro = 'VALIDO'
  GROUP BY p.key_persona, p.sexo, p.estado,
           u.key_ubicacion, u.pais, u.departamento, u.provincia, u.ciudad, u.distrito,
           p.fecha_nacimiento, DATE_TRUNC(t.id_tiempo, ISOWEEK),
           dsf.id_seccion_fisica, dsf.tipo_seccion_fisica
),
Totales AS (
  SELECT key_persona, periodo, SUM(minutos_realizados) AS minutos_semana
  FROM Sesiones
  GROUP BY key_persona, periodo
),
Calculo AS (
  SELECT s.*,
         DATE_ADD(s.periodo, INTERVAL 6 DAY) AS fin_periodo,
         DATE_DIFF(
           IF(DATE_ADD(s.periodo, INTERVAL 6 DAY) < s.fecha_corte,
              DATE_ADD(s.periodo, INTERVAL 6 DAY),
              s.fecha_corte),
           s.fecha_nacimiento,
           YEAR
         ) AS edad,
         SAFE_DIVIDE(100.0 * s.minutos_realizados, t.minutos_semana) AS porcentaje_participacion
  FROM Sesiones AS s
  JOIN Totales AS t
    USING (key_persona, periodo)
)
SELECT c.key_persona, c.sexo, c.estado_persona,
       c.key_ubicacion, c.pais, c.departamento, c.provincia, c.ciudad, c.distrito,
       c.periodo, c.fin_periodo,
       EXTRACT(YEAR FROM c.periodo) AS anio,
       EXTRACT(ISOWEEK FROM c.periodo) AS semana,
       c.edad,
       CASE
         WHEN c.edad BETWEEN 30 AND 39 THEN '30-39'
         WHEN c.edad BETWEEN 40 AND 49 THEN '40-49'
         WHEN c.edad BETWEEN 50 AND 59 THEN '50-59'
         WHEN c.edad BETWEEN 60 AND 65 THEN '60-65'
         ELSE 'FUERA_RANGO'
       END AS grupo_edad,
       IF(c.edad BETWEEN 30 AND 65, 1, 0) AS en_rango_edad,
       c.id_seccion_fisica,
       c.tipo_seccion_fisica,
       c.minutos_realizados,
       ROUND(c.porcentaje_participacion, 2) AS porcentaje_participacion,
       IF(c.fin_periodo < c.fecha_corte, 1, 0) AS periodo_cerrado,
       c.fecha_corte
FROM Calculo AS c;
END;

-- SECCIÓN: VALIDACIÓN
BEGIN
-- =============================================================================
-- G1 | BIGQUERY 05. VALIDACIÓN DE LA CARGA (MODELO 1-A-1 CON EL OLTP)
-- Registra cada prueba en VALIDACIONES y falla el job si alguna tiene errores.
-- Las pruebas de dimensiones, hechos y FCM son independientes de la definición
-- de las vistas: no comparan una vista consigo misma.
-- =============================================================================

DECLARE run_id STRING DEFAULT '{{RUN_ID}}';
DECLARE total_errores INT64;

INSERT INTO `{{PROJECT_ID}}.{{MART}}.VALIDACIONES`
  (execution_id, prueba, errores, estado, detalle)
SELECT run_id, prueba, errores, IF(errores = 0, 'OK', 'ERROR'), detalle
FROM (
  -- Conteos 1-a-1 contra staging ---------------------------------------------
  SELECT 'Diferencia conteo FACT_SECCION_FISICA vs sesion_fisica' AS prueba,
         ABS(
           (SELECT COUNT(*) FROM `{{PROJECT_ID}}.{{MART}}.FACT_SECCION_FISICA`)
           - (SELECT COUNT(*) FROM `{{PROJECT_ID}}.{{STG}}.sesion_fisica`)
         ) AS errores,
         CAST(NULL AS STRING) AS detalle
  UNION ALL
  SELECT 'Diferencia conteo FACT_CONTROL_SOCIAL vs contacto_social',
         ABS(
           (SELECT COUNT(*) FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROL_SOCIAL`)
           - (SELECT COUNT(*) FROM `{{PROJECT_ID}}.{{STG}}.contacto_social`)
         ),
         CAST(NULL AS STRING)
  UNION ALL
  SELECT 'Diferencia conteo FACT_CONTROLES vs resultado_control',
         ABS(
           (SELECT COUNT(*) FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES`)
           - (SELECT COUNT(*) FROM `{{PROJECT_ID}}.{{STG}}.resultado_control`)
         ),
         CAST(NULL AS STRING)

  -- Duplicados de las claves de negocio --------------------------------------
  UNION ALL
  SELECT 'id_sesion duplicado en FACT_SECCION_FISICA',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM (
    SELECT id_sesion
    FROM `{{PROJECT_ID}}.{{MART}}.FACT_SECCION_FISICA`
    GROUP BY id_sesion
    HAVING COUNT(*) > 1
  )
  UNION ALL
  SELECT 'id_contacto duplicado en FACT_CONTROL_SOCIAL',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM (
    SELECT id_contacto
    FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROL_SOCIAL`
    GROUP BY id_contacto
    HAVING COUNT(*) > 1
  )
  UNION ALL
  SELECT 'id_resultado duplicado en FACT_CONTROLES',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM (
    SELECT id_resultado
    FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES`
    GROUP BY id_resultado
    HAVING COUNT(*) > 1
  )

  -- Huérfanos -----------------------------------------------------------------
  UNION ALL
  SELECT 'Huérfanos en FACT_SECCION_FISICA',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_SECCION_FISICA` AS f
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS p ON p.key_persona = f.key_persona
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS t ON t.key_tiempo = f.key_tiempo
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS u ON u.key_ubicacion = f.key_ubicacion
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_SECCION_FISICA` AS sf ON sf.key_seccion_fisica = f.key_seccion_fisica
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS m ON m.key_meta = f.key_meta
  WHERE p.key_persona IS NULL OR t.key_tiempo IS NULL OR u.key_ubicacion IS NULL
     OR sf.key_seccion_fisica IS NULL OR m.key_meta IS NULL
  UNION ALL
  SELECT 'Huérfanos en FACT_CONTROL_SOCIAL',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROL_SOCIAL` AS f
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS p ON p.key_persona = f.key_persona
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS t ON t.key_tiempo = f.key_tiempo
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS u ON u.key_ubicacion = f.key_ubicacion
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_CONTROL_SOCIAL` AS cs ON cs.key_control_social = f.key_control_social
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS m ON m.key_meta = f.key_meta
  WHERE p.key_persona IS NULL OR t.key_tiempo IS NULL OR u.key_ubicacion IS NULL
     OR cs.key_control_social IS NULL OR m.key_meta IS NULL
  UNION ALL
  SELECT 'Huérfanos en FACT_CONTROLES',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES` AS f
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS p ON p.key_persona = f.key_persona
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS t ON t.key_tiempo = f.key_tiempo
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS u ON u.key_ubicacion = f.key_ubicacion
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_CONTROL_CARDIOMETABOLICO` AS ccm ON ccm.key_control_cardiometabolico = f.key_control_cardiometabolico
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS m ON m.key_meta = f.key_meta
  WHERE p.key_persona IS NULL OR t.key_tiempo IS NULL OR u.key_ubicacion IS NULL
     OR ccm.key_control_cardiometabolico IS NULL OR m.key_meta IS NULL

  -- Integridad de dimensiones -------------------------------------------------
  UNION ALL
  SELECT 'DIM_META con id_meta duplicado',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM (
    SELECT id_meta
    FROM `{{PROJECT_ID}}.{{MART}}.DIM_META`
    GROUP BY id_meta
    HAVING COUNT(*) > 1
  )
  UNION ALL
  SELECT 'DIM_META sin exactamente una fila SIN_META',
         ABS(1 - COUNT(*)),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.DIM_META`
  WHERE id_meta = 'SIN_META'
  UNION ALL
  SELECT 'DIM_CONTROL_CARDIOMETABOLICO con id duplicado',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM (
    SELECT id_control_cardiometabolico
    FROM `{{PROJECT_ID}}.{{MART}}.DIM_CONTROL_CARDIOMETABOLICO`
    GROUP BY id_control_cardiometabolico
    HAVING COUNT(*) > 1
  )
  UNION ALL
  SELECT 'DIM_SECCION_FISICA con id duplicado',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM (
    SELECT id_seccion_fisica
    FROM `{{PROJECT_ID}}.{{MART}}.DIM_SECCION_FISICA`
    GROUP BY id_seccion_fisica
    HAVING COUNT(*) > 1
  )
  UNION ALL
  SELECT 'DIM_CONTROL_SOCIAL con id duplicado',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM (
    SELECT id_control_social
    FROM `{{PROJECT_ID}}.{{MART}}.DIM_CONTROL_SOCIAL`
    GROUP BY id_control_social
    HAVING COUNT(*) > 1
  )

  -- Catálogos del modelo 1-a-1 ------------------------------------------------
  UNION ALL
  SELECT 'DIM_SECCION_FISICA con cantidad distinta de 8',
         ABS(8 - COUNT(*)),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.DIM_SECCION_FISICA`
  UNION ALL
  SELECT 'DIM_SECCION_FISICA sin las 8 actividades esperadas',
         ABS(8 - COUNTIF(id_seccion_fisica IN (
           'CAMINATA PARQUE', 'CAMINATA CIUDAD', 'EJERCICIO EN CASA', 'GIMNASIO',
           'FÚTBOL', 'NATACIÓN', 'VÓLEY', 'OTRO'
         ))),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.DIM_SECCION_FISICA`
  UNION ALL
  SELECT 'DIM_SECCION_FISICA conserva valores legacy',
         COUNTIF(id_seccion_fisica IN ('CAMINATA', 'EJERCICIO', 'DEPORTE')),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.DIM_SECCION_FISICA`
  UNION ALL
  SELECT 'DIM_CONTROL_SOCIAL sin las 15 combinaciones esperadas',
         ABS(15 - COUNT(*)),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.DIM_CONTROL_SOCIAL`

  -- Integridad de los hechos --------------------------------------------------
  UNION ALL
  SELECT 'FACT_SECCION_FISICA con estado_registro inválido',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_SECCION_FISICA`
  WHERE estado_registro NOT IN ('VALIDO', 'ANULADO')
  UNION ALL
  SELECT 'FACT_CONTROL_SOCIAL con estado_registro inválido',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROL_SOCIAL`
  WHERE estado_registro NOT IN ('VALIDO', 'ANULADO')
  UNION ALL
  SELECT 'FACT_CONTROLES con estado_datos inválido',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES`
  WHERE estado_datos NOT IN ('DENTRO_META', 'FUERA_META', 'SIN_META', 'PENDIENTE_VALIDACION')
  UNION ALL
  SELECT 'FACT_CONTROLES DENTRO_META incoherente',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES`
  WHERE estado_datos = 'DENTRO_META' AND dentro_de_meta IS NOT TRUE
  UNION ALL
  SELECT 'FACT_CONTROLES FUERA_META incoherente',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES`
  WHERE estado_datos = 'FUERA_META' AND dentro_de_meta IS NOT FALSE
  UNION ALL
  SELECT 'FACT_CONTROLES SIN_META incoherente',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES` AS f
  JOIN `{{PROJECT_ID}}.{{STG}}.resultado_control` AS r
    ON r.resultado_id = f.id_resultado
  WHERE f.estado_datos = 'SIN_META'
    AND r.control_id IS NOT NULL
    AND r.dentro_de_meta IS NOT NULL
  UNION ALL
  SELECT 'FACT_CONTROLES PENDIENTE_VALIDACION con resultado validado',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES` AS f
  JOIN `{{PROJECT_ID}}.{{STG}}.resultado_control` AS r
    ON r.resultado_id = f.id_resultado
  WHERE f.estado_datos = 'PENDIENTE_VALIDACION' AND r.validado = TRUE
  UNION ALL
  SELECT 'FACT_CONTROLES evaluado con resultado no validado',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES` AS f
  JOIN `{{PROJECT_ID}}.{{STG}}.resultado_control` AS r
    ON r.resultado_id = f.id_resultado
  WHERE f.estado_datos IN ('DENTRO_META', 'FUERA_META') AND r.validado = FALSE

  -- Coherencia de indicadores -------------------------------------------------
  UNION ALL
  SELECT 'Indicador con porcentaje sin denominador',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{BI}}.v_Indicadores`
  WHERE (denominador IS NULL OR denominador = 0) AND porcentaje IS NOT NULL
  UNION ALL
  SELECT 'FCM evaluable con factores pendientes',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{BI}}.v_IndicadorFCM`
  WHERE es_evaluable = 1 AND factores_pendientes > 0
  UNION ALL
  SELECT 'FCM no evaluable con denominador y sin pendientes',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{BI}}.v_IndicadorFCM`
  WHERE es_evaluable = 0 AND denominador > 0 AND factores_pendientes = 0
  UNION ALL
  SELECT 'FCM numerador mayor que denominador',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{BI}}.v_IndicadorFCM`
  WHERE numerador > denominador
);

SET total_errores = (
  SELECT IFNULL(SUM(errores), 0)
  FROM `{{PROJECT_ID}}.{{MART}}.VALIDACIONES`
  WHERE execution_id = run_id
);

ASSERT total_errores = 0 AS 'Validaciones del Data Mart fallaron; revise mart.VALIDACIONES.';
END;

