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
