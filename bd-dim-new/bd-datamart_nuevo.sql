-- G1 | PASO 01 (NUEVO). CREACIÓN DE LA BASE DIMENSIONAL (SQL Server 2022).
-- KEY = llave sustituta de la dimensión; ID = identificador del OLTP.
-- PK = clave primaria, FK = clave foránea, UQ = valor o combinación única.
-- Modelo actualizado (grano transaccional 1-a-1 en hechos):
--   7 Dimensiones:
--     D1. DIM_PERSONA
--     D2. DIM_TIEMPO
--     D3. DIM_UBICACION
--     D4. DIM_SECCION_FISICA (sin campo origen; la app registra siempre Autorreporte)
--     D5. DIM_CONTROL_SOCIAL
--     D6. DIM_CONTROL_CARDIOMETABOLICO (centraliza factor + origen_resultado + estado_validacion)
--     D7. DIM_META (sin version_meta ni filas repetidas)
--   3 Tablas de Hechos (1 fila por cada registro de su tabla transaccional en el OLTP):
--     H1. FACT_SECCION_FISICA                        <-> sesion_fisica
--     H2. FACT_CONTROL_SOCIAL                        <-> contacto_social
--     H3. FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES <-> resultado_control
-- Las dimensiones contienen únicamente atributos descriptivos (no cuantitativos);
-- todas las métricas cuantitativas y llaves degeneradas de registro residen en los hechos.
-- Ejecutar en la misma instancia que prevencion_cognitiva_oltp.

USE [master];
GO
IF DB_ID(N'prevencion_cognitiva_oltp') IS NULL
    THROW 50001, N'No existe la BD transaccional prevencion_cognitiva_oltp.', 1;
GO
IF DB_ID(N'prevencion_cognitiva_mart') IS NULL
    CREATE DATABASE [prevencion_cognitiva_mart];
GO
USE [prevencion_cognitiva_mart];
GO

-- bi: vistas y procedimientos de reportes; no contiene tablas.
IF SCHEMA_ID(N'bi') IS NULL
    EXEC(N'CREATE SCHEMA [bi] AUTHORIZATION [dbo];');
GO

-- Limpieza ordenada (hechos primero, luego dimensiones) para permitir re-ejecutar limpiamente.
DROP TABLE IF EXISTS [dbo].[FACT_HABITOS_SEMANALES];
DROP TABLE IF EXISTS [dbo].[FACT_SECCION_FISICA];
DROP TABLE IF EXISTS [dbo].[FACT_CONTROL_SOCIAL];
DROP TABLE IF EXISTS [dbo].[FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES];

DROP TABLE IF EXISTS [dbo].[DIM_TIPO_SEGUIMIENTO];
DROP TABLE IF EXISTS [dbo].[DIM_ORIGEN_RESULTADO];
DROP TABLE IF EXISTS [dbo].[DIM_SECCION_FISICA];
DROP TABLE IF EXISTS [dbo].[DIM_CONTROL_SOCIAL];
DROP TABLE IF EXISTS [dbo].[DIM_CONTROL_CARDIOMETABOLICO];
DROP TABLE IF EXISTS [dbo].[DIM_META];
DROP TABLE IF EXISTS [dbo].[DIM_UBICACION];
DROP TABLE IF EXISTS [dbo].[DIM_TIEMPO];
DROP TABLE IF EXISTS [dbo].[DIM_PERSONA];
GO

-- ============================================================================
-- DIMENSIONES (7)
-- ============================================================================

-- D1. DIM_PERSONA: El ID de origen es la PK de persona; la llave sustituta es local al Mart.
CREATE TABLE [dbo].[DIM_PERSONA] (
    key_persona       INT IDENTITY(1, 1) NOT NULL,
    estado            NVARCHAR(10) NOT NULL,
    grupo_edad        NVARCHAR(20) NOT NULL, -- Grupo al corte de carga; BI lo recalcula por periodo.
    fecha_nacimiento  DATE NOT NULL,
    fecha_alta        DATETIME2 NOT NULL,
    sexo              CHAR(1) NULL,
    nombres           NVARCHAR(201) NOT NULL,
    id_persona        INT NOT NULL,

    CONSTRAINT PK_DIM_PERSONA PRIMARY KEY (key_persona),
    CONSTRAINT UQ_DIM_PERSONA UNIQUE (id_persona)
);
GO

-- D2. DIM_TIEMPO: Una fila por fecha. El ID es la fecha de negocio.
CREATE TABLE [dbo].[DIM_TIEMPO] (
    key_tiempo        INT IDENTITY(1, 1) NOT NULL,
    anio              SMALLINT NOT NULL,
    trimestre         TINYINT NOT NULL,
    mes               TINYINT NOT NULL,
    semana            TINYINT NOT NULL,
    dia               TINYINT NOT NULL,
    dia_semana        NVARCHAR(12) NOT NULL,
    id_tiempo         DATE NOT NULL,

    CONSTRAINT PK_DIM_TIEMPO PRIMARY KEY (key_tiempo),
    CONSTRAINT UQ_DIM_TIEMPO UNIQUE (id_tiempo)
);
GO

-- D3. DIM_UBICACION: Niveles geográficos provenientes de ubicacion (OLTP).
CREATE TABLE [dbo].[DIM_UBICACION] (
    key_ubicacion     INT IDENTITY(1, 1) NOT NULL,
    pais              NVARCHAR(60) NOT NULL,
    departamento      NVARCHAR(80) NOT NULL,
    provincia         NVARCHAR(80) NOT NULL,
    ciudad            NVARCHAR(80) NOT NULL,
    distrito          NVARCHAR(80) NOT NULL,
    id_ubicacion      INT NOT NULL,

    CONSTRAINT PK_DIM_UBICACION PRIMARY KEY (key_ubicacion),
    CONSTRAINT UQ_DIM_UBICACION UNIQUE (id_ubicacion)
);
GO

-- D4. DIM_SECCION_FISICA: Atributos descriptivos de sesion_fisica (OLTP).
-- No incluye origen porque en la aplicación siempre se registra como Autorreporte.
CREATE TABLE [dbo].[DIM_SECCION_FISICA] (
    key_seccion_fisica  INT IDENTITY(1, 1) NOT NULL,
    periodicidad        NVARCHAR(10) NOT NULL,
    tipo_seccion_fisica NVARCHAR(40) NOT NULL,
    unidad_medida       NVARCHAR(20) NOT NULL,
    id_seccion_fisica   NVARCHAR(40) NOT NULL,

    CONSTRAINT PK_DIM_SECCION_FISICA PRIMARY KEY (key_seccion_fisica),
    CONSTRAINT UQ_DIM_SECCION_FISICA UNIQUE (id_seccion_fisica)
);
GO

-- D5. DIM_CONTROL_SOCIAL: Atributos descriptivos de contacto_social (OLTP).
CREATE TABLE [dbo].[DIM_CONTROL_SOCIAL] (
    key_control_social  INT IDENTITY(1, 1) NOT NULL,
    periodicidad        NVARCHAR(10) NOT NULL,
    modalidad           NVARCHAR(40) NOT NULL,
    origen              NVARCHAR(25) NOT NULL,
    unidad_medida       NVARCHAR(20) NOT NULL,
    id_control_social   NVARCHAR(80) NOT NULL,

    CONSTRAINT PK_DIM_CONTROL_SOCIAL PRIMARY KEY (key_control_social),
    CONSTRAINT UQ_DIM_CONTROL_SOCIAL UNIQUE (id_control_social)
);
GO

-- D6. DIM_CONTROL_CARDIOMETABOLICO: Centraliza factor clínico + origen_resultado y estado_validacion
-- provenientes de control_programado y resultado_control (OLTP), sin filas repetidas.
CREATE TABLE [dbo].[DIM_CONTROL_CARDIOMETABOLICO] (
    key_control_cardiometabolico INT IDENTITY(1, 1) NOT NULL,
    periodicidad                 NVARCHAR(10) NOT NULL,
    tipo_control                 NVARCHAR(30) NOT NULL,
    unidad_medida                NVARCHAR(20) NOT NULL,
    origen_resultado             NVARCHAR(30) NOT NULL,
    estado_validacion            NVARCHAR(20) NOT NULL,
    id_control_cardiometabolico  NVARCHAR(80) NOT NULL,

    CONSTRAINT PK_DIM_CONTROL_CARDIOMETABOLICO PRIMARY KEY (key_control_cardiometabolico),
    CONSTRAINT UQ_DIM_CONTROL_CARDIOMETABOLICO UNIQUE (id_control_cardiometabolico),
    CONSTRAINT UQ_DIM_CONTROL_CARDIOMETABOLICO_ATRIBUTOS UNIQUE (periodicidad, tipo_control, unidad_medida, origen_resultado, estado_validacion)
);
GO

-- D7. DIM_META: Catálogo único (sin filas repetidas) de metas por factor y periodicidad.
CREATE TABLE [dbo].[DIM_META] (
    key_meta           INT IDENTITY(1, 1) NOT NULL,
    tipo_meta          NVARCHAR(20) NOT NULL,  -- SECCION_FISICA, CONTROL_SOCIAL, CARDIOMETABOLICA, SIN_META
    periodicidad       NVARCHAR(15) NOT NULL,  -- SEMANAL, MENSUAL, NO_APLICA
    criterio_meta      NVARCHAR(100) NULL,
    unidad             NVARCHAR(20) NULL,
    vigencia           BIT NULL,
    id_meta            NVARCHAR(180) NOT NULL,

    CONSTRAINT PK_DIM_META PRIMARY KEY (key_meta),
    CONSTRAINT UQ_DIM_META UNIQUE (id_meta),
    CONSTRAINT UQ_DIM_META_ATRIBUTOS UNIQUE (tipo_meta, periodicidad, criterio_meta, unidad, vigencia)
);
GO

-- ============================================================================
-- TABLAS DE HECHOS (3) - GRANULARIDAD 1-A-1 CON EL OLTP
-- ============================================================================

-- HECHO 1. FACT_SECCION_FISICA
-- Grano: 1 fila por cada registro de sesion_fisica en el OLTP (id_sesion).
CREATE TABLE [dbo].[FACT_SECCION_FISICA] (
    key_persona          INT NOT NULL,
    key_tiempo           INT NOT NULL,
    key_ubicacion        INT NOT NULL,
    key_seccion_fisica   INT NOT NULL,
    key_meta             INT NOT NULL,
    id_sesion            INT NOT NULL,
    duracion_minutos     INT NOT NULL,
    meta_minutos_semanal INT NULL,
    estado_registro      VARCHAR(20) NOT NULL,
    fecha_hora_registro  DATETIME2 NOT NULL,
    fecha_corte          DATE NOT NULL,

    CONSTRAINT FK_FISICA_PERSONA FOREIGN KEY (key_persona)
        REFERENCES [dbo].[DIM_PERSONA](key_persona),
    CONSTRAINT FK_FISICA_TIEMPO FOREIGN KEY (key_tiempo)
        REFERENCES [dbo].[DIM_TIEMPO](key_tiempo),
    CONSTRAINT FK_FISICA_UBICACION FOREIGN KEY (key_ubicacion)
        REFERENCES [dbo].[DIM_UBICACION](key_ubicacion),
    CONSTRAINT FK_FISICA_SECCION FOREIGN KEY (key_seccion_fisica)
        REFERENCES [dbo].[DIM_SECCION_FISICA](key_seccion_fisica),
    CONSTRAINT FK_FISICA_META FOREIGN KEY (key_meta)
        REFERENCES [dbo].[DIM_META](key_meta),

    CONSTRAINT PK_FACT_SECCION_FISICA PRIMARY KEY NONCLUSTERED (key_persona, key_tiempo, key_ubicacion, key_seccion_fisica, key_meta, id_sesion),
    CONSTRAINT UQ_FACT_SECCION_FISICA_SESION UNIQUE NONCLUSTERED (id_sesion),
    CONSTRAINT CK_FACT_SECCION_FISICA_MEDIDAS CHECK (
        duracion_minutos > 0 AND
        (meta_minutos_semanal IS NULL OR meta_minutos_semanal > 0)
    ),
    CONSTRAINT CK_FACT_SECCION_FISICA_ESTADO CHECK (estado_registro IN ('VALIDO', 'ANULADO'))
);
GO

CREATE CLUSTERED INDEX CX_FACT_SECCION_FISICA_FECHA
    ON [dbo].[FACT_SECCION_FISICA](fecha_hora_registro ASC, id_sesion ASC);
GO

-- HECHO 2. FACT_CONTROL_SOCIAL
-- Grano: 1 fila por cada registro de contacto_social en el OLTP (id_contacto).
CREATE TABLE [dbo].[FACT_CONTROL_SOCIAL] (
    key_persona          INT NOT NULL,
    key_tiempo           INT NOT NULL,
    key_ubicacion        INT NOT NULL,
    key_control_social   INT NOT NULL,
    key_meta             INT NOT NULL,
    id_contacto          INT NOT NULL,
    cantidad_contactos   INT NOT NULL,
    dia_aportado         TINYINT NOT NULL, -- 1 en el primer contacto válido del día; 0 en adicionales o anulados.
    meta_dias_semanal    INT NULL,
    estado_registro      VARCHAR(20) NOT NULL,
    fecha_hora_registro  DATETIME2 NOT NULL,
    fecha_corte          DATE NOT NULL,

    CONSTRAINT FK_SOCIAL_PERSONA FOREIGN KEY (key_persona)
        REFERENCES [dbo].[DIM_PERSONA](key_persona),
    CONSTRAINT FK_SOCIAL_TIEMPO FOREIGN KEY (key_tiempo)
        REFERENCES [dbo].[DIM_TIEMPO](key_tiempo),
    CONSTRAINT FK_SOCIAL_UBICACION FOREIGN KEY (key_ubicacion)
        REFERENCES [dbo].[DIM_UBICACION](key_ubicacion),
    CONSTRAINT FK_SOCIAL_CONTROL FOREIGN KEY (key_control_social)
        REFERENCES [dbo].[DIM_CONTROL_SOCIAL](key_control_social),
    CONSTRAINT FK_SOCIAL_META FOREIGN KEY (key_meta)
        REFERENCES [dbo].[DIM_META](key_meta),

    CONSTRAINT PK_FACT_CONTROL_SOCIAL PRIMARY KEY NONCLUSTERED (key_persona, key_tiempo, key_ubicacion, key_control_social, key_meta, id_contacto),
    CONSTRAINT UQ_FACT_CONTROL_SOCIAL_CONTACTO UNIQUE NONCLUSTERED (id_contacto),
    CONSTRAINT CK_FACT_CONTROL_SOCIAL_MEDIDAS CHECK (
        cantidad_contactos = 1 AND
        dia_aportado BETWEEN 0 AND 1 AND
        (meta_dias_semanal IS NULL OR meta_dias_semanal BETWEEN 1 AND 7)
    ),
    CONSTRAINT CK_FACT_CONTROL_SOCIAL_ESTADO CHECK (estado_registro IN ('VALIDO', 'ANULADO'))
);
GO

CREATE CLUSTERED INDEX CX_FACT_CONTROL_SOCIAL_FECHA
    ON [dbo].[FACT_CONTROL_SOCIAL](fecha_hora_registro ASC, id_contacto ASC);
GO

-- HECHO 3. FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES
-- Grano: 1 fila por cada registro de resultado_control en el OLTP (id_resultado).
CREATE TABLE [dbo].[FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES] (
    key_persona                  INT NOT NULL,
    key_tiempo                   INT NOT NULL,
    key_ubicacion                INT NOT NULL,
    key_control_cardiometabolico INT NOT NULL,
    key_meta                     INT NOT NULL,
    id_resultado                 INT NOT NULL,
    valor_numerico               NUMERIC(6,2) NULL,
    valor_sistolica              NUMERIC(5,1) NULL,
    valor_diastolica             NUMERIC(5,1) NULL,
    valor_meta_min               NUMERIC(6,2) NULL,
    valor_meta_max               NUMERIC(6,2) NULL,
    valor_meta_max_diast         NUMERIC(6,2) NULL,
    es_referencia                BIT NOT NULL,
    dentro_de_meta               BIT NULL,
    estado_datos                 VARCHAR(25) NOT NULL,
    fecha_medicion               DATETIME2 NOT NULL,
    fecha_corte                  DATE NOT NULL,

    CONSTRAINT FK_CONTROLES_PERSONA FOREIGN KEY (key_persona)
        REFERENCES [dbo].[DIM_PERSONA](key_persona),
    CONSTRAINT FK_CONTROLES_TIEMPO FOREIGN KEY (key_tiempo)
        REFERENCES [dbo].[DIM_TIEMPO](key_tiempo),
    CONSTRAINT FK_CONTROLES_UBICACION FOREIGN KEY (key_ubicacion)
        REFERENCES [dbo].[DIM_UBICACION](key_ubicacion),
    CONSTRAINT FK_CONTROLES_FACTOR FOREIGN KEY (key_control_cardiometabolico)
        REFERENCES [dbo].[DIM_CONTROL_CARDIOMETABOLICO](key_control_cardiometabolico),
    CONSTRAINT FK_CONTROLES_META FOREIGN KEY (key_meta)
        REFERENCES [dbo].[DIM_META](key_meta),

    CONSTRAINT PK_FACT_CONTROLES PRIMARY KEY NONCLUSTERED (key_persona, key_tiempo, key_ubicacion, key_control_cardiometabolico, key_meta, id_resultado),
    CONSTRAINT UQ_FACT_CONTROLES_RESULTADO UNIQUE NONCLUSTERED (id_resultado),
    CONSTRAINT CK_FACT_CONTROLES_ESTADO CHECK (
        estado_datos IN ('DENTRO_META','FUERA_META','SIN_META','PENDIENTE_VALIDACION')
    )
);
GO

CREATE CLUSTERED INDEX CX_FACT_CONTROLES_FECHA
    ON [dbo].[FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES](fecha_medicion ASC, id_resultado ASC);
GO

-- Índices para acelerar consultas analíticas por periodo, factor y ubicación.
CREATE INDEX IX_FISICA_PERIODO
    ON [dbo].[FACT_SECCION_FISICA](key_tiempo, key_seccion_fisica, key_ubicacion)
    INCLUDE (duracion_minutos, meta_minutos_semanal, estado_registro, fecha_corte);

CREATE INDEX IX_SOCIAL_PERIODO
    ON [dbo].[FACT_CONTROL_SOCIAL](key_tiempo, key_control_social, key_ubicacion)
    INCLUDE (cantidad_contactos, dia_aportado, meta_dias_semanal, estado_registro, fecha_corte);

CREATE INDEX IX_CONTROLES_PERIODO
    ON [dbo].[FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES](key_tiempo, key_control_cardiometabolico, key_ubicacion)
    INCLUDE (valor_numerico, valor_sistolica, valor_diastolica, dentro_de_meta, estado_datos, fecha_corte);
GO
