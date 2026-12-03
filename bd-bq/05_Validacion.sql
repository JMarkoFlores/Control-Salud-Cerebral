-- =============================================================================
-- G1 | BIGQUERY 05. VALIDACIÓN DE LA CARGA (MODELO 1-A-1 CON EL OLTP)
-- Registra cada prueba en VALIDACIONES y falla el job si alguna tiene errores.
-- =============================================================================

DECLARE run_id STRING DEFAULT '{{RUN_ID}}';
DECLARE total_errores INT64;

INSERT INTO `{{PROJECT_ID}}.{{MART}}.VALIDACIONES`
  (execution_id, prueba, errores, estado, detalle)
SELECT run_id, prueba, errores, IF(errores = 0, 'OK', 'ERROR'), detalle
FROM (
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
  UNION ALL
  SELECT 'M5 mayor que M6 en v_ControlesDetalle',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{BI}}.v_ControlesDetalle`
  WHERE factores_dentro_meta > factores_previstos
  UNION ALL
  SELECT 'M5 incoherente con estado_datos en v_ControlesDetalle',
         COUNT(*),
         CAST(NULL AS STRING)
  FROM `{{PROJECT_ID}}.{{BI}}.v_ControlesDetalle`
  WHERE factores_dentro_meta <> IF(estado_datos = 'DENTRO_META', 1, 0)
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
