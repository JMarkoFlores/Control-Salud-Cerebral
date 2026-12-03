-- 00_migraciones.sql
-- Migraciones idempotentes para OLTPs creados con versiones anteriores.
-- db-init lo ejecuta siempre después de crear/verificar la base; el ETL hacia
-- BigQuery (etl/src/schemas.ts) lee ubicacion.ciudad como campo REQUIRED.
-- Cada bloque comprueba el estado antes de actuar, así que es seguro repetirlo.

USE [prevencion_cognitiva_oltp];
GO

-- ---------------------------------------------------------------------------
-- M1. ubicacion.ciudad (commit 8533412 "registrar ciudad en OLTP")
--     El CREATE TABLE original no la incluía; el ETL ya la lee.
-- ---------------------------------------------------------------------------
IF COL_LENGTH('dbo.ubicacion', 'ciudad') IS NULL
BEGIN
    PRINT '[migracion] ubicacion: agregando columna ciudad';
    -- Se agrega como NULL y se rellena con el departamento, que es el valor
    -- que el piloto venía mostrando como ciudad. Luego pasa a NOT NULL para
    -- igualar la definición del script base.
    -- OJO: el UPDATE y el ALTER COLUMN van en otro lote (GO): el lote se compila
    -- entero y fallaría con "Invalid column name 'ciudad'" si la referencia
    -- compartiera lote con el ADD.
    ALTER TABLE dbo.ubicacion ADD ciudad VARCHAR(80) NULL;
END
ELSE
    PRINT '[migracion] ubicacion.ciudad ya existe';
GO

IF COL_LENGTH('dbo.ubicacion', 'ciudad') IS NOT NULL
BEGIN
    UPDATE dbo.ubicacion SET ciudad = departamento WHERE ciudad IS NULL;
    ALTER TABLE dbo.ubicacion ALTER COLUMN ciudad VARCHAR(80) NOT NULL;
END
GO

-- M1b. La restricción única cambió de (pais, depto, prov, distrito) a incluir
--      ciudad. Se recrea solo si la definición vigente es la antigua.
IF EXISTS (
    SELECT 1 FROM sys.key_constraints
    WHERE name = 'uq_ubicacion' AND parent_object_id = OBJECT_ID('dbo.ubicacion')
) AND COL_LENGTH('dbo.ubicacion', 'ciudad') IS NOT NULL
BEGIN
    BEGIN TRY
        ALTER TABLE dbo.ubicacion DROP CONSTRAINT uq_ubicacion;
        ALTER TABLE dbo.ubicacion ADD CONSTRAINT uq_ubicacion
            UNIQUE (pais, departamento, provincia, ciudad, distrito);
        PRINT '[migracion] uq_ubicacion recreada con ciudad';
    END TRY
    BEGIN CATCH
        PRINT '[migracion] uq_ubicacion: ' + ERROR_MESSAGE();
    END CATCH
END
GO

-- ---------------------------------------------------------------------------
-- M2. resultado_control.origen: alinear valores permitidos por cada factor
--     cardiometabólico con las opciones mostradas en la aplicación.
-- ---------------------------------------------------------------------------
IF NOT EXISTS (
    SELECT 1 FROM sys.check_constraints
    WHERE name = 'ck_resultado_origen'
      AND parent_object_id = OBJECT_ID('dbo.resultado_control')
      AND definition LIKE '%Tensiómetro en casa%'
)
BEGIN
    DECLARE @ck_origen_name SYSNAME;
    SELECT TOP 1 @ck_origen_name = cc.name
    FROM sys.check_constraints cc
    WHERE cc.parent_object_id = OBJECT_ID('dbo.resultado_control')
      AND cc.definition LIKE '%origen%';

    IF @ck_origen_name IS NOT NULL
    BEGIN
        EXEC('ALTER TABLE dbo.resultado_control DROP CONSTRAINT [' + @ck_origen_name + ']');
        PRINT '[migracion] constraint antiguo de resultado_control.origen eliminado: ' + @ck_origen_name;
    END

    UPDATE dbo.resultado_control
    SET origen = CASE
        WHEN tipo_control = 'Glucosa' AND origen IN ('Autorreporte', 'Tensiómetro en casa', 'Medición en casa') THEN 'Glucómetro en casa'
        WHEN tipo_control = 'Glucosa' AND origen = 'Laboratorio' THEN 'Examen de laboratorio'
        WHEN tipo_control = 'Presión arterial' AND origen IN ('Autorreporte', 'Glucómetro en casa', 'Medición en casa') THEN 'Tensiómetro en casa'
        WHEN tipo_control = 'Presión arterial' AND origen IN ('Laboratorio', 'Examen de laboratorio') THEN 'Consultorio médico'
        WHEN tipo_control = 'Colesterol LDL' AND origen IN ('Autorreporte', 'Glucómetro en casa', 'Tensiómetro en casa', 'Medición en casa', 'Laboratorio') THEN 'Examen de laboratorio'
        WHEN tipo_control = 'IMC' AND origen IN ('Autorreporte', 'Glucómetro en casa', 'Tensiómetro en casa') THEN 'Medición en casa'
        WHEN tipo_control = 'IMC' AND origen IN ('Laboratorio', 'Examen de laboratorio') THEN 'Consultorio médico'
        WHEN origen = 'Dispositivo' THEN 'Farmacia'
        ELSE origen
    END;

    ALTER TABLE dbo.resultado_control
        ADD CONSTRAINT ck_resultado_origen CHECK (
            (tipo_control = 'Glucosa'          AND origen IN ('Glucómetro en casa', 'Examen de laboratorio', 'Farmacia', 'Otro')) OR
            (tipo_control = 'Presión arterial' AND origen IN ('Tensiómetro en casa', 'Consultorio médico', 'Farmacia', 'Otro')) OR
            (tipo_control = 'Colesterol LDL'   AND origen IN ('Examen de laboratorio', 'Consultorio médico', 'Farmacia', 'Otro')) OR
            (tipo_control = 'IMC'              AND origen IN ('Medición en casa', 'Consultorio médico', 'Farmacia', 'Otro'))
        );
    PRINT '[migracion] ck_resultado_origen creado con orígenes por factor';
END
ELSE
    PRINT '[migracion] ck_resultado_origen por factor ya existe';
GO
