-- =============================================================================
-- G1 | BIGQUERY 04. VISTAS DE INDICADORES
-- Se conservan los nombres y columnas que consume dashboard-bi.
-- =============================================================================

CREATE OR REPLACE VIEW `{{PROJECT_ID}}.{{BI}}.v_IndicadoresSemanales` AS
WITH Datos AS (
  SELECT p.key_persona, p.sexo, p.estado AS estado_persona,
         p.fecha_nacimiento,
         u.key_ubicacion, u.pais, u.departamento, u.provincia, u.ciudad, u.distrito,
         t.id_tiempo AS periodo,
         DATE_ADD(t.id_tiempo, INTERVAL 6 DAY) AS fin_periodo,
         t.anio, t.semana,
         CASE
           WHEN DATE_ADD(t.id_tiempo, INTERVAL 6 DAY) < f.fecha_corte
             THEN DATE_ADD(t.id_tiempo, INTERVAL 6 DAY)
           ELSE f.fecha_corte
         END AS fecha_edad,
         IF(s.id_tipo_seguimiento = 'ACTIVIDAD_FISICA', 'CAF', 'CCS') AS codigo_indicador,
         s.tipo_seguimiento, s.unidad_medida,
         m.id_meta, m.version_meta, m.origen_meta,
         f.minutos_realizados, f.meta_minutos_semanal,
         f.dias_con_contacto, f.meta_dias_semanal,
         IFNULL(f.minutos_realizados, f.dias_con_contacto) AS numerador,
         IFNULL(f.meta_minutos_semanal, f.meta_dias_semanal) AS denominador,
         f.estado_datos, f.fecha_corte
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_HABITOS_SEMANALES` AS f
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS p
    ON p.key_persona = f.key_persona
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS t
    ON t.key_tiempo = f.key_tiempo
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS u
    ON u.key_ubicacion = f.key_ubicacion
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIPO_SEGUIMIENTO` AS s
    ON s.key_tipo_seguimiento = f.key_tipo_seguimiento
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS m
    ON m.key_meta = f.key_meta
),
Calculos AS (
  SELECT d.*,
         DATE_DIFF(d.fecha_edad, d.fecha_nacimiento, YEAR) AS edad,
         IF(d.estado_datos IN ('CONFIRMADO', 'EN_CURSO'),
            SAFE_DIVIDE(100.0 * d.numerador, NULLIF(d.denominador, 0)),
            NULL) AS porcentaje_calculado
  FROM Datos AS d
)
SELECT c.key_persona, c.sexo, c.estado_persona,
       c.key_ubicacion, c.pais, c.departamento, c.provincia, c.ciudad, c.distrito,
       c.periodo, c.fin_periodo, c.anio, c.semana, c.edad,
       CASE
         WHEN c.edad BETWEEN 30 AND 39 THEN '30-39'
         WHEN c.edad BETWEEN 40 AND 49 THEN '40-49'
         WHEN c.edad BETWEEN 50 AND 59 THEN '50-59'
         WHEN c.edad BETWEEN 60 AND 65 THEN '60-65'
         ELSE 'FUERA_RANGO'
       END AS grupo_edad,
       IF(c.edad BETWEEN 30 AND 65, 1, 0) AS en_rango_edad,
       c.codigo_indicador, c.tipo_seguimiento, c.unidad_medida,
       c.id_meta, c.version_meta, c.origen_meta,
       c.minutos_realizados, c.meta_minutos_semanal, c.dias_con_contacto, c.meta_dias_semanal,
       c.numerador, c.denominador,
       ROUND(c.porcentaje_calculado, 2) AS porcentaje,
       c.estado_datos,
       CASE
         WHEN c.denominador IS NULL THEN 'SIN_META'
         WHEN c.porcentaje_calculado IS NULL THEN 'DATOS_PENDIENTES'
         WHEN c.codigo_indicador = 'CAF' THEN
           CASE
             WHEN c.porcentaje_calculado >= 100 THEN 'OPTIMO'
             WHEN c.porcentaje_calculado >= 70 THEN 'BUENO'
             WHEN c.porcentaje_calculado >= 50 THEN 'REGULAR'
             ELSE 'MALO'
           END
         WHEN c.porcentaje_calculado >= 100 THEN 'BUENO'
         WHEN c.porcentaje_calculado > 0 THEN 'REGULAR'
         ELSE 'MALO'
       END AS estado_indicador,
       IF(c.porcentaje_calculado IS NOT NULL, 1, 0) AS es_evaluable,
       IF(c.fin_periodo < c.fecha_corte, 1, 0) AS periodo_cerrado,
       c.fecha_corte
FROM Calculos AS c;

CREATE OR REPLACE VIEW `{{PROJECT_ID}}.{{BI}}.v_ControlesDetalle` AS
WITH Datos AS (
  SELECT p.key_persona, p.sexo, p.estado AS estado_persona,
         p.fecha_nacimiento,
         u.key_ubicacion, u.pais, u.departamento, u.provincia, u.ciudad, u.distrito,
         t.id_tiempo AS periodo,
         LAST_DAY(t.id_tiempo) AS fin_periodo,
         t.anio, t.trimestre, t.mes,
         CASE
           WHEN LAST_DAY(t.id_tiempo) < f.fecha_corte THEN LAST_DAY(t.id_tiempo)
           ELSE f.fecha_corte
         END AS fecha_edad,
         s.id_tipo_seguimiento, s.tipo_control,
         o.origen_resultado, o.estado_validacion, o.resultado_referencia,
         m.id_meta, m.criterio_meta, m.unidad,
         f.factores_dentro_meta, f.factores_previstos, f.estado_datos, f.fecha_corte
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES` AS f
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS p
    ON p.key_persona = f.key_persona
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS t
    ON t.key_tiempo = f.key_tiempo
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS u
    ON u.key_ubicacion = f.key_ubicacion
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIPO_SEGUIMIENTO` AS s
    ON s.key_tipo_seguimiento = f.key_tipo_seguimiento
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_ORIGEN_RESULTADO` AS o
    ON o.key_origen_resultado = f.key_origen_resultado
  JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS m
    ON m.key_meta = f.key_meta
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
         SUM(IF(estado_datos IN ('PENDIENTE', 'META_INCOMPLETA'), 1, 0)) AS factores_pendientes,
         SUM(IF(estado_datos IN ('SIN_META', 'NO_VIGENTE', 'NO_PROGRAMADO'), 1, 0)) AS factores_sin_seguimiento,
         SUM(IF(estado_datos = 'NO_PROGRAMADO', 1, 0)) AS factores_no_programados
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
         WHEN c.denominador = 0 THEN
           CASE WHEN c.factores_no_programados = 4 THEN 'NO_PROGRAMADO' ELSE 'SIN_META' END
         WHEN c.factores_pendientes > 0 THEN 'PENDIENTE'
         ELSE 'CONFIRMADO'
       END AS estado_datos,
       CASE
         WHEN c.denominador = 0 THEN
           CASE WHEN c.factores_no_programados = 4 THEN 'NO_PROGRAMADO' ELSE 'SIN_META' END
         WHEN c.factores_pendientes > 0 OR c.factores_evaluados = 0 THEN 'DATOS_PENDIENTES'
         WHEN c.porcentaje_calculado = 100 THEN 'BUENO'
         WHEN c.porcentaje_calculado > 0 THEN 'REGULAR'
         ELSE 'MALO'
       END AS estado_indicador,
       IF(c.denominador > 0 AND c.factores_evaluados = c.denominador, 1, 0) AS es_evaluable,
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
