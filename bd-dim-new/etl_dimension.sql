-- G1 | PASO 02, 03 Y 04 (NUEVO). ETL PARA EL MODELO 1-A-1 CON EL OLTP
-- Ejecutar dentro de la base transaccional: prevencion_cognitiva_oltp.
-- Sólo realiza SELECT sobre el OLTP; inserta/actualiza en prevencion_cognitiva_mart.
-- Dimensiones (7):
--   - DIM_PERSONA
--   - DIM_TIEMPO
--   - DIM_UBICACION
--   - DIM_SECCION_FISICA (sin campo origen; en la app siempre es Autorreporte)
--   - DIM_CONTROL_SOCIAL
--   - DIM_CONTROL_CARDIOMETABOLICO (centraliza factor + origen_resultado + estado_validacion)
--   - DIM_META (sin version_meta ni filas repetidas)
-- Tablas de hechos (3) — misma cantidad de filas que el OLTP:
--   - FACT_SECCION_FISICA                        <-> sesion_fisica
--   - FACT_CONTROL_SOCIAL                        <-> contacto_social
--   - FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES <-> resultado_control

USE [prevencion_cognitiva_oltp];
GO

-- Limpiar vistas obsoletas de versiones anteriores si existieran.
DROP VIEW IF EXISTS [dbo].[v_HechoHabitosSemanales];
DROP VIEW IF EXISTS [dbo].[v_DatosDimTipoSeguimiento];
DROP VIEW IF EXISTS [dbo].[v_DatosDimOrigenResultado];
GO

-- ============================================================================
-- PASO 02. PREPARACIÓN DE VISTAS DE DIMENSIONES Y HECHOS EN EL OLTP
-- ============================================================================

-- D1. Persona: estado descriptivo y PK de origen.
CREATE OR ALTER VIEW [dbo].[v_DatosDimPersona]
AS
SELECT p.persona_id AS id_persona,
       CONVERT(NVARCHAR(201), TRIM(CONCAT(p.nombres, N' ', p.apellidos))) AS nombres,
       p.fecha_nacimiento,
       p.sexo,
       p.fecha_alta,
       CASE WHEN p.activo = 1 THEN N'ACTIVO' ELSE N'INACTIVO' END AS estado,
       p.ubicacion_id AS id_ubicacion
FROM [dbo].[persona] AS p;
GO

-- D3. Ubicación: niveles geográficos completos desde ubicacion.
CREATE OR ALTER VIEW [dbo].[v_DatosDimUbicacion]
AS
SELECT u.ubicacion_id AS id_ubicacion,
       u.pais,
       u.departamento,
       u.provincia,
       u.ciudad,
       u.distrito
FROM [dbo].[ubicacion] AS u;
GO

-- D4. DIM_SECCION_FISICA: catálogo descriptivo proveniente de sesion_fisica.
-- Sin columna origen (en la aplicación siempre es Autorreporte).
CREATE OR ALTER VIEW [dbo].[v_DatosDimSeccionFisica]
AS
SELECT CONVERT(NVARCHAR(40), UPPER(t.tipo_seccion_fisica) COLLATE DATABASE_DEFAULT) AS id_seccion_fisica,
       N'SEMANAL' AS periodicidad,
       t.tipo_seccion_fisica,
       N'MINUTOS' AS unidad_medida
FROM (VALUES
    (N'Caminata parque'),
    (N'Caminata ciudad'),
    (N'Ejercicio en casa'),
    (N'Gimnasio'),
    (N'Fútbol'),
    (N'Natación'),
    (N'Vóley'),
    (N'Otro')
) AS t(tipo_seccion_fisica);
GO

-- D5. DIM_CONTROL_SOCIAL: catálogo descriptivo proveniente de contacto_social.
CREATE OR ALTER VIEW [dbo].[v_DatosDimControlSocial]
AS
SELECT CONVERT(NVARCHAR(80), UPPER(m.modalidad) COLLATE DATABASE_DEFAULT + N'|' + UPPER(o.origen) COLLATE DATABASE_DEFAULT) AS id_control_social,
       N'SEMANAL' AS periodicidad,
       m.modalidad,
       o.origen,
       N'DIAS' AS unidad_medida
FROM (VALUES
    (N'Llamadas'),
    (N'Visita familiar'),
    (N'Conversación presencial'),
    (N'Videollamada'),
    (N'Otro')
) AS m(modalidad)
CROSS JOIN (VALUES
    (N'Autorreporte'),
    (N'Dispositivo'),
    (N'Otro')
) AS o(origen);
GO

-- Preparar resultados y su código compuesto de origen (sin es_referencia en la dimensión).
CREATE OR ALTER VIEW [dbo].[v_DatosResultados]
AS
SELECT r.resultado_id, r.control_id, r.persona_id, r.tipo_control,
       r.fecha_medicion, r.valor_numerico, r.valor_sistolica, r.valor_diastolica,
       r.unidad, r.origen, r.validado, r.es_referencia, r.dentro_de_meta,
       CONVERT(NVARCHAR(50),
           UPPER(r.origen) COLLATE DATABASE_DEFAULT + N'|'
           + CONVERT(NVARCHAR(1), r.validado)
       ) AS id_origen_resultado
FROM [dbo].[resultado_control] AS r;
GO

-- D6. DIM_CONTROL_CARDIOMETABOLICO: centraliza los 4 factores clínicos mensuales
-- con sus orígenes de medición de la app (sin filas repetidas ni resultado_referencia).
CREATE OR ALTER VIEW [dbo].[v_DatosDimControlCardiometabolico]
AS
WITH CatalogoApp AS (
    SELECT o.id_factor,
           o.tipo_control,
           o.unidad_medida,
           o.origen_resultado
    FROM (VALUES
        (N'PRESION_ARTERIAL', N'Presión arterial', N'mmHg',  N'Tensiómetro en casa'),
        (N'PRESION_ARTERIAL', N'Presión arterial', N'mmHg',  N'Consultorio médico'),
        (N'PRESION_ARTERIAL', N'Presión arterial', N'mmHg',  N'Farmacia'),
        (N'PRESION_ARTERIAL', N'Presión arterial', N'mmHg',  N'Otro'),
        (N'GLUCOSA',          N'Glucosa',          N'mg/dL', N'Glucómetro en casa'),
        (N'GLUCOSA',          N'Glucosa',          N'mg/dL', N'Examen de laboratorio'),
        (N'GLUCOSA',          N'Glucosa',          N'mg/dL', N'Farmacia'),
        (N'GLUCOSA',          N'Glucosa',          N'mg/dL', N'Otro'),
        (N'COLESTEROL_LDL',   N'Colesterol LDL',   N'mg/dL', N'Examen de laboratorio'),
        (N'COLESTEROL_LDL',   N'Colesterol LDL',   N'mg/dL', N'Consultorio médico'),
        (N'COLESTEROL_LDL',   N'Colesterol LDL',   N'mg/dL', N'Farmacia'),
        (N'COLESTEROL_LDL',   N'Colesterol LDL',   N'mg/dL', N'Otro'),
        (N'IMC',              N'IMC',              N'kg/m²', N'Medición en casa'),
        (N'IMC',              N'IMC',              N'kg/m²', N'Consultorio médico'),
        (N'IMC',              N'IMC',              N'kg/m²', N'Farmacia'),
        (N'IMC',              N'IMC',              N'kg/m²', N'Otro')
    ) AS o(id_factor, tipo_control, unidad_medida, origen_resultado)
)
SELECT CONVERT(NVARCHAR(80), c.id_factor + N'|' + UPPER(c.origen_resultado) COLLATE DATABASE_DEFAULT + N'|1') AS id_control_cardiometabolico,
       N'MENSUAL' AS periodicidad,
       CONVERT(NVARCHAR(30), c.tipo_control) AS tipo_control,
       CONVERT(NVARCHAR(20), c.unidad_medida) AS unidad_medida,
       CONVERT(NVARCHAR(30), c.origen_resultado) AS origen_resultado,
       CONVERT(NVARCHAR(20), N'VALIDADO') AS estado_validacion
FROM CatalogoApp AS c

UNION

SELECT CONVERT(NVARCHAR(80),
           CASE r.tipo_control
               WHEN 'Presión arterial' THEN N'PRESION_ARTERIAL'
               WHEN 'Glucosa'          THEN N'GLUCOSA'
               WHEN 'Colesterol LDL'   THEN N'COLESTEROL_LDL'
               WHEN 'IMC'              THEN N'IMC'
           END + N'|' + r.id_origen_resultado
       ),
       N'MENSUAL',
       CONVERT(NVARCHAR(30), r.tipo_control) COLLATE DATABASE_DEFAULT,
       CONVERT(NVARCHAR(20), CASE r.tipo_control
           WHEN 'Presión arterial' THEN N'mmHg'
           WHEN 'Glucosa'          THEN N'mg/dL'
           WHEN 'Colesterol LDL'   THEN N'mg/dL'
           WHEN 'IMC'              THEN N'kg/m²'
       END),
       CONVERT(NVARCHAR(30), CASE UPPER(r.origen) COLLATE DATABASE_DEFAULT
           WHEN N'GLUCÓMETRO EN CASA'    THEN N'Glucómetro en casa'
           WHEN N'TENSIÓMETRO EN CASA'   THEN N'Tensiómetro en casa'
           WHEN N'MEDICIÓN EN CASA'      THEN N'Medición en casa'
           WHEN N'EXAMEN DE LABORATORIO' THEN N'Examen de laboratorio'
           WHEN N'CONSULTORIO MÉDICO'    THEN N'Consultorio médico'
           WHEN N'FARMACIA'              THEN N'Farmacia'
           WHEN N'AUTORREPORTE'          THEN N'Autorreporte'
           WHEN N'DISPOSITIVO'           THEN N'Dispositivo'
           WHEN N'LABORATORIO'           THEN N'Laboratorio'
           ELSE N'Otro'
       END) COLLATE DATABASE_DEFAULT,
       CONVERT(NVARCHAR(20), CASE WHEN r.validado = 1 THEN N'VALIDADO' ELSE N'PENDIENTE' END)
FROM [dbo].[v_DatosResultados] AS r;
GO

-- D7. Metas únicas (sin filas repetidas ni version_meta) por factor, periodicidad, criterio, unidad y vigencia.
-- Para SECCION_FISICA y CONTROL_SOCIAL, criterio_meta toma el valor_meta de meta_semanal.
CREATE OR ALTER VIEW [dbo].[v_DatosDimMeta]
AS
SELECT DISTINCT
       CONVERT(NVARCHAR(180),
           CASE m.habito
               WHEN 'ACTIVIDAD_FISICA' THEN N'SECCION_FISICA'
               WHEN 'CONTACTO_SOCIAL'  THEN N'CONTROL_SOCIAL'
           END
           + N'|SEMANAL|'
           + CONVERT(NVARCHAR(20), m.valor_meta)
           + N'|' + TRIM(m.unidad) COLLATE DATABASE_DEFAULT
           + N'|' + CONVERT(NVARCHAR(1), m.vigente)
       ) AS id_meta,
       CONVERT(NVARCHAR(20), CASE m.habito
           WHEN 'ACTIVIDAD_FISICA' THEN N'SECCION_FISICA'
           WHEN 'CONTACTO_SOCIAL'  THEN N'CONTROL_SOCIAL'
       END) AS tipo_meta,
       CONVERT(NVARCHAR(15), N'SEMANAL') AS periodicidad,
       CONVERT(NVARCHAR(100), m.valor_meta) AS criterio_meta,
       CONVERT(NVARCHAR(20), TRIM(m.unidad)) COLLATE DATABASE_DEFAULT AS unidad,
       m.vigente AS vigencia
FROM [dbo].[meta_semanal] AS m

UNION ALL

SELECT DISTINCT
       CONVERT(NVARCHAR(180),
           N'CARDIOMETABOLICA|MENSUAL|'
           + TRIM(c.criterio_meta_texto) COLLATE DATABASE_DEFAULT
           + N'|' + TRIM(c.unidad) COLLATE DATABASE_DEFAULT
           + N'|' + CONVERT(NVARCHAR(1), c.vigente)
       ) AS id_meta,
       CONVERT(NVARCHAR(20), N'CARDIOMETABOLICA') AS tipo_meta,
       CONVERT(NVARCHAR(15), N'MENSUAL') AS periodicidad,
       CONVERT(NVARCHAR(100), TRIM(c.criterio_meta_texto)) COLLATE DATABASE_DEFAULT AS criterio_meta,
       CONVERT(NVARCHAR(20), TRIM(c.unidad)) COLLATE DATABASE_DEFAULT AS unidad,
       c.vigente AS vigencia
FROM [dbo].[control_programado] AS c

UNION ALL

SELECT CONVERT(NVARCHAR(180), N'SIN_META'),
       CONVERT(NVARCHAR(20), N'SIN_META'),
       CONVERT(NVARCHAR(15), N'NO_APLICA'),
       CONVERT(NVARCHAR(100), NULL),
       CONVERT(NVARCHAR(20), NULL),
       CONVERT(BIT, NULL);
GO

-- D2. Rango de fechas de origen en todo el OLTP para construir un calendario completo.
CREATE OR ALTER VIEW [dbo].[v_InicioSeguimiento]
AS
SELECT persona_id AS id_persona,
       MIN(fecha) AS inicio_seguimiento,
       MAX(fecha) AS fin_seguimiento
FROM (
    SELECT persona_id, CONVERT(DATE, fecha_alta) AS fecha
    FROM [dbo].[persona]

    UNION ALL SELECT persona_id, inicio_semana
    FROM [dbo].[meta_semanal]

    UNION ALL SELECT persona_id, CONVERT(DATE, fecha_hora)
    FROM [dbo].[sesion_fisica]

    UNION ALL SELECT persona_id, CONVERT(DATE, fecha_hora)
    FROM [dbo].[contacto_social]

    UNION ALL SELECT persona_id, fecha
    FROM [dbo].[confirmacion_diaria]

    UNION ALL SELECT persona_id, mes_periodo
    FROM [dbo].[control_programado]

    UNION ALL SELECT persona_id, CONVERT(DATE, fecha_medicion)
    FROM [dbo].[resultado_control]
) AS datos
GROUP BY persona_id;
GO

-- Preparar controles programados para enlazar cada resultado con su meta en DIM_META.
CREATE OR ALTER VIEW [dbo].[v_DatosControlProgramado]
AS
SELECT c.control_id, c.persona_id, c.tipo_control, c.mes_periodo,
       c.fecha_prevista, c.criterio_meta_texto,
       c.valor_meta_min, c.valor_meta_max, c.valor_meta_max_diast,
       c.unidad, c.vigente,
       CONVERT(NVARCHAR(180),
           N'CARDIOMETABOLICA|MENSUAL|'
           + TRIM(c.criterio_meta_texto) COLLATE DATABASE_DEFAULT
           + N'|' + TRIM(c.unidad) COLLATE DATABASE_DEFAULT
           + N'|' + CONVERT(NVARCHAR(1), c.vigente)
       ) AS id_meta
FROM [dbo].[control_programado] AS c;
GO

-- Fecha máxima cargada en DIM_TIEMPO.
CREATE OR ALTER VIEW [dbo].[v_FechaCorteETL]
AS
SELECT MAX(id_tiempo) AS fecha_corte
FROM [prevencion_cognitiva_mart].[dbo].[DIM_TIEMPO];
GO

-- Resolver key_persona y key_ubicacion para todas las personas del OLTP.
CREATE OR ALTER VIEW [dbo].[v_PersonasETL]
AS
SELECT p.id_persona,
       p.key_persona,
       u.key_ubicacion,
       corte.fecha_corte
FROM [dbo].[v_DatosDimPersona] AS origen
INNER JOIN [prevencion_cognitiva_mart].[dbo].[DIM_PERSONA] AS p
    ON p.id_persona = origen.id_persona
INNER JOIN [prevencion_cognitiva_mart].[dbo].[DIM_UBICACION] AS u
    ON u.id_ubicacion = origen.id_ubicacion
CROSS JOIN [dbo].[v_FechaCorteETL] AS corte;
GO

-- ============================================================================
-- VISTA DEL HECHO 1: FACT_SECCION_FISICA (1 fila = 1 fila de sesion_fisica)
-- ============================================================================
CREATE OR ALTER VIEW [dbo].[v_HechoSeccionFisica]
AS
SELECT p.key_persona,
       t.key_tiempo,
       p.key_ubicacion,
       dsf.key_seccion_fisica,
       dm.key_meta,
       s.sesion_id AS id_sesion,
       s.duracion_minutos,
       m.valor_meta AS meta_minutos_semanal,
       s.estado AS estado_registro,
       s.fecha_hora AS fecha_hora_registro,
       p.fecha_corte
FROM [dbo].[sesion_fisica] AS s
INNER JOIN [dbo].[v_PersonasETL] AS p
    ON p.id_persona = s.persona_id
INNER JOIN [prevencion_cognitiva_mart].[dbo].[DIM_TIEMPO] AS t
    ON t.id_tiempo = CONVERT(DATE, s.fecha_hora)
INNER JOIN [prevencion_cognitiva_mart].[dbo].[DIM_SECCION_FISICA] AS dsf
    ON dsf.id_seccion_fisica COLLATE DATABASE_DEFAULT = UPPER(
        CASE s.tipo_actividad
            WHEN 'Caminata'  THEN N'Caminata parque'
            WHEN 'Ejercicio' THEN N'Ejercicio en casa'
            WHEN 'Deporte'   THEN N'Fútbol'
            ELSE s.tipo_actividad
        END
    ) COLLATE DATABASE_DEFAULT
OUTER APPLY (
    SELECT TOP (1) m.meta_id, m.valor_meta, m.unidad, m.vigente
    FROM [dbo].[meta_semanal] AS m
    WHERE m.persona_id = s.persona_id
      AND m.habito = 'ACTIVIDAD_FISICA'
      AND m.inicio_semana <= DATETRUNC(ISO_WEEK, CONVERT(DATE, s.fecha_hora))
      AND m.vigente = 1
    ORDER BY m.inicio_semana DESC, m.version_meta DESC
) AS m
INNER JOIN [prevencion_cognitiva_mart].[dbo].[DIM_META] AS dm
    ON dm.id_meta COLLATE DATABASE_DEFAULT = CASE
        WHEN m.meta_id IS NULL THEN N'SIN_META'
        ELSE CONVERT(NVARCHAR(180),
            N'SECCION_FISICA|SEMANAL|'
            + CONVERT(NVARCHAR(20), m.valor_meta)
            + N'|' + TRIM(m.unidad) COLLATE DATABASE_DEFAULT
            + N'|' + CONVERT(NVARCHAR(1), m.vigente)
        )
    END;
GO

-- ============================================================================
-- VISTA DEL HECHO 2: FACT_CONTROL_SOCIAL (1 fila = 1 fila de contacto_social)
-- ============================================================================
CREATE OR ALTER VIEW [dbo].[v_HechoControlSocial]
AS
WITH ContactosBase AS (
    SELECT c.contacto_id,
           c.persona_id,
           c.fecha_hora,
           CONVERT(DATE, c.fecha_hora) AS fecha_dia,
           DATETRUNC(ISO_WEEK, CONVERT(DATE, c.fecha_hora)) AS inicio_semana,
           CONVERT(NVARCHAR(80), UPPER(c.modalidad) COLLATE DATABASE_DEFAULT + N'|' + UPPER(c.origen) COLLATE DATABASE_DEFAULT) AS id_control_social,
           c.estado,
           CASE
               WHEN c.estado = 'VALIDO'
                AND ROW_NUMBER() OVER (
                    PARTITION BY c.persona_id, CONVERT(DATE, c.fecha_hora), c.estado
                    ORDER BY c.fecha_hora ASC, c.contacto_id ASC
                ) = 1
               THEN CONVERT(TINYINT, 1)
               ELSE CONVERT(TINYINT, 0)
           END AS dia_aportado
    FROM [dbo].[contacto_social] AS c
)
SELECT p.key_persona,
       t.key_tiempo,
       p.key_ubicacion,
       dcs.key_control_social,
       dm.key_meta,
       cb.contacto_id AS id_contacto,
       1 AS cantidad_contactos,
       cb.dia_aportado,
       m.valor_meta AS meta_dias_semanal,
       cb.estado AS estado_registro,
       cb.fecha_hora AS fecha_hora_registro,
       p.fecha_corte
FROM ContactosBase AS cb
INNER JOIN [dbo].[v_PersonasETL] AS p
    ON p.id_persona = cb.persona_id
INNER JOIN [prevencion_cognitiva_mart].[dbo].[DIM_TIEMPO] AS t
    ON t.id_tiempo = cb.fecha_dia
INNER JOIN [prevencion_cognitiva_mart].[dbo].[DIM_CONTROL_SOCIAL] AS dcs
    ON dcs.id_control_social COLLATE DATABASE_DEFAULT = cb.id_control_social
OUTER APPLY (
    SELECT TOP (1) m.meta_id, m.valor_meta, m.unidad, m.vigente
    FROM [dbo].[meta_semanal] AS m
    WHERE m.persona_id = cb.persona_id
      AND m.habito = 'CONTACTO_SOCIAL'
      AND m.inicio_semana <= cb.inicio_semana
      AND m.vigente = 1
    ORDER BY m.inicio_semana DESC, m.version_meta DESC
) AS m
INNER JOIN [prevencion_cognitiva_mart].[dbo].[DIM_META] AS dm
    ON dm.id_meta COLLATE DATABASE_DEFAULT = CASE
        WHEN m.meta_id IS NULL THEN N'SIN_META'
        ELSE CONVERT(NVARCHAR(180),
            N'CONTROL_SOCIAL|SEMANAL|'
            + CONVERT(NVARCHAR(20), m.valor_meta)
            + N'|' + TRIM(m.unidad) COLLATE DATABASE_DEFAULT
            + N'|' + CONVERT(NVARCHAR(1), m.vigente)
        )
    END;
GO

-- ============================================================================
-- VISTA DEL HECHO 3: FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES
-- (1 fila = 1 fila de resultado_control en el OLTP)
-- ============================================================================
CREATE OR ALTER VIEW [dbo].[v_HechoControlesCardiometabolicosMensuales]
AS
SELECT p.key_persona,
       t.key_tiempo,
       p.key_ubicacion,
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
           WHEN r.validado = 0 THEN 'PENDIENTE_VALIDACION'
           WHEN r.control_id IS NULL OR r.dentro_de_meta IS NULL THEN 'SIN_META'
           WHEN r.dentro_de_meta = 1 THEN 'DENTRO_META'
           ELSE 'FUERA_META'
       END AS estado_datos,
       r.fecha_medicion,
       p.fecha_corte
FROM [dbo].[v_DatosResultados] AS r
INNER JOIN [dbo].[v_PersonasETL] AS p
    ON p.id_persona = r.persona_id
INNER JOIN [prevencion_cognitiva_mart].[dbo].[DIM_TIEMPO] AS t
    ON t.id_tiempo = CONVERT(DATE, r.fecha_medicion)
LEFT JOIN [dbo].[v_DatosControlProgramado] AS cp
    ON cp.control_id = r.control_id
INNER JOIN [prevencion_cognitiva_mart].[dbo].[DIM_CONTROL_CARDIOMETABOLICO] AS ccm
    ON ccm.id_control_cardiometabolico COLLATE DATABASE_DEFAULT = CONVERT(NVARCHAR(80),
        CASE r.tipo_control
            WHEN 'Presión arterial' THEN N'PRESION_ARTERIAL'
            WHEN 'Glucosa'          THEN N'GLUCOSA'
            WHEN 'Colesterol LDL'   THEN N'COLESTEROL_LDL'
            WHEN 'IMC'              THEN N'IMC'
        END + N'|' + r.id_origen_resultado
    )
INNER JOIN [prevencion_cognitiva_mart].[dbo].[DIM_META] AS dm
    ON dm.id_meta COLLATE DATABASE_DEFAULT = ISNULL(cp.id_meta, N'SIN_META');
GO

-- ============================================================================
-- PASO 03. ETL DE DIMENSIONES (7 DIMENSIONES)
-- ============================================================================
USE [prevencion_cognitiva_oltp];
GO

SET NOCOUNT ON;
SET LANGUAGE Spanish; -- Nombres de meses y días en español.
SET DATEFIRST 1;      -- Lunes = 1; domingo = 7.

DECLARE @hoy DATE = CONVERT(DATE, SYSUTCDATETIME() AT TIME ZONE 'UTC' AT TIME ZONE 'SA Pacific Standard Time');
DECLARE @fecha_corte DATE = @hoy;

SET XACT_ABORT ON;
IF @@TRANCOUNT <> 0
    THROW 50002, N'Ejecute el ETL sin una transacción externa.', 1;

DROP TABLE IF EXISTS #DatosPersona, #Calendario;

BEGIN TRY
    BEGIN TRANSACTION;

    ---------------------------------------------------------------------------
    -- D1. DIM_PERSONA
    ---------------------------------------------------------------------------
    SELECT p.id_persona, p.estado, p.fecha_nacimiento, p.fecha_alta,
           p.sexo, p.nombres,
           YEAR(@fecha_corte) - YEAR(p.fecha_nacimiento)
           - CASE
                 WHEN DATEADD(YEAR, YEAR(@fecha_corte) - YEAR(p.fecha_nacimiento),
                              p.fecha_nacimiento) > @fecha_corte THEN 1
                 ELSE 0
             END AS edad
    INTO #DatosPersona
    FROM [dbo].[v_DatosDimPersona] AS p;

    MERGE [prevencion_cognitiva_mart].[dbo].[DIM_PERSONA] WITH (HOLDLOCK) AS dim
    USING (
        SELECT id_persona, estado, fecha_nacimiento, fecha_alta, sexo,
               nombres,
               CASE
                   WHEN edad BETWEEN 30 AND 39 THEN N'30-39'
                   WHEN edad BETWEEN 40 AND 49 THEN N'40-49'
                   WHEN edad BETWEEN 50 AND 59 THEN N'50-59'
                   WHEN edad BETWEEN 60 AND 65 THEN N'60-65'
                   ELSE N'FUERA_RANGO'
               END AS grupo_edad
        FROM #DatosPersona
    ) AS oltp
    ON dim.id_persona = oltp.id_persona
    WHEN MATCHED THEN
        UPDATE SET
            dim.estado           = oltp.estado,
            dim.grupo_edad       = oltp.grupo_edad,
            dim.fecha_nacimiento = oltp.fecha_nacimiento,
            dim.fecha_alta       = oltp.fecha_alta,
            dim.sexo             = oltp.sexo,
            dim.nombres          = oltp.nombres
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (estado, grupo_edad, fecha_nacimiento, fecha_alta, sexo,
                nombres, id_persona)
        VALUES (oltp.estado, oltp.grupo_edad, oltp.fecha_nacimiento,
                oltp.fecha_alta, oltp.sexo, oltp.nombres, oltp.id_persona);

    ---------------------------------------------------------------------------
    -- D2. DIM_TIEMPO (cubre todas las fechas desde el inicio hasta el máximo entre hoy y los registros)
    ---------------------------------------------------------------------------
    DECLARE @desde DATE;
    DECLARE @hasta DATE;

    SELECT @desde = MIN(inicio_seguimiento),
           @hasta = MAX(fin_seguimiento)
    FROM [dbo].[v_InicioSeguimiento];

    SET @desde = ISNULL(@desde, @hoy);
    SET @desde = DATEFROMPARTS(YEAR(@desde), MONTH(@desde), 1);
    SET @desde = DATEADD(DAY, 1 - DATEPART(WEEKDAY, @desde), @desde);

    SET @hasta = CASE WHEN @hasta IS NOT NULL AND @hasta > @hoy THEN @hasta ELSE @hoy END;
    SET @fecha_corte = @hasta;

    ;WITH Calendario AS (
        SELECT @desde AS fecha
        UNION ALL
        SELECT DATEADD(DAY, 1, fecha)
        FROM Calendario
        WHERE fecha < @hasta
    )
    SELECT fecha
    INTO #Calendario
    FROM Calendario
    OPTION (MAXRECURSION 0);

    MERGE [prevencion_cognitiva_mart].[dbo].[DIM_TIEMPO] WITH (HOLDLOCK) AS dim
    USING (
        SELECT YEAR(fecha) AS anio,
               DATEPART(QUARTER, fecha) AS trimestre,
               MONTH(fecha) AS mes,
               DATEPART(ISO_WEEK, fecha) AS semana,
               DAY(fecha) AS dia,
               DATENAME(WEEKDAY, fecha) AS dia_semana,
               fecha AS id_tiempo
        FROM #Calendario
    ) AS oltp
    ON dim.id_tiempo = oltp.id_tiempo
    WHEN MATCHED THEN
        UPDATE SET
            dim.anio       = oltp.anio,
            dim.trimestre  = oltp.trimestre,
            dim.mes        = oltp.mes,
            dim.semana     = oltp.semana,
            dim.dia        = oltp.dia,
            dim.dia_semana = oltp.dia_semana
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (anio, trimestre, mes, semana, dia, dia_semana, id_tiempo)
        VALUES (oltp.anio, oltp.trimestre, oltp.mes, oltp.semana,
                oltp.dia, oltp.dia_semana, oltp.id_tiempo);

    ---------------------------------------------------------------------------
    -- D3. DIM_UBICACION
    ---------------------------------------------------------------------------
    MERGE [prevencion_cognitiva_mart].[dbo].[DIM_UBICACION] WITH (HOLDLOCK) AS dim
    USING (
        SELECT pais, departamento, provincia, ciudad, distrito, id_ubicacion
        FROM [dbo].[v_DatosDimUbicacion]
    ) AS oltp
    ON dim.id_ubicacion = oltp.id_ubicacion
    WHEN MATCHED THEN
        UPDATE SET
            dim.pais         = oltp.pais,
            dim.departamento = oltp.departamento,
            dim.provincia    = oltp.provincia,
            dim.ciudad       = oltp.ciudad,
            dim.distrito     = oltp.distrito
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (pais, departamento, provincia, ciudad, distrito, id_ubicacion)
        VALUES (oltp.pais, oltp.departamento, oltp.provincia, oltp.ciudad,
                oltp.distrito, oltp.id_ubicacion);

    ---------------------------------------------------------------------------
    -- D4. DIM_SECCION_FISICA
    ---------------------------------------------------------------------------
    MERGE [prevencion_cognitiva_mart].[dbo].[DIM_SECCION_FISICA] WITH (HOLDLOCK) AS dim
    USING (
        SELECT periodicidad, tipo_seccion_fisica, unidad_medida, id_seccion_fisica
        FROM [dbo].[v_DatosDimSeccionFisica]
    ) AS oltp
    ON dim.id_seccion_fisica COLLATE DATABASE_DEFAULT = oltp.id_seccion_fisica
    WHEN MATCHED THEN
        UPDATE SET
            dim.periodicidad        = oltp.periodicidad,
            dim.tipo_seccion_fisica = oltp.tipo_seccion_fisica,
            dim.unidad_medida       = oltp.unidad_medida
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (periodicidad, tipo_seccion_fisica, unidad_medida, id_seccion_fisica)
        VALUES (oltp.periodicidad, oltp.tipo_seccion_fisica,
                oltp.unidad_medida, oltp.id_seccion_fisica);

    ---------------------------------------------------------------------------
    -- D5. DIM_CONTROL_SOCIAL
    ---------------------------------------------------------------------------
    MERGE [prevencion_cognitiva_mart].[dbo].[DIM_CONTROL_SOCIAL] WITH (HOLDLOCK) AS dim
    USING (
        SELECT periodicidad, modalidad, origen, unidad_medida, id_control_social
        FROM [dbo].[v_DatosDimControlSocial]
    ) AS oltp
    ON dim.id_control_social COLLATE DATABASE_DEFAULT = oltp.id_control_social
    WHEN MATCHED THEN
        UPDATE SET
            dim.periodicidad  = oltp.periodicidad,
            dim.modalidad     = oltp.modalidad,
            dim.origen        = oltp.origen,
            dim.unidad_medida = oltp.unidad_medida
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (periodicidad, modalidad, origen, unidad_medida, id_control_social)
        VALUES (oltp.periodicidad, oltp.modalidad, oltp.origen,
                oltp.unidad_medida, oltp.id_control_social);

    ---------------------------------------------------------------------------
    -- D6. DIM_CONTROL_CARDIOMETABOLICO
    ---------------------------------------------------------------------------
    MERGE [prevencion_cognitiva_mart].[dbo].[DIM_CONTROL_CARDIOMETABOLICO] WITH (HOLDLOCK) AS dim
    USING (
        SELECT periodicidad, tipo_control, unidad_medida,
               origen_resultado, estado_validacion,
               id_control_cardiometabolico
        FROM [dbo].[v_DatosDimControlCardiometabolico]
    ) AS oltp
    ON dim.id_control_cardiometabolico COLLATE DATABASE_DEFAULT = oltp.id_control_cardiometabolico
    WHEN MATCHED THEN
        UPDATE SET
            dim.periodicidad      = oltp.periodicidad,
            dim.tipo_control      = oltp.tipo_control,
            dim.unidad_medida     = oltp.unidad_medida,
            dim.origen_resultado  = oltp.origen_resultado,
            dim.estado_validacion = oltp.estado_validacion
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (periodicidad, tipo_control, unidad_medida,
                origen_resultado, estado_validacion,
                id_control_cardiometabolico)
        VALUES (oltp.periodicidad, oltp.tipo_control, oltp.unidad_medida,
                oltp.origen_resultado, oltp.estado_validacion,
                oltp.id_control_cardiometabolico);

    ---------------------------------------------------------------------------
    -- D7. DIM_META
    ---------------------------------------------------------------------------
    MERGE [prevencion_cognitiva_mart].[dbo].[DIM_META] WITH (HOLDLOCK) AS dim
    USING (
        SELECT tipo_meta, periodicidad, criterio_meta, unidad,
               vigencia, id_meta
        FROM [dbo].[v_DatosDimMeta]
    ) AS oltp
    ON dim.id_meta COLLATE DATABASE_DEFAULT = oltp.id_meta
    WHEN MATCHED THEN
        UPDATE SET
            dim.tipo_meta     = oltp.tipo_meta,
            dim.periodicidad  = oltp.periodicidad,
            dim.criterio_meta = oltp.criterio_meta,
            dim.unidad        = oltp.unidad,
            dim.vigencia      = oltp.vigencia
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (tipo_meta, periodicidad, criterio_meta, unidad, vigencia, id_meta)
        VALUES (oltp.tipo_meta, oltp.periodicidad, oltp.criterio_meta, oltp.unidad,
                oltp.vigencia, oltp.id_meta);

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;

DROP TABLE IF EXISTS #DatosPersona, #Calendario;

SELECT N'DIMENSIONES CARGADAS' AS resultado, @fecha_corte AS fecha_corte;
GO

-- ============================================================================
-- PASO 04. ETL DE LOS TRES HECHOS (CONTEO EXACTO 1-A-1 CON EL OLTP)
-- ============================================================================
USE [prevencion_cognitiva_oltp];
GO

SET NOCOUNT ON;
SET DATEFIRST 1; -- Lunes = 1.
SET XACT_ABORT ON;

IF @@TRANCOUNT <> 0
    THROW 50003, N'Ejecute el ETL sin una transacción externa.', 1;

DECLARE @fecha_corte DATE;
DECLARE @hoy DATE = CONVERT(DATE, SYSUTCDATETIME() AT TIME ZONE 'UTC' AT TIME ZONE 'SA Pacific Standard Time');

SELECT @fecha_corte = fecha_corte
FROM [dbo].[v_FechaCorteETL];

IF @fecha_corte IS NULL OR @fecha_corte < @hoy
    THROW 50004, N'Primero ejecute el paso 03 para actualizar las dimensiones y el calendario.', 1;

IF (SELECT COUNT(*) FROM [dbo].[v_PersonasETL]) <>
   (SELECT COUNT(*) FROM [dbo].[persona])
    THROW 50007, N'Faltan personas o ubicaciones. Vuelva a ejecutar el paso 03.', 1;

IF EXISTS (
    SELECT 1
    FROM [dbo].[v_DatosDimMeta] AS oltp
    LEFT JOIN [prevencion_cognitiva_mart].[dbo].[DIM_META] AS dim
        ON dim.id_meta COLLATE DATABASE_DEFAULT = oltp.id_meta
    WHERE dim.key_meta IS NULL
)
    THROW 50008, N'Faltan metas dimensionales. Vuelva a ejecutar el paso 03.', 1;

IF EXISTS (
    SELECT 1
    FROM [dbo].[v_DatosDimSeccionFisica] AS oltp
    LEFT JOIN [prevencion_cognitiva_mart].[dbo].[DIM_SECCION_FISICA] AS dim
        ON dim.id_seccion_fisica COLLATE DATABASE_DEFAULT = oltp.id_seccion_fisica
    WHERE dim.key_seccion_fisica IS NULL
)
    THROW 50014, N'Faltan registros en DIM_SECCION_FISICA. Vuelva a ejecutar el paso 03.', 1;

IF EXISTS (
    SELECT 1
    FROM [dbo].[v_DatosDimControlSocial] AS oltp
    LEFT JOIN [prevencion_cognitiva_mart].[dbo].[DIM_CONTROL_SOCIAL] AS dim
        ON dim.id_control_social COLLATE DATABASE_DEFAULT = oltp.id_control_social
    WHERE dim.key_control_social IS NULL
)
    THROW 50015, N'Faltan registros en DIM_CONTROL_SOCIAL. Vuelva a ejecutar el paso 03.', 1;

IF EXISTS (
    SELECT 1
    FROM [dbo].[v_DatosDimControlCardiometabolico] AS oltp
    LEFT JOIN [prevencion_cognitiva_mart].[dbo].[DIM_CONTROL_CARDIOMETABOLICO] AS dim
        ON dim.id_control_cardiometabolico COLLATE DATABASE_DEFAULT = oltp.id_control_cardiometabolico
    WHERE dim.key_control_cardiometabolico IS NULL
)
    THROW 50016, N'Faltan registros en DIM_CONTROL_CARDIOMETABOLICO. Vuelva a ejecutar el paso 03.', 1;

DECLARE @sesiones_oltp BIGINT = (SELECT COUNT_BIG(*) FROM [dbo].[sesion_fisica]);
DECLARE @contactos_oltp BIGINT = (SELECT COUNT_BIG(*) FROM [dbo].[contacto_social]);
DECLARE @resultados_oltp BIGINT = (SELECT COUNT_BIG(*) FROM [dbo].[resultado_control]);

BEGIN TRY
    BEGIN TRANSACTION;

    ---------------------------------------------------------------------------
    -- HECHO 1: FACT_SECCION_FISICA (1 fila por cada sesion_fisica)
    ---------------------------------------------------------------------------
    DELETE FROM [prevencion_cognitiva_mart].[dbo].[FACT_SECCION_FISICA];

    INSERT INTO [prevencion_cognitiva_mart].[dbo].[FACT_SECCION_FISICA]
    (
        key_persona, key_tiempo, key_ubicacion, key_seccion_fisica, key_meta,
        id_sesion, duracion_minutos, meta_minutos_semanal,
        estado_registro, fecha_hora_registro, fecha_corte
    )
    SELECT key_persona, key_tiempo, key_ubicacion, key_seccion_fisica, key_meta,
           id_sesion, duracion_minutos, meta_minutos_semanal,
           estado_registro, fecha_hora_registro, fecha_corte
    FROM [dbo].[v_HechoSeccionFisica]
    ORDER BY fecha_hora_registro ASC, id_sesion ASC;

    DELETE dsf
    FROM [prevencion_cognitiva_mart].[dbo].[DIM_SECCION_FISICA] AS dsf
    WHERE NOT EXISTS (
        SELECT 1
        FROM [dbo].[v_DatosDimSeccionFisica] AS v
        WHERE v.id_seccion_fisica = dsf.id_seccion_fisica COLLATE DATABASE_DEFAULT
    )
      AND NOT EXISTS (
        SELECT 1
        FROM [prevencion_cognitiva_mart].[dbo].[FACT_SECCION_FISICA] AS f
        WHERE f.key_seccion_fisica = dsf.key_seccion_fisica
    );

    ---------------------------------------------------------------------------
    -- HECHO 2: FACT_CONTROL_SOCIAL (1 fila por cada contacto_social)
    ---------------------------------------------------------------------------
    DELETE FROM [prevencion_cognitiva_mart].[dbo].[FACT_CONTROL_SOCIAL];

    INSERT INTO [prevencion_cognitiva_mart].[dbo].[FACT_CONTROL_SOCIAL]
    (
        key_persona, key_tiempo, key_ubicacion, key_control_social, key_meta,
        id_contacto, cantidad_contactos, dia_aportado, meta_dias_semanal,
        estado_registro, fecha_hora_registro, fecha_corte
    )
    SELECT key_persona, key_tiempo, key_ubicacion, key_control_social, key_meta,
           id_contacto, cantidad_contactos, dia_aportado, meta_dias_semanal,
           estado_registro, fecha_hora_registro, fecha_corte
    FROM [dbo].[v_HechoControlSocial]
    ORDER BY fecha_hora_registro ASC, id_contacto ASC;

    ---------------------------------------------------------------------------
    -- HECHO 3: FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES (1 fila por cada resultado_control)
    ---------------------------------------------------------------------------
    DELETE FROM [prevencion_cognitiva_mart].[dbo].[FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES];

    INSERT INTO [prevencion_cognitiva_mart].[dbo].[FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES]
    (
        key_persona, key_tiempo, key_ubicacion, key_control_cardiometabolico, key_meta,
        id_resultado, valor_numerico, valor_sistolica, valor_diastolica,
        valor_meta_min, valor_meta_max, valor_meta_max_diast,
        es_referencia, dentro_de_meta, estado_datos, fecha_medicion, fecha_corte
    )
    SELECT key_persona, key_tiempo, key_ubicacion, key_control_cardiometabolico, key_meta,
           id_resultado, valor_numerico, valor_sistolica, valor_diastolica,
           valor_meta_min, valor_meta_max, valor_meta_max_diast,
           es_referencia, dentro_de_meta, estado_datos, fecha_medicion, fecha_corte
    FROM [dbo].[v_HechoControlesCardiometabolicosMensuales]
    ORDER BY fecha_medicion ASC, id_resultado ASC;

    ---------------------------------------------------------------------------
    -- VALIDACIONES DE INTEGRIDAD 1-A-1 ANTES DE CONFIRMAR
    ---------------------------------------------------------------------------
    IF (SELECT COUNT_BIG(*) FROM [prevencion_cognitiva_mart].[dbo].[FACT_SECCION_FISICA]) <> @sesiones_oltp
        THROW 50010, N'La cantidad de filas de FACT_SECCION_FISICA no coincide con sesion_fisica.', 1;

    IF (SELECT COUNT_BIG(*) FROM [prevencion_cognitiva_mart].[dbo].[FACT_CONTROL_SOCIAL]) <> @contactos_oltp
        THROW 50011, N'La cantidad de filas de FACT_CONTROL_SOCIAL no coincide con contacto_social.', 1;

    IF (SELECT COUNT_BIG(*) FROM [prevencion_cognitiva_mart].[dbo].[FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES]) <> @resultados_oltp
        THROW 50012, N'La cantidad de filas de FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES no coincide con resultado_control.', 1;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;

SELECT N'FACT_SECCION_FISICA' AS tabla_mart,
       (SELECT COUNT_BIG(*) FROM [prevencion_cognitiva_mart].[dbo].[FACT_SECCION_FISICA]) AS filas_mart,
       N'sesion_fisica' AS tabla_oltp,
       @sesiones_oltp AS filas_oltp
UNION ALL
SELECT N'FACT_CONTROL_SOCIAL',
       (SELECT COUNT_BIG(*) FROM [prevencion_cognitiva_mart].[dbo].[FACT_CONTROL_SOCIAL]),
       N'contacto_social',
       @contactos_oltp
UNION ALL
SELECT N'FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES',
       (SELECT COUNT_BIG(*) FROM [prevencion_cognitiva_mart].[dbo].[FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES]),
       N'resultado_control',
       @resultados_oltp;
GO
