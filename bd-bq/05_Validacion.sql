-- =============================================================================
-- G1 | BIGQUERY 05. VALIDACIÓN DE LA CARGA
-- Registra cada prueba en VALIDACIONES y falla el job si alguna tiene errores.
-- =============================================================================

DECLARE run_id STRING DEFAULT '{{RUN_ID}}';
DECLARE fecha_corte DATE DEFAULT CURRENT_DATE('America/Lima');
DECLARE total_errores INT64;

INSERT INTO `{{PROJECT_ID}}.{{MART}}.VALIDACIONES`
  (execution_id, prueba, errores, estado, detalle)
SELECT run_id, prueba, errores, IF(errores = 0, 'OK', 'ERROR'), detalle
FROM (
  SELECT 'Grano duplicado en hábitos' AS prueba,
         COUNT(*) AS errores,
         CAST(NULL AS STRING) AS detalle
  FROM (
    SELECT key_persona, periodo, key_tipo_seguimiento
    FROM `{{PROJECT_ID}}.{{MART}}.FACT_HABITOS_SEMANALES`
    GROUP BY key_persona, periodo, key_tipo_seguimiento
    HAVING COUNT(*) > 1
  )
  UNION ALL
  SELECT 'Grano duplicado en controles',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM (
    SELECT key_persona, periodo, key_tipo_seguimiento
    FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES`
    GROUP BY key_persona, periodo, key_tipo_seguimiento
    HAVING COUNT(*) > 1
  )
  UNION ALL
  SELECT 'M5 mayor que M6',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES`
  WHERE factores_dentro_meta > factores_previstos
  UNION ALL
  SELECT 'M5 incoherente con estado_datos',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES`
  WHERE factores_dentro_meta <> IF(estado_datos = 'DENTRO_META', 1, 0)
  UNION ALL
  SELECT 'Huérfanos en hábitos',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_HABITOS_SEMANALES` AS f
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS p ON p.key_persona = f.key_persona
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS t ON t.key_tiempo = f.key_tiempo
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS u ON u.key_ubicacion = f.key_ubicacion
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIPO_SEGUIMIENTO` AS s ON s.key_tipo_seguimiento = f.key_tipo_seguimiento
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS m ON m.key_meta = f.key_meta
  WHERE p.key_persona IS NULL OR t.key_tiempo IS NULL OR u.key_ubicacion IS NULL
     OR s.key_tipo_seguimiento IS NULL OR m.key_meta IS NULL
  UNION ALL
  SELECT 'Huérfanos en controles',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES` AS f
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_PERSONA` AS p ON p.key_persona = f.key_persona
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIEMPO` AS t ON t.key_tiempo = f.key_tiempo
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_UBICACION` AS u ON u.key_ubicacion = f.key_ubicacion
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_TIPO_SEGUIMIENTO` AS s ON s.key_tipo_seguimiento = f.key_tipo_seguimiento
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_META` AS m ON m.key_meta = f.key_meta
  LEFT JOIN `{{PROJECT_ID}}.{{MART}}.DIM_ORIGEN_RESULTADO` AS o ON o.key_origen_resultado = f.key_origen_resultado
  WHERE p.key_persona IS NULL OR t.key_tiempo IS NULL OR u.key_ubicacion IS NULL
     OR s.key_tipo_seguimiento IS NULL OR m.key_meta IS NULL OR o.key_origen_resultado IS NULL
  UNION ALL
  SELECT 'Semana sin los dos hábitos',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM (
    SELECT key_persona, periodo
    FROM `{{PROJECT_ID}}.{{MART}}.FACT_HABITOS_SEMANALES`
    GROUP BY key_persona, periodo
    HAVING COUNT(*) <> 2
  )
  UNION ALL
  SELECT 'Mes sin los cuatro factores',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM (
    SELECT key_persona, periodo
    FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES`
    GROUP BY key_persona, periodo
    HAVING COUNT(*) <> 4
  )
  UNION ALL
  SELECT 'Periodo futuro en hábitos',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_HABITOS_SEMANALES`
  WHERE periodo > fecha_corte
  UNION ALL
  SELECT 'Periodo futuro en controles',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{MART}}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES`
  WHERE periodo > fecha_corte
  UNION ALL
  SELECT 'Indicador con porcentaje sin denominador',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{BI}}.v_Indicadores`
  WHERE (denominador IS NULL OR denominador = 0) AND porcentaje IS NOT NULL
  UNION ALL
  SELECT 'FCM evaluable sin todos los factores',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{BI}}.v_IndicadorFCM`
  WHERE es_evaluable = 1 AND factores_evaluados <> denominador
);

SET total_errores = (
  SELECT IFNULL(SUM(errores), 0)
  FROM `{{PROJECT_ID}}.{{MART}}.VALIDACIONES`
  WHERE execution_id = run_id
);

ASSERT total_errores = 0 AS 'Validaciones del Data Mart fallaron; revise mart.VALIDACIONES.';
