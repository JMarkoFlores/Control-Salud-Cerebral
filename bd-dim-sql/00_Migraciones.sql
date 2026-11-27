-- 00_Migraciones.sql
-- Migraciones idempotentes para bases creadas con versiones anteriores del OLTP.
-- db-init lo ejecuta ANTES de los scripts del Data Mart (02_ETL.sql lee columnas
-- que no existían en instalaciones antiguas, p. ej. ubicacion.ciudad).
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
-- M2. DIM_UBICACION.ciudad (Data Mart creado antes del cambio de ETL).
--     Respaldo por si el Data Mart sobrevive a un RESET_MART=false.
--     Sin USE: 00_Migraciones corre ANTES de 01_Crear_DataMart.sql, así que el
--     Data Mart puede no existir todavía; se califican los nombres con 3 partes.
-- ---------------------------------------------------------------------------
IF OBJECT_ID(N'[prevencion_cognitiva_mart].[dbo].[DIM_UBICACION]', N'U') IS NOT NULL
   AND NOT EXISTS (
       SELECT 1
       FROM [prevencion_cognitiva_mart].sys.columns
       WHERE object_id = OBJECT_ID(N'[prevencion_cognitiva_mart].[dbo].[DIM_UBICACION]')
         AND name = N'ciudad'
   )
BEGIN
    PRINT '[migracion] DIM_UBICACION: agregando columna ciudad';
    ALTER TABLE [prevencion_cognitiva_mart].[dbo].[DIM_UBICACION] ADD ciudad NVARCHAR(80) NULL;
END
GO
