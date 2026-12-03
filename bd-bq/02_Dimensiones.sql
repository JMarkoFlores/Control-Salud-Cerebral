-- =============================================================================
-- G1 | BIGQUERY 02. CARGA DE DIMENSIONES (MERGE)
-- Se ejecuta después de cargar mart_stg desde etl-extract.
-- =============================================================================

DECLARE fecha_corte DATE DEFAULT CURRENT_DATE('America/Lima');
DECLARE desde DATE;

-- D1. PERSONA -----------------------------------------------------------------
-- Las personas nuevas reciben una KEY secuencial estable. Las existentes la conservan.
CREATE TEMP TABLE nuevas_personas AS
SELECT s.*,
       (SELECT IFNULL(MAX(key_persona), 0) FROM `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA`)
       + ROW_NUMBER() OVER (ORDER BY s.id_persona) AS key_persona
FROM (
  SELECT p.persona_id AS id_persona,
         IF(p.activo, 'ACTIVO', 'INACTIVO') AS estado,
         CASE
           WHEN DATE_DIFF(fecha_corte, p.fecha_nacimiento, YEAR) BETWEEN 30 AND 39 THEN '30-39'
           WHEN DATE_DIFF(fecha_corte, p.fecha_nacimiento, YEAR) BETWEEN 40 AND 49 THEN '40-49'
           WHEN DATE_DIFF(fecha_corte, p.fecha_nacimiento, YEAR) BETWEEN 50 AND 59 THEN '50-59'
           WHEN DATE_DIFF(fecha_corte, p.fecha_nacimiento, YEAR) BETWEEN 60 AND 65 THEN '60-65'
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
           WHEN DATE_DIFF(fecha_corte, p.fecha_nacimiento, YEAR) BETWEEN 30 AND 39 THEN '30-39'
           WHEN DATE_DIFF(fecha_corte, p.fecha_nacimiento, YEAR) BETWEEN 40 AND 49 THEN '40-49'
           WHEN DATE_DIFF(fecha_corte, p.fecha_nacimiento, YEAR) BETWEEN 50 AND 59 THEN '50-59'
           WHEN DATE_DIFF(fecha_corte, p.fecha_nacimiento, YEAR) BETWEEN 60 AND 65 THEN '60-65'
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

-- D2. TIEMPO ------------------------------------------------------------------
CREATE TEMP TABLE inicio AS
SELECT persona_id, MIN(fecha) AS inicio_seguimiento
FROM (
  SELECT persona_id, DATE(fecha_alta) AS fecha FROM `{{PROJECT_ID}}.{{STG}}.persona`
  UNION ALL SELECT persona_id, inicio_semana FROM `{{PROJECT_ID}}.{{STG}}.meta_semanal`
  UNION ALL SELECT persona_id, DATE(fecha_hora) FROM `{{PROJECT_ID}}.{{STG}}.sesion_fisica`
  UNION ALL SELECT persona_id, DATE(fecha_hora) FROM `{{PROJECT_ID}}.{{STG}}.contacto_social`
  UNION ALL SELECT persona_id, fecha FROM `{{PROJECT_ID}}.{{STG}}.confirmacion_diaria`
  UNION ALL SELECT persona_id, mes_periodo FROM `{{PROJECT_ID}}.{{STG}}.control_programado`
  UNION ALL SELECT persona_id, DATE(fecha_medicion) FROM `{{PROJECT_ID}}.{{STG}}.resultado_control`
)
GROUP BY persona_id;

SET desde = (
  SELECT DATE_TRUNC(IFNULL(MIN(inicio_seguimiento), fecha_corte), MONTH)
  FROM inicio
  WHERE inicio_seguimiento <= fecha_corte
);
SET desde = DATE_TRUNC(IFNULL(desde, fecha_corte), ISOWEEK);

CREATE TEMP TABLE calendario AS
SELECT fecha
FROM UNNEST(GENERATE_DATE_ARRAY(desde, fecha_corte)) AS fecha;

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

-- D3. UBICACION ---------------------------------------------------------------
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

-- D4. TIPO_SEGUIMIENTO --------------------------------------------------------
MERGE `{{PROJECT_ID}}.{{MART}}.DIM_TIPO_SEGUIMIENTO` AS T
USING (
  SELECT * FROM UNNEST([
    STRUCT('ACTIVIDAD_FISICA' AS id_tipo_seguimiento, 'SEMANAL' AS periodicidad, 'Actividad física' AS tipo_seguimiento, CAST(NULL AS STRING) AS tipo_control, 'MINUTOS' AS unidad_medida),
    STRUCT('CONTACTO_SOCIAL', 'SEMANAL', 'Contacto social', CAST(NULL AS STRING), 'DIAS'),
    STRUCT('PRESION_ARTERIAL', 'MENSUAL', 'Control cardiometabólico', 'Presión arterial', 'FACTORES'),
    STRUCT('GLUCOSA', 'MENSUAL', 'Control cardiometabólico', 'Glucosa', 'FACTORES'),
    STRUCT('COLESTEROL_LDL', 'MENSUAL', 'Control cardiometabólico', 'Colesterol LDL', 'FACTORES'),
    STRUCT('IMC', 'MENSUAL', 'Control cardiometabólico', 'IMC', 'FACTORES')
  ])
) AS S
ON T.id_tipo_seguimiento = S.id_tipo_seguimiento
WHEN MATCHED THEN
  UPDATE SET
    periodicidad = S.periodicidad, tipo_seguimiento = S.tipo_seguimiento,
    tipo_control = S.tipo_control, unidad_medida = S.unidad_medida
WHEN NOT MATCHED THEN
  INSERT (key_tipo_seguimiento, periodicidad, tipo_seguimiento, tipo_control, unidad_medida, id_tipo_seguimiento)
  VALUES (S.id_tipo_seguimiento, S.periodicidad, S.tipo_seguimiento, S.tipo_control, S.unidad_medida, S.id_tipo_seguimiento);

-- D5. ORIGEN_RESULTADO --------------------------------------------------------
MERGE `{{PROJECT_ID}}.{{MART}}.DIM_ORIGEN_RESULTADO` AS T
USING (
  SELECT DISTINCT
         CONCAT(UPPER(r.origen), '|', IF(r.validado, '1', '0'), '|', IF(r.es_referencia, '1', '0')) AS id_origen_resultado,
         CASE UPPER(r.origen)
           WHEN 'AUTORREPORTE' THEN 'Autorreporte'
           WHEN 'DISPOSITIVO' THEN 'Dispositivo'
           WHEN 'LABORATORIO' THEN 'Laboratorio'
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
           ELSE 'Otro'
         END AS origen_resultado,
         IF(r.validado, 'VALIDADO', 'PENDIENTE') AS estado_validacion,
         r.es_referencia AS resultado_referencia
  FROM `{{PROJECT_ID}}.{{STG}}.resultado_control` AS r
  UNION ALL
  SELECT 'SIN_RESULTADO', 'Sin resultado', 'NO_APLICA', CAST(NULL AS BOOL)
) AS S
ON T.id_origen_resultado = S.id_origen_resultado
WHEN MATCHED THEN
  UPDATE SET
    origen_resultado = S.origen_resultado,
    estado_validacion = S.estado_validacion,
    resultado_referencia = S.resultado_referencia
WHEN NOT MATCHED THEN
  INSERT (key_origen_resultado, origen_resultado, estado_validacion, resultado_referencia, id_origen_resultado)
  VALUES (S.id_origen_resultado, S.origen_resultado, S.estado_validacion, S.resultado_referencia, S.id_origen_resultado);

-- D6. META --------------------------------------------------------------------
MERGE `{{PROJECT_ID}}.{{MART}}.DIM_META` AS T
USING (
  SELECT CONCAT('SEM:', CAST(m.meta_id AS STRING)) AS id_meta,
         'SEMANAL' AS tipo_meta,
         'Alcanzar meta personal semanal' AS criterio_meta,
         m.unidad,
         m.origen_meta,
         m.version_meta,
         m.vigente AS vigencia
  FROM `{{PROJECT_ID}}.{{STG}}.meta_semanal` AS m
  UNION ALL
  SELECT CONCAT('CTRL:', CAST(c.control_id AS STRING)),
         'CARDIOMETABOLICA',
         c.criterio_meta_texto,
         c.unidad,
         'NO_REGISTRADO',
         CAST(NULL AS INT64),
         c.vigente
  FROM `{{PROJECT_ID}}.{{STG}}.control_programado` AS c
  UNION ALL
  SELECT 'SIN_META', 'SIN_META', CAST(NULL AS STRING), CAST(NULL AS STRING),
         CAST(NULL AS STRING), CAST(NULL AS INT64), CAST(NULL AS BOOL)
) AS S
ON T.id_meta = S.id_meta
WHEN MATCHED THEN
  UPDATE SET
    tipo_meta = S.tipo_meta, criterio_meta = S.criterio_meta, unidad = S.unidad,
    origen_meta = S.origen_meta, version_meta = S.version_meta, vigencia = S.vigencia
WHEN NOT MATCHED THEN
  INSERT (key_meta, tipo_meta, criterio_meta, unidad, origen_meta, version_meta, vigencia, id_meta)
  VALUES (S.id_meta, S.tipo_meta, S.criterio_meta, S.unidad, S.origen_meta, S.version_meta, S.vigencia, S.id_meta);
