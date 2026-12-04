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
