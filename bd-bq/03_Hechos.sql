-- =============================================================================
-- G1 | BIGQUERY 03. CARGA DE HECHOS
-- Reemplazo atómico de los dos hechos. Las dimensiones deben estar cargadas.
-- =============================================================================

DECLARE fecha_corte DATE DEFAULT CURRENT_DATE('America/Lima');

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

CREATE TEMP TABLE admins AS
SELECT DISTINCT persona_titular_id
FROM `{{PROJECT_ID}}.{{STG}}.cuenta_rol`
WHERE rol = 'ADMIN';

CREATE TEMP TABLE personas_etl AS
SELECT p.persona_id AS id_persona,
       dp.key_persona,
       du.key_ubicacion,
       i.inicio_seguimiento,
       fecha_corte,
       IF(dp.grupo_edad <> 'FUERA_RANGO' AND a.persona_titular_id IS NULL, 1, 0) AS en_rango
FROM `{{PROJECT_ID}}.{{STG}}.persona` AS p
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS dp
  ON dp.id_persona = p.persona_id
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS du
  ON du.id_ubicacion = p.ubicacion_id
JOIN inicio AS i
  ON i.persona_id = p.persona_id
LEFT JOIN admins AS a
  ON a.persona_titular_id = p.persona_id
WHERE i.inicio_seguimiento <= fecha_corte;

-- H1. HABITOS SEMANALES -------------------------------------------------------
CREATE TEMP TABLE habitos_diarios AS
SELECT persona_id, DATE(fecha_hora) AS fecha, 'ACTIVIDAD_FISICA' AS habito,
       SUM(CAST(duracion_minutos AS INT64)) AS cantidad
FROM `{{PROJECT_ID}}.{{STG}}.sesion_fisica`
WHERE estado = 'VALIDO'
GROUP BY persona_id, DATE(fecha_hora)
UNION ALL
SELECT persona_id, DATE(fecha_hora), 'CONTACTO_SOCIAL', 1
FROM `{{PROJECT_ID}}.{{STG}}.contacto_social`
WHERE estado = 'VALIDO'
GROUP BY persona_id, DATE(fecha_hora);

CREATE OR REPLACE TABLE `{{PROJECT_ID}}.{{MART}}.FACT_HABITOS_SEMANALES`
PARTITION BY DATE_TRUNC(periodo, MONTH)
CLUSTER BY key_persona, key_tipo_seguimiento
AS
WITH habitos AS (
  SELECT p.id_persona, p.key_persona, p.key_ubicacion,
         semana.key_tiempo,
         DATE_TRUNC(dia.id_tiempo, ISOWEEK) AS inicio_semana,
         s.key_tipo_seguimiento,
         s.id_tipo_seguimiento AS habito,
         p.fecha_corte,
         IFNULL(a.cantidad, 0) AS cantidad,
         CASE
           WHEN a.cantidad IS NOT NULL AND c.estado_confirmacion = 'CONFIRMADO_SIN_ACTIVIDAD' THEN 1
           WHEN a.cantidad IS NOT NULL THEN 0
           WHEN c.estado_confirmacion = 'CONFIRMADO_SIN_ACTIVIDAD' THEN 0
           ELSE 1
         END AS falta_confirmar
  FROM personas_etl AS p
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS dia
    ON dia.id_tiempo BETWEEN p.inicio_seguimiento AND p.fecha_corte
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS semana
    ON semana.id_tiempo = DATE_TRUNC(dia.id_tiempo, ISOWEEK)
  CROSS JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIPO_SEGUIMIENTO` AS s
  LEFT JOIN habitos_diarios AS a
    ON a.persona_id = p.id_persona
   AND a.fecha = dia.id_tiempo
   AND a.habito = s.id_tipo_seguimiento
  LEFT JOIN `{{PROJECT_ID}}.{{STG}}.confirmacion_diaria` AS c
    ON c.persona_id = p.id_persona
   AND c.fecha = dia.id_tiempo
   AND c.habito = s.id_tipo_seguimiento
  WHERE s.periodicidad = 'SEMANAL'
    AND p.en_rango = 1
),
agrupados AS (
  SELECT id_persona, key_persona, key_ubicacion, key_tiempo, inicio_semana,
         key_tipo_seguimiento, habito, fecha_corte,
         SUM(cantidad) AS realizado,
         SUM(falta_confirmar) AS pendientes
  FROM habitos
  GROUP BY id_persona, key_persona, key_ubicacion, key_tiempo, inicio_semana,
           key_tipo_seguimiento, habito, fecha_corte
)
SELECT h.key_persona, h.key_tiempo, h.key_ubicacion, h.key_tipo_seguimiento,
       dm.key_meta,
       CASE WHEN h.habito = 'ACTIVIDAD_FISICA' AND (h.realizado > 0 OR h.pendientes = 0)
            THEN h.realizado END AS minutos_realizados,
       CASE WHEN h.habito = 'ACTIVIDAD_FISICA' THEN m.valor_meta END AS meta_minutos_semanal,
       CASE WHEN h.habito = 'CONTACTO_SOCIAL' AND (h.realizado > 0 OR h.pendientes = 0)
            THEN CAST(h.realizado AS INT64) END AS dias_con_contacto,
       CASE WHEN h.habito = 'CONTACTO_SOCIAL' THEN m.valor_meta END AS meta_dias_semanal,
       CASE
         WHEN m.meta_id IS NULL THEN 'SIN_META'
         WHEN h.pendientes > 0 THEN 'PENDIENTE'
         WHEN DATE_ADD(h.inicio_semana, INTERVAL 6 DAY) >= h.fecha_corte THEN 'EN_CURSO'
         ELSE 'CONFIRMADO'
       END AS estado_datos,
       h.inicio_semana AS periodo,
       h.fecha_corte
FROM agrupados AS h
LEFT JOIN `{{PROJECT_ID}}.{{STG}}.meta_semanal` AS m
  ON m.persona_id = h.id_persona
 AND m.habito = h.habito
 AND m.inicio_semana = h.inicio_semana
 AND m.vigente
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS dm
  ON dm.id_meta = IF(m.meta_id IS NULL, 'SIN_META', CONCAT('SEM:', CAST(m.meta_id AS STRING)));

-- H2. CONTROLES CARDIOMETABOLICOS MENSUALES ----------------------------------
CREATE TEMP TABLE resultados_rank AS
SELECT r.*,
       CONCAT(UPPER(r.origen), '|', IF(r.validado, '1', '0'), '|', IF(r.es_referencia, '1', '0')) AS id_origen_resultado,
       ROW_NUMBER() OVER (
         PARTITION BY r.control_id, r.persona_id, r.tipo_control, c.mes_periodo
         ORDER BY r.es_referencia DESC, r.fecha_medicion DESC, r.resultado_id DESC
       ) AS rn
FROM `{{PROJECT_ID}}.{{STG}}.resultado_control` AS r
JOIN `{{PROJECT_ID}}.{{STG}}.control_programado` AS c
  ON c.control_id = r.control_id
WHERE r.fecha_medicion >= CAST(c.mes_periodo AS DATETIME)
  AND r.fecha_medicion < DATETIME_ADD(CAST(c.mes_periodo AS DATETIME), INTERVAL 1 MONTH)
  AND r.fecha_medicion < DATETIME_ADD(CAST(fecha_corte AS DATETIME), INTERVAL 1 DAY);

CREATE TEMP TABLE controles_programados AS
SELECT c.*,
       CASE c.tipo_control
         WHEN 'Presión arterial' THEN 'PRESION_ARTERIAL'
         WHEN 'Glucosa' THEN 'GLUCOSA'
         WHEN 'Colesterol LDL' THEN 'COLESTEROL_LDL'
         WHEN 'IMC' THEN 'IMC'
       END AS id_tipo_seguimiento,
       IF(c.vigente AND TRIM(c.criterio_meta_texto) <> '', 1, 0) AS tiene_meta_prevista,
       CASE
         WHEN c.tipo_control = 'Presión arterial' THEN
           IF(c.valor_meta_max IS NOT NULL AND c.valor_meta_max_diast IS NOT NULL, 1, 0)
         WHEN (c.valor_meta_min IS NOT NULL OR c.valor_meta_max IS NOT NULL)
          AND (c.valor_meta_min IS NULL OR c.valor_meta_max IS NULL OR c.valor_meta_min <= c.valor_meta_max)
           THEN 1
         ELSE 0
       END AS meta_evaluable
FROM `{{PROJECT_ID}}.{{STG}}.control_programado` AS c;

CREATE OR REPLACE TABLE `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES`
PARTITION BY DATE_TRUNC(periodo, MONTH)
CLUSTER BY key_persona, key_tipo_seguimiento
AS
WITH base AS (
  SELECT p.key_persona, t.key_tiempo, p.key_ubicacion,
         s.key_tipo_seguimiento, p.fecha_corte,
         c.control_id,
         c.id_tipo_seguimiento AS control_tipo_id,
         c.vigente,
         c.tiene_meta_prevista,
         c.meta_evaluable,
         c.unidad AS unidad_meta,
         c.valor_meta_min, c.valor_meta_max, c.valor_meta_max_diast,
         r.id_origen_resultado, r.validado, r.es_referencia, r.dentro_de_meta,
         r.unidad AS unidad_resultado,
         r.valor_numerico, r.valor_sistolica, r.valor_diastolica,
         t.id_tiempo AS periodo
  FROM personas_etl AS p
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS t
    ON EXTRACT(DAY FROM t.id_tiempo) = 1
   AND t.id_tiempo <= p.fecha_corte
   AND LAST_DAY(t.id_tiempo) >= p.inicio_seguimiento
  CROSS JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIPO_SEGUIMIENTO` AS s
  LEFT JOIN controles_programados AS c
    ON c.persona_id = p.id_persona
   AND c.mes_periodo = t.id_tiempo
   AND c.id_tipo_seguimiento = s.id_tipo_seguimiento
  LEFT JOIN resultados_rank AS r
    ON r.control_id = c.control_id
   AND r.rn = 1
  WHERE s.periodicidad = 'MENSUAL'
    AND p.en_rango = 1
),
comparacion AS (
  SELECT b.*,
         CASE
           WHEN b.meta_evaluable = 1 AND b.control_tipo_id = 'PRESION_ARTERIAL' THEN
             CASE WHEN b.valor_sistolica BETWEEN IFNULL(b.valor_meta_min, 90) AND IFNULL(b.valor_meta_max, 120)
                   AND b.valor_diastolica BETWEEN 60 AND IFNULL(b.valor_meta_max_diast, 80)
                   AND b.valor_sistolica > b.valor_diastolica
                  THEN 1 ELSE 0 END
           WHEN b.meta_evaluable = 1 THEN
             CASE WHEN b.valor_numerico >= IFNULL(b.valor_meta_min, CASE b.control_tipo_id
                                                                     WHEN 'GLUCOSA' THEN 70
                                                                     WHEN 'COLESTEROL_LDL' THEN 10
                                                                     WHEN 'IMC' THEN 18.5
                                                                   END)
                   AND (b.valor_meta_max IS NULL OR b.valor_numerico <= b.valor_meta_max)
                  THEN 1 ELSE 0 END
         END AS dentro_calculado
  FROM base AS b
),
evaluacion AS (
  SELECT c.*,
         CASE
           WHEN c.tiene_meta_prevista = 1
            AND c.meta_evaluable = 1
            AND c.validado
            AND c.es_referencia
            AND c.unidad_resultado = c.unidad_meta
            AND c.dentro_de_meta IS NOT NULL
            AND IF(c.dentro_de_meta, 1, 0) = c.dentro_calculado
             THEN 1 ELSE 0
         END AS evaluable
  FROM comparacion AS c
)
SELECT e.key_persona, e.key_tiempo, e.key_ubicacion, e.key_tipo_seguimiento,
       o.key_origen_resultado, dm.key_meta,
       IF(e.evaluable = 1 AND e.dentro_de_meta, 1, 0) AS factores_dentro_meta,
       IFNULL(e.tiene_meta_prevista, 0) AS factores_previstos,
       CASE
         WHEN e.control_id IS NULL THEN 'NO_PROGRAMADO'
         WHEN NOT e.vigente THEN 'NO_VIGENTE'
         WHEN e.tiene_meta_prevista = 0 THEN 'SIN_META'
         WHEN e.meta_evaluable = 0 THEN 'META_INCOMPLETA'
         WHEN e.evaluable = 0 THEN 'PENDIENTE'
         WHEN e.dentro_de_meta THEN 'DENTRO_META'
         ELSE 'FUERA_META'
       END AS estado_datos,
       e.periodo,
       e.fecha_corte
FROM evaluacion AS e
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_ORIGEN_RESULTADO` AS o
  ON o.id_origen_resultado = IFNULL(e.id_origen_resultado, 'SIN_RESULTADO')
JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS dm
  ON dm.id_meta = IF(e.control_id IS NULL, 'SIN_META', CONCAT('CTRL:', CAST(e.control_id AS STRING)));
