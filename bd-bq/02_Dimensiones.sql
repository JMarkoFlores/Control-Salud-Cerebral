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

  UNION DISTINCT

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
