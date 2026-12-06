-- =============================================================================
-- SCRIPT CONSOLIDADO DE BASE TRANSACCIONAL (SQL SERVER / T-SQL)
-- Orden: creación de tablas y relaciones; carga idempotente de datos de demostración.
-- La definición contiene el esquema vigente; no ejecuta migraciones.
-- =============================================================================

-- SECCIÓN 1: CREACIÓN DE BASE DE DATOS, TABLAS, ÍNDICES Y RELACIONES
-- =============================================================================
-- SCRIPT FINAL COMPLETO DESDE CERO (SQL SERVER / T-SQL)
-- Base de Datos Transaccional: prevencion_cognitiva_oltp (17 Tablas)
-- Proyecto: Prevención del Deterioro Cognitivo mediante Hábitos Diarios (G1)
-- =============================================================================

IF DB_ID('prevencion_cognitiva_oltp') IS NULL
BEGIN
    CREATE DATABASE prevencion_cognitiva_oltp;
END
GO

USE prevencion_cognitiva_oltp;
GO

-- -----------------------------------------------------------------------------
-- 1. UBICACION (Ámbito geográfico y piloto en Trujillo)
-- -----------------------------------------------------------------------------
CREATE TABLE ubicacion (
    ubicacion_id INT IDENTITY(1,1) PRIMARY KEY,
    pais         VARCHAR(60) NOT NULL DEFAULT 'Perú',
    departamento VARCHAR(80) NOT NULL,
    provincia    VARCHAR(80) NOT NULL,
    ciudad       VARCHAR(80) NOT NULL,
    distrito     VARCHAR(80) NOT NULL,
    CONSTRAINT uq_ubicacion UNIQUE (pais, departamento, provincia, ciudad, distrito)
);
GO


-- -----------------------------------------------------------------------------
-- 2. PERSONA (Titular del seguimiento: 30 a 65 años)
-- -----------------------------------------------------------------------------
CREATE TABLE persona (
    persona_id       INT IDENTITY(1,1) PRIMARY KEY,
    codigo_interno   VARCHAR(20) NOT NULL UNIQUE, -- Ej. P-001 (anonimización TRA-02)
    nombres          VARCHAR(100) NOT NULL,
    apellidos        VARCHAR(100) NOT NULL,
    fecha_nacimiento DATE NOT NULL,
    sexo             CHAR(1) CHECK (sexo IN ('M', 'F', 'O')),
    ubicacion_id     INT NOT NULL REFERENCES ubicacion(ubicacion_id),
    fecha_alta       DATETIME2 NOT NULL DEFAULT GETDATE(),
    activo           BIT NOT NULL DEFAULT 1
);
GO


-- -----------------------------------------------------------------------------
-- 3. CUENTA_ROL (Login único Web/Android y permisos por rol - TRA-02)
-- -----------------------------------------------------------------------------
CREATE TABLE cuenta_rol (
    cuenta_id          INT IDENTITY(1,1) PRIMARY KEY,
    persona_titular_id INT NOT NULL REFERENCES persona(persona_id),
    correo_acceso      VARCHAR(120) NOT NULL UNIQUE,
    password_hash      VARCHAR(255) NOT NULL,
    rol                VARCHAR(20) NOT NULL CHECK (rol IN ('TITULAR', 'ADMIN')),
    autorizado         BIT NOT NULL DEFAULT 1,
    nombre_contacto    VARCHAR(100) NULL,
    parentesco         VARCHAR(50) NULL,
    fecha_inicio       DATE NOT NULL DEFAULT CAST(GETDATE() AS DATE),
    fecha_fin          DATE NULL
);
GO


-- -----------------------------------------------------------------------------
-- 4. META_SEMANAL (Metas de actividad y contacto con control de versiones)
-- -----------------------------------------------------------------------------
CREATE TABLE meta_semanal (
    meta_id        INT IDENTITY(1,1) PRIMARY KEY,
    persona_id     INT NOT NULL REFERENCES persona(persona_id),
    habito         VARCHAR(25) NOT NULL CHECK (habito IN ('ACTIVIDAD_FISICA', 'CONTACTO_SOCIAL')),
    inicio_semana  DATE NOT NULL, -- Lunes de la semana
    valor_meta     INT NOT NULL CHECK (valor_meta > 0),
    unidad         VARCHAR(20) NOT NULL CHECK (unidad IN ('MINUTOS', 'DIAS')),
    version_meta   INT NOT NULL DEFAULT 1,
    origen_meta    VARCHAR(30) NOT NULL CHECK (origen_meta IN ('PERSONAL', 'PROFESIONAL_SALUD', 'ACORDADA')),
    vigente        BIT NOT NULL DEFAULT 1,
    fecha_registro DATETIME2 NOT NULL DEFAULT GETDATE(),
    CONSTRAINT uq_meta_version UNIQUE (persona_id, habito, inicio_semana, version_meta),
    CONSTRAINT ck_meta_coherencia CHECK (
        (habito = 'ACTIVIDAD_FISICA' AND unidad = 'MINUTOS' AND valor_meta > 0) OR
        (habito = 'CONTACTO_SOCIAL'  AND unidad = 'DIAS'    AND valor_meta BETWEEN 1 AND 7)
    )
);
GO


CREATE UNIQUE INDEX uq_meta_semanal_vigente
    ON meta_semanal (persona_id, habito, inicio_semana)
    WHERE vigente = 1;
GO

-- -----------------------------------------------------------------------------
-- 5. SESION_FISICA (Registro diario de actividad física)
-- -----------------------------------------------------------------------------
CREATE TABLE sesion_fisica (
    sesion_id        INT IDENTITY(1,1) PRIMARY KEY,
    persona_id       INT NOT NULL REFERENCES persona(persona_id),
    fecha_hora       DATETIME2 NOT NULL,
    tipo_actividad   VARCHAR(40) NOT NULL CHECK (tipo_actividad IN ('Caminata parque', 'Caminata ciudad', 'Ejercicio en casa', 'Gimnasio', 'Fútbol', 'Natación', 'Vóley', 'Otro')),
    duracion_minutos INT NOT NULL CHECK (duracion_minutos > 0),
    origen           VARCHAR(25) NOT NULL CHECK (origen IN ('Autorreporte', 'Dispositivo', 'Otro')),
    estado           VARCHAR(20) NOT NULL DEFAULT 'VALIDO' CHECK (estado IN ('VALIDO', 'ANULADO'))
);
GO


-- -----------------------------------------------------------------------------
-- 6. CONTACTO_SOCIAL (Registro diario de interacciones sociales)
-- -----------------------------------------------------------------------------
CREATE TABLE contacto_social (
    contacto_id INT IDENTITY(1,1) PRIMARY KEY,
    persona_id  INT NOT NULL REFERENCES persona(persona_id),
    fecha_hora  DATETIME2 NOT NULL,
    modalidad   VARCHAR(40) NOT NULL CHECK (modalidad IN ('Llamadas', 'Visita familiar', 'Conversación presencial', 'Videollamada', 'Otro')),
    origen      VARCHAR(25) NOT NULL CHECK (origen IN ('Autorreporte', 'Dispositivo', 'Otro')),
    estado      VARCHAR(20) NOT NULL DEFAULT 'VALIDO' CHECK (estado IN ('VALIDO', 'ANULADO'))
);
GO


-- -----------------------------------------------------------------------------
-- 7. CONFIRMACION_DIARIA (Distingue 0% confirmado vs. Datos pendientes)
-- -----------------------------------------------------------------------------
CREATE TABLE confirmacion_diaria (
    confirmacion_id     INT IDENTITY(1,1) PRIMARY KEY,
    persona_id          INT NOT NULL REFERENCES persona(persona_id),
    fecha               DATE NOT NULL,
    habito              VARCHAR(25) NOT NULL CHECK (habito IN ('ACTIVIDAD_FISICA', 'CONTACTO_SOCIAL')),
    estado_confirmacion VARCHAR(30) NOT NULL CHECK (estado_confirmacion IN ('CONFIRMADO_CON_REGISTRO', 'CONFIRMADO_SIN_ACTIVIDAD', 'PENDIENTE')),
    fecha_confirmacion  DATETIME2 NULL,
    CONSTRAINT uq_confirmacion_diaria UNIQUE (persona_id, fecha, habito)
);
GO


-- -----------------------------------------------------------------------------
-- 8. CONTROL_PROGRAMADO (Agenda mensual de factores cardiometabólicos)
-- -----------------------------------------------------------------------------
CREATE TABLE control_programado (
    control_id           INT IDENTITY(1,1) PRIMARY KEY,
    persona_id           INT NOT NULL REFERENCES persona(persona_id),
    tipo_control         VARCHAR(30) NOT NULL CHECK (tipo_control IN ('Presión arterial', 'Glucosa', 'Colesterol LDL', 'IMC')),
    mes_periodo          DATE NOT NULL, -- Primer día del mes (ej. 2026-11-01)
    fecha_prevista       DATE NOT NULL,
    criterio_meta_texto  VARCHAR(80) NOT NULL,
    valor_meta_min       NUMERIC(6,2) NULL, -- Para rangos completos (ej. IMC 18.5-24.9)
    valor_meta_max       NUMERIC(6,2) NULL,
    valor_meta_max_diast NUMERIC(6,2) NULL, -- Solo para presión diastólica
    unidad               VARCHAR(20) NOT NULL,
    vigente              BIT NOT NULL DEFAULT 1,
    CONSTRAINT uq_control_mes UNIQUE (persona_id, tipo_control, mes_periodo)
);
GO


-- -----------------------------------------------------------------------------
-- 9. RESULTADO_CONTROL (Mediciones clínicas: con control previsto o sin meta)
-- -----------------------------------------------------------------------------
CREATE TABLE resultado_control (
    resultado_id     INT IDENTITY(1,1) PRIMARY KEY,
    control_id       INT NULL REFERENCES control_programado(control_id), -- NULL si se registra sin meta
    persona_id       INT NOT NULL REFERENCES persona(persona_id),
    tipo_control     VARCHAR(30) NOT NULL CHECK (tipo_control IN ('Presión arterial', 'Glucosa', 'Colesterol LDL', 'IMC')),
    fecha_medicion   DATETIME2 NOT NULL,
    valor_numerico   NUMERIC(6,2) NULL, -- Glucosa, LDL, IMC
    valor_sistolica  NUMERIC(5,1) NULL, -- Presión arterial (sistólica)
    valor_diastolica NUMERIC(5,1) NULL, -- Presión arterial (diastólica)
    unidad           VARCHAR(20) NOT NULL,
    origen           VARCHAR(25) NOT NULL,
    validado         BIT NOT NULL DEFAULT 1,
    es_referencia    BIT NOT NULL DEFAULT 0,
    dentro_de_meta   BIT NULL, -- NULL si no tiene meta asociada
    CONSTRAINT ck_resultado_tipo_valor CHECK (
        (tipo_control = 'Presión arterial' AND valor_sistolica IS NOT NULL AND valor_diastolica IS NOT NULL) OR
        (tipo_control <> 'Presión arterial' AND valor_numerico IS NOT NULL)
    ),
    CONSTRAINT ck_resultado_origen CHECK (
        (tipo_control = 'Glucosa'          AND origen IN ('Glucómetro en casa', 'Examen de laboratorio', 'Farmacia', 'Otro')) OR
        (tipo_control = 'Presión arterial' AND origen IN ('Tensiómetro en casa', 'Consultorio médico', 'Farmacia', 'Otro')) OR
        (tipo_control = 'Colesterol LDL'   AND origen IN ('Examen de laboratorio', 'Consultorio médico', 'Farmacia', 'Otro')) OR
        (tipo_control = 'IMC'              AND origen IN ('Medición en casa', 'Consultorio médico', 'Farmacia', 'Otro'))
    )
);
GO


CREATE UNIQUE INDEX uq_resultado_referencia
    ON resultado_control (control_id)
    WHERE es_referencia = 1 AND control_id IS NOT NULL;
GO

-- -----------------------------------------------------------------------------
-- 10. REGLA_ALERTA (Catálogo de reglas automáticas de seguimiento)
-- -----------------------------------------------------------------------------
CREATE TABLE regla_alerta (
    regla_id        INT IDENTITY(1,1) PRIMARY KEY,
    codigo_regla    VARCHAR(30) NOT NULL UNIQUE,
    nombre_regla    VARCHAR(100) NOT NULL,
    version_regla   VARCHAR(10) NOT NULL DEFAULT '1.0',
    frecuencia      VARCHAR(20) NOT NULL CHECK (frecuencia IN ('DIARIA', 'SEMANAL', 'MENSUAL')),
    tipo_activacion VARCHAR(40) NOT NULL,
    activa          BIT NOT NULL DEFAULT 1
);
GO


-- -----------------------------------------------------------------------------
-- 11. EJECUCION_REGLA (Auditoría de ejecuciones del motor de alertas)
-- -----------------------------------------------------------------------------
CREATE TABLE ejecucion_regla (
    ejecucion_id      INT IDENTITY(1,1) PRIMARY KEY,
    regla_id          INT NOT NULL REFERENCES regla_alerta(regla_id),
    fecha_ejecucion   DATETIME2 NOT NULL DEFAULT GETDATE(),
    resultado_estado  VARCHAR(20) NOT NULL CHECK (resultado_estado IN ('EXITOSO', 'ERROR')),
    alertas_generadas INT NOT NULL DEFAULT 0
);
GO


-- -----------------------------------------------------------------------------
-- 12. ALERTA (Bandeja de alertas sin duplicados - ALE-01)
-- -----------------------------------------------------------------------------
CREATE TABLE alerta (
    alerta_id              INT IDENTITY(1,1) PRIMARY KEY,
    persona_id             INT NOT NULL REFERENCES persona(persona_id),
    regla_id               INT NOT NULL REFERENCES regla_alerta(regla_id),
    ejecucion_id           INT NOT NULL REFERENCES ejecucion_regla(ejecucion_id),
    tipo_seguimiento       VARCHAR(30) NOT NULL CHECK (tipo_seguimiento IN ('ACTIVIDAD_FISICA', 'CONTACTO_SOCIAL', 'CONTROL_CARDIOMETABOLICO')),
    control_id             INT NULL REFERENCES control_programado(control_id),
    control_id_unico       AS ISNULL(control_id, 0) PERSISTED,
    periodo_referencia     VARCHAR(20) NOT NULL,
    motivo                 VARCHAR(60) NOT NULL CHECK (motivo IN ('Dato sin confirmar', 'Meta semanal sin alcanzar', 'Control vencido sin resultado', 'Motivación diaria')),
    mensaje                VARCHAR(250) NULL,
    destinatario_cuenta_id INT NOT NULL REFERENCES cuenta_rol(cuenta_id),
    rol_destinatario       VARCHAR(20) NOT NULL CHECK (rol_destinatario IN ('TITULAR', 'ADMIN')),
    estado                 VARCHAR(20) NOT NULL DEFAULT 'PENDIENTE' CHECK (estado IN ('PENDIENTE', 'ATENDIDA', 'CERRADA')),
    fecha_emision          DATETIME2 NOT NULL DEFAULT GETDATE(),
    fecha_atencion         DATETIME2 NULL
);
GO


CREATE UNIQUE INDEX uq_alerta_unica
    ON alerta (persona_id, regla_id, tipo_seguimiento, control_id_unico, periodo_referencia, destinatario_cuenta_id);
GO


-- -----------------------------------------------------------------------------
-- 13. EVALUACION_SALUD_CEREBRAL (Puntaje de salud cerebral del tablero)
-- -----------------------------------------------------------------------------
CREATE TABLE evaluacion_salud_cerebral (
    evaluacion_id            INT IDENTITY(1,1) PRIMARY KEY,
    persona_id               INT NOT NULL REFERENCES persona(persona_id),
    fecha_evaluacion         DATETIME2 NOT NULL DEFAULT GETDATE(),
    periodo_referencia       VARCHAR(20) NOT NULL,
    puntaje_total            NUMERIC(5,2) NOT NULL CHECK (puntaje_total BETWEEN 0 AND 100),
    puntaje_actividad        NUMERIC(5,2) NOT NULL CHECK (puntaje_actividad BETWEEN 0 AND 100),
    puntaje_social           NUMERIC(5,2) NOT NULL CHECK (puntaje_social BETWEEN 0 AND 100),
    puntaje_cardiometabolico NUMERIC(5,2) NOT NULL CHECK (puntaje_cardiometabolico BETWEEN 0 AND 100),
    categoria_riesgo         VARCHAR(20) NOT NULL CHECK (categoria_riesgo IN ('BAJO', 'MODERADO', 'ALTO')),
    version_algoritmo        VARCHAR(20) NOT NULL DEFAULT 'v1.0'
);
GO

CREATE UNIQUE INDEX uq_evaluacion_persona_periodo
    ON evaluacion_salud_cerebral (persona_id, periodo_referencia);
GO


-- -----------------------------------------------------------------------------
-- 14. SIMULACION_RIESGO (Simulaciones interactivas a 10 y 20 años)
-- -----------------------------------------------------------------------------
CREATE TABLE simulacion_riesgo (
    simulacion_id            INT IDENTITY(1,1) PRIMARY KEY,
    persona_id               INT NOT NULL REFERENCES persona(persona_id),
    evaluacion_base_id       INT NULL REFERENCES evaluacion_salud_cerebral(evaluacion_id),
    nombre_escenario         VARCHAR(80) NOT NULL,
    minutos_simulados_sem    INT NOT NULL CHECK (minutos_simulados_sem >= 0),
    dias_contacto_simulados  INT NOT NULL CHECK (dias_contacto_simulados BETWEEN 0 AND 7),
    factores_controlados_sim INT NOT NULL CHECK (factores_controlados_sim BETWEEN 0 AND 4),
    puntaje_proyectado       NUMERIC(5,2) NOT NULL CHECK (puntaje_proyectado BETWEEN 0 AND 100),
    riesgo_10_anios_pct      NUMERIC(5,2) NOT NULL CHECK (riesgo_10_anios_pct BETWEEN 0 AND 100),
    riesgo_20_anios_pct      NUMERIC(5,2) NOT NULL CHECK (riesgo_20_anios_pct BETWEEN 0 AND 100),
    fecha_simulacion         DATETIME2 NOT NULL DEFAULT GETDATE()
);
GO


-- -----------------------------------------------------------------------------
-- 15. RECORDATORIO (Avisos configurables y pausables por el usuario)
-- -----------------------------------------------------------------------------
CREATE TABLE recordatorio (
    recordatorio_id     INT IDENTITY(1,1) PRIMARY KEY,
    persona_id          INT NOT NULL REFERENCES persona(persona_id),
    tipo_aviso          VARCHAR(30) NOT NULL CHECK (tipo_aviso IN ('ACTIVIDAD_FISICA', 'CONTACTO_SOCIAL', 'CONTROL_SALUD', 'CONFIRMACION_DIARIA')),
    hora_programada     TIME NOT NULL,
    dias_semana         VARCHAR(25) NOT NULL DEFAULT 'L,M,X,J,V,S,D',
    estado              VARCHAR(15) NOT NULL DEFAULT 'ACTIVO' CHECK (estado IN ('ACTIVO', 'PAUSADO')),
    destino_tipo        VARCHAR(30) NOT NULL CHECK (destino_tipo IN ('REGISTRO_ACTIVIDAD', 'REGISTRO_CONTACTO', 'CONFIRMACION_DIARIA', 'CONTROL_PROGRAMADO', 'META_SEMANAL')),
    destino_registro_id INT NULL,
    fecha_creacion      DATETIME2 NOT NULL DEFAULT GETDATE()
);
GO


-- -----------------------------------------------------------------------------
-- 16. CATALOGO_LOGRO (Definición de logros de la aplicación)
-- -----------------------------------------------------------------------------
CREATE TABLE catalogo_logro (
    logro_id     INT IDENTITY(1,1) PRIMARY KEY,
    codigo_logro VARCHAR(40) NOT NULL UNIQUE,
    nombre       VARCHAR(80) NOT NULL,
    descripcion  VARCHAR(200) NOT NULL,
    activo       BIT NOT NULL DEFAULT 1
);
GO


-- -----------------------------------------------------------------------------
-- 17. LOGRO_OBTENIDO (Historial de logros: máximo 1 vez por persona y periodo)
-- -----------------------------------------------------------------------------
CREATE TABLE logro_obtenido (
    logro_obtenido_id  INT IDENTITY(1,1) PRIMARY KEY,
    persona_id         INT NOT NULL REFERENCES persona(persona_id),
    logro_id           INT NOT NULL REFERENCES catalogo_logro(logro_id),
    periodo_referencia VARCHAR(20) NOT NULL,
    fecha_obtencion    DATETIME2 NOT NULL DEFAULT GETDATE(),
    CONSTRAINT uq_logro_persona_periodo UNIQUE (persona_id, logro_id, periodo_referencia)
);
GO

--CREATE UNIQUE INDEX uq_evaluacion_persona_periodo
--    ON evaluacion_salud_cerebral (persona_id, periodo_referencia);
--GO
-- =============================================================================
-- SECCIÓN 2: SEED IDEMPOTENTE DE DATOS DE DEMOSTRACIÓN
-- Ejecutar solo en entornos donde se permitan datos y cuentas demo.
-- =============================================================================
-- =============================================================================
-- SCRIPT DE INICIALIZACIÓN Y SEED DE DATOS (SQL SERVER)
-- Base de Datos: prevencion_cognitiva_oltp
-- Proyecto: Prevención del Deterioro Cognitivo mediante Hábitos Diarios (G1)
-- =============================================================================

USE prevencion_cognitiva_oltp;
GO

SET NOCOUNT ON;

-- -----------------------------------------------------------------------------
-- 1. UBICACION (Distritos del Piloto en la ciudad de Trujillo, Perú)
-- -----------------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM ubicacion WHERE distrito = 'Trujillo')
BEGIN
    INSERT INTO ubicacion (pais, departamento, provincia, ciudad, distrito) VALUES
    ('Perú', 'La Libertad', 'Trujillo', 'Trujillo', 'Trujillo'),
    ('Perú', 'La Libertad', 'Trujillo', 'Trujillo', 'Víctor Larco Herrera'),
    ('Perú', 'La Libertad', 'Trujillo', 'Trujillo', 'Huanchaco'),
    ('Perú', 'La Libertad', 'Trujillo', 'Trujillo', 'La Esperanza'),
    ('Perú', 'La Libertad', 'Trujillo', 'Trujillo', 'El Porvenir'),
    ('Perú', 'La Libertad', 'Trujillo', 'Trujillo', 'Moche');
END
GO

-- -----------------------------------------------------------------------------
-- 2. PERSONA (Titulares del piloto 30-65 años y administrador)
-- -----------------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM persona WHERE codigo_interno = 'P-000')
BEGIN
    INSERT INTO persona (codigo_interno, nombres, apellidos, fecha_nacimiento, sexo, ubicacion_id, activo)
    VALUES ('P-000', 'Administrador', 'Sistema Piloto', '1985-01-01', 'M', 1, 1);
END
GO

IF NOT EXISTS (SELECT 1 FROM persona WHERE codigo_interno = 'P-001')
BEGIN
    INSERT INTO persona (codigo_interno, nombres, apellidos, fecha_nacimiento, sexo, ubicacion_id, activo)
    VALUES ('P-001', 'Carlos Alberto', 'Mendoza Díaz', '1976-05-14', 'M', 1, 1);
END
GO

IF NOT EXISTS (SELECT 1 FROM persona WHERE codigo_interno = 'P-002')
BEGIN
    INSERT INTO persona (codigo_interno, nombres, apellidos, fecha_nacimiento, sexo, ubicacion_id, activo)
    VALUES ('P-002', 'María Elena', 'Flores Ramos', '1968-09-20', 'F', 2, 1);
END
GO

IF NOT EXISTS (SELECT 1 FROM persona WHERE codigo_interno = 'P-003')
BEGIN
    INSERT INTO persona (codigo_interno, nombres, apellidos, fecha_nacimiento, sexo, ubicacion_id, activo)
    VALUES ('P-003', 'Jorge Luis', 'Paredes Quispe', '1982-11-03', 'M', 3, 1);
END
GO

-- -----------------------------------------------------------------------------
-- 3. CUENTA_ROL (Credenciales con bcrypt real para los 3 roles)
-- Contraseñas de prueba:
-- Admin:        admin@saludcerebral.pe    / Admin123!
-- Titular:      carlos.mendoza@gmail.com  / Titular123!
-- Titular 2:    maria.flores@gmail.com    / Titular123!
-- -----------------------------------------------------------------------------
DECLARE @id_admin INT = (SELECT persona_id FROM persona WHERE codigo_interno = 'P-000');
DECLARE @id_carlos INT = (SELECT persona_id FROM persona WHERE codigo_interno = 'P-001');
DECLARE @id_maria INT = (SELECT persona_id FROM persona WHERE codigo_interno = 'P-002');

IF NOT EXISTS (SELECT 1 FROM cuenta_rol WHERE correo_acceso = 'admin@saludcerebral.pe')
BEGIN
    INSERT INTO cuenta_rol (persona_titular_id, correo_acceso, password_hash, rol, autorizado, nombre_contacto, parentesco)
    VALUES (@id_admin, 'admin@saludcerebral.pe', '$2a$10$5TDbp.kVFBjHmmHaGak7s.lWe8KsOSuKFzBW2SmSKrP2T5IRJzchS', 'ADMIN', 1, 'Administrador Central', 'Equipo G1');
END

IF NOT EXISTS (SELECT 1 FROM cuenta_rol WHERE correo_acceso = 'carlos.mendoza@gmail.com')
BEGIN
    INSERT INTO cuenta_rol (persona_titular_id, correo_acceso, password_hash, rol, autorizado, nombre_contacto, parentesco)
    VALUES (@id_carlos, 'carlos.mendoza@gmail.com', '$2a$10$dfELO2aC5ihKj.HizwrUY.DqwX2KTD7l6SDMKRvwRbbhZFbrmzBda', 'TITULAR', 1, 'Carlos Mendoza', 'Titular');
END

IF NOT EXISTS (SELECT 1 FROM cuenta_rol WHERE correo_acceso = 'maria.flores@gmail.com')
BEGIN
    INSERT INTO cuenta_rol (persona_titular_id, correo_acceso, password_hash, rol, autorizado, nombre_contacto, parentesco)
    VALUES (@id_maria, 'maria.flores@gmail.com', '$2a$10$dfELO2aC5ihKj.HizwrUY.DqwX2KTD7l6SDMKRvwRbbhZFbrmzBda', 'TITULAR', 1, 'María Flores', 'Titular');
END
GO

-- -----------------------------------------------------------------------------
-- 4. REGLA_ALERTA (Catálogo de reglas de seguimiento y motivación)
-- -----------------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM regla_alerta WHERE codigo_regla = 'REG-01')
    INSERT INTO regla_alerta (codigo_regla, nombre_regla, version_regla, frecuencia, tipo_activacion, activa)
    VALUES ('REG-01', 'Dato de hábito sin confirmar', '1.0', 'DIARIA', 'VERIFICACION_DIARIA_HABITOS', 1);

IF NOT EXISTS (SELECT 1 FROM regla_alerta WHERE codigo_regla = 'REG-02')
    INSERT INTO regla_alerta (codigo_regla, nombre_regla, version_regla, frecuencia, tipo_activacion, activa)
    VALUES ('REG-02', 'Meta semanal sin alcanzar al cierre', '1.0', 'SEMANAL', 'CIERRE_SEMANAL_DOMINGO', 1);

IF NOT EXISTS (SELECT 1 FROM regla_alerta WHERE codigo_regla = 'REG-03')
    INSERT INTO regla_alerta (codigo_regla, nombre_regla, version_regla, frecuencia, tipo_activacion, activa)
    VALUES ('REG-03', 'Control cardiometabólico vencido sin resultado', '1.0', 'MENSUAL', 'VENCIMIENTO_CONTROL_MENSUAL', 1);

IF NOT EXISTS (SELECT 1 FROM regla_alerta WHERE codigo_regla = 'REG-04')
    INSERT INTO regla_alerta (codigo_regla, nombre_regla, version_regla, frecuencia, tipo_activacion, activa)
    VALUES ('REG-04', 'Motivación diaria de hábito', '1.0', 'DIARIA', 'MOTIVACION_DIARIA_PROACTIVA', 1);
GO

-- -----------------------------------------------------------------------------
-- 5. CATALOGO_LOGRO (Medallas del sistema para adultos 30-65)
-- -----------------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM catalogo_logro WHERE codigo_logro = 'LOG-01')
    INSERT INTO catalogo_logro (codigo_logro, nombre, descripcion, activo)
    VALUES ('LOG-01', 'Primer Paso Activo', 'Registraste tu primera sesión de actividad física válida en el piloto.', 1);

IF NOT EXISTS (SELECT 1 FROM catalogo_logro WHERE codigo_logro = 'LOG-02')
    INSERT INTO catalogo_logro (codigo_logro, nombre, descripcion, activo)
    VALUES ('LOG-02', 'Semana Dorada Física', 'Completaste el 100% o más de tu meta semanal de minutos de ejercicio.', 1);

IF NOT EXISTS (SELECT 1 FROM catalogo_logro WHERE codigo_logro = 'LOG-03')
    INSERT INTO catalogo_logro (codigo_logro, nombre, descripcion, activo)
    VALUES ('LOG-03', 'Vínculo Social Constante', 'Cumpliste tu meta semanal de días con interacción social significativa.', 1);

IF NOT EXISTS (SELECT 1 FROM catalogo_logro WHERE codigo_logro = 'LOG-04')
    INSERT INTO catalogo_logro (codigo_logro, nombre, descripcion, activo)
    VALUES ('LOG-04', 'Corazón y Mente Protegidos', 'Registraste todos tus controles cardiometabólicos del mes dentro de la meta.', 1);

IF NOT EXISTS (SELECT 1 FROM catalogo_logro WHERE codigo_logro = 'LOG-05')
    INSERT INTO catalogo_logro (codigo_logro, nombre, descripcion, activo)
    VALUES ('LOG-05', 'Constancia Trujillana', 'Confirmaste 7 días completos sin dejar pendientes en la semana.', 1);

IF NOT EXISTS (SELECT 1 FROM catalogo_logro WHERE codigo_logro = 'LOG-06')
    INSERT INTO catalogo_logro (codigo_logro, nombre, descripcion, activo)
    VALUES ('LOG-06', 'Puntaje de Excelencia', 'Alcanzaste un Puntaje de Salud Cerebral superior a 80 puntos.', 1);
GO

-- -----------------------------------------------------------------------------
-- 6. METAS SEMANALES INICIALES PARA P-001 (Semana actual)
-- -----------------------------------------------------------------------------
DECLARE @id_carlos_meta INT = (SELECT persona_id FROM persona WHERE codigo_interno = 'P-001');
DECLARE @lunes_actual DATE = DATEADD(day, 1 - DATEPART(dw, GETDATE()), CAST(GETDATE() AS DATE));
-- Ajustar lunes si SQL Server tiene DATEFIRST diferente
IF DATEPART(dw, @lunes_actual) <> 2
BEGIN
    SET @lunes_actual = DATEADD(day, - ((DATEPART(dw, GETDATE()) + 5) % 7), CAST(GETDATE() AS DATE));
END

IF NOT EXISTS (SELECT 1 FROM meta_semanal WHERE persona_id = @id_carlos_meta AND habito = 'ACTIVIDAD_FISICA' AND inicio_semana = @lunes_actual)
BEGIN
    INSERT INTO meta_semanal (persona_id, habito, inicio_semana, valor_meta, unidad, version_meta, origen_meta, vigente)
    VALUES (@id_carlos_meta, 'ACTIVIDAD_FISICA', @lunes_actual, 150, 'MINUTOS', 1, 'ACORDADA', 1);
END

IF NOT EXISTS (SELECT 1 FROM meta_semanal WHERE persona_id = @id_carlos_meta AND habito = 'CONTACTO_SOCIAL' AND inicio_semana = @lunes_actual)
BEGIN
    INSERT INTO meta_semanal (persona_id, habito, inicio_semana, valor_meta, unidad, version_meta, origen_meta, vigente)
    VALUES (@id_carlos_meta, 'CONTACTO_SOCIAL', @lunes_actual, 3, 'DIAS', 1, 'ACORDADA', 1);
END
GO

-- -----------------------------------------------------------------------------
-- 7. CONTROLES PROGRAMADOS DEL MES (P-001)
-- -----------------------------------------------------------------------------
DECLARE @id_carlos_ctrl INT = (SELECT persona_id FROM persona WHERE codigo_interno = 'P-001');
DECLARE @primer_dia_mes DATE = DATEFROMPARTS(YEAR(GETDATE()), MONTH(GETDATE()), 1);
DECLARE @fecha_prevista DATE = DATEFROMPARTS(YEAR(GETDATE()), MONTH(GETDATE()), 20);

IF NOT EXISTS (SELECT 1 FROM control_programado WHERE persona_id = @id_carlos_ctrl AND tipo_control = 'Presión arterial' AND mes_periodo = @primer_dia_mes)
BEGIN
    INSERT INTO control_programado (persona_id, tipo_control, mes_periodo, fecha_prevista, criterio_meta_texto, valor_meta_max, valor_meta_max_diast, unidad, vigente)
    VALUES (@id_carlos_ctrl, 'Presión arterial', @primer_dia_mes, @fecha_prevista, '<= 120/80 mmHg', 120.0, 80.0, 'mmHg', 1);
END

IF NOT EXISTS (SELECT 1 FROM control_programado WHERE persona_id = @id_carlos_ctrl AND tipo_control = 'Glucosa' AND mes_periodo = @primer_dia_mes)
BEGIN
    INSERT INTO control_programado (persona_id, tipo_control, mes_periodo, fecha_prevista, criterio_meta_texto, valor_meta_min, valor_meta_max, unidad, vigente)
    VALUES (@id_carlos_ctrl, 'Glucosa', @primer_dia_mes, @fecha_prevista, '70 - 100 mg/dL', 70.0, 100.0, 'mg/dL', 1);
END

IF NOT EXISTS (SELECT 1 FROM control_programado WHERE persona_id = @id_carlos_ctrl AND tipo_control = 'Colesterol LDL' AND mes_periodo = @primer_dia_mes)
BEGIN
    INSERT INTO control_programado (persona_id, tipo_control, mes_periodo, fecha_prevista, criterio_meta_texto, valor_meta_max, unidad, vigente)
    VALUES (@id_carlos_ctrl, 'Colesterol LDL', @primer_dia_mes, @fecha_prevista, '< 100 mg/dL', 100.0, 'mg/dL', 1);
END

IF NOT EXISTS (SELECT 1 FROM control_programado WHERE persona_id = @id_carlos_ctrl AND tipo_control = 'IMC' AND mes_periodo = @primer_dia_mes)
BEGIN
    INSERT INTO control_programado (persona_id, tipo_control, mes_periodo, fecha_prevista, criterio_meta_texto, valor_meta_min, valor_meta_max, unidad, vigente)
    VALUES (@id_carlos_ctrl, 'IMC', @primer_dia_mes, @fecha_prevista, '18.5 - 24.9 kg/m²', 18.5, 24.9, 'kg/m²', 1);
END
GO

-- -----------------------------------------------------------------------------
-- 8. DATOS DE DEMOSTRACIÓN PARA EL DASHBOARD BI
-- Genera 6 semanas (5 cerradas + la actual) y 2 meses (anterior + actual) para
-- Carlos, María y Jorge. Así el dashboard tiene periodos cerrados con metas,
-- actividad/contacto, confirmaciones y resultados cardiometabólicos.
-- Es idempotente: cada INSERT evita duplicados con NOT EXISTS.
-- -----------------------------------------------------------------------------
DECLARE @id_carlos_demo INT = (SELECT persona_id FROM persona WHERE codigo_interno = 'P-001');
DECLARE @id_maria_demo  INT = (SELECT persona_id FROM persona WHERE codigo_interno = 'P-002');
DECLARE @id_jorge_demo  INT = (SELECT persona_id FROM persona WHERE codigo_interno = 'P-003');
DECLARE @lunes_demo DATE = DATETRUNC(ISO_WEEK, CAST(GETDATE() AS DATE));
DECLARE @primer_dia_demo DATE = DATEFROMPARTS(YEAR(GETDATE()), MONTH(GETDATE()), 1);
DECLARE @mes_anterior_demo DATE = DATEADD(MONTH, -1, @primer_dia_demo);

-- 8.1 Metas semanales para todas las semanas del demo y los tres participantes.
;WITH Semanas AS (
    SELECT DATEADD(WEEK, -n, @lunes_demo) AS inicio_semana
    FROM (VALUES (0), (1), (2), (3), (4), (5)) AS v(n)
), Participantes AS (
    SELECT @id_carlos_demo AS persona_id, 150 AS meta_actividad, 3 AS meta_social
    UNION ALL SELECT @id_maria_demo, 150, 3
    UNION ALL SELECT @id_jorge_demo, 150, 3
)
INSERT INTO meta_semanal (persona_id, habito, inicio_semana, valor_meta, unidad, version_meta, origen_meta, vigente)
SELECT p.persona_id, 'ACTIVIDAD_FISICA', s.inicio_semana, p.meta_actividad, 'MINUTOS', 1, 'ACORDADA', 1
FROM Participantes p
CROSS JOIN Semanas s
WHERE NOT EXISTS (
    SELECT 1 FROM meta_semanal m
    WHERE m.persona_id = p.persona_id
      AND m.habito = 'ACTIVIDAD_FISICA'
      AND m.inicio_semana = s.inicio_semana
);

;WITH Semanas AS (
    SELECT DATEADD(WEEK, -n, @lunes_demo) AS inicio_semana
    FROM (VALUES (0), (1), (2), (3), (4), (5)) AS v(n)
), Participantes AS (
    SELECT @id_carlos_demo AS persona_id, 150 AS meta_actividad, 3 AS meta_social
    UNION ALL SELECT @id_maria_demo, 150, 3
    UNION ALL SELECT @id_jorge_demo, 150, 3
)
INSERT INTO meta_semanal (persona_id, habito, inicio_semana, valor_meta, unidad, version_meta, origen_meta, vigente)
SELECT p.persona_id, 'CONTACTO_SOCIAL', s.inicio_semana, p.meta_social, 'DIAS', 1, 'ACORDADA', 1
FROM Participantes p
CROSS JOIN Semanas s
WHERE NOT EXISTS (
    SELECT 1 FROM meta_semanal m
    WHERE m.persona_id = p.persona_id
      AND m.habito = 'CONTACTO_SOCIAL'
      AND m.inicio_semana = s.inicio_semana
);

-- 8.2 Sesiones de actividad física: Carlos 150 min, María 120 min, Jorge 75 min.
;WITH Semanas AS (
    SELECT DATEADD(WEEK, -n, @lunes_demo) AS inicio_semana
    FROM (VALUES (0), (1), (2), (3), (4), (5)) AS v(n)
), Sesiones AS (
    SELECT @id_carlos_demo AS persona_id, 1 AS dia_offset, 75 AS minutos, 'Caminata parque' AS tipo_actividad
    UNION ALL SELECT @id_carlos_demo, 3, 75, 'Gimnasio'
    UNION ALL SELECT @id_maria_demo, 1, 60, 'Caminata ciudad'
    UNION ALL SELECT @id_maria_demo, 3, 60, 'Ejercicio en casa'
    UNION ALL SELECT @id_jorge_demo, 1, 75, 'Fútbol'
)
INSERT INTO sesion_fisica (persona_id, fecha_hora, tipo_actividad, duracion_minutos, origen, estado)
SELECT s.persona_id,
       DATEADD(HOUR, 7, DATEADD(DAY, s.dia_offset, CAST(w.inicio_semana AS DATETIME2))),
       s.tipo_actividad, s.minutos, 'Autorreporte', 'VALIDO'
FROM Sesiones s
CROSS JOIN Semanas w
WHERE NOT EXISTS (
    SELECT 1 FROM sesion_fisica x
    WHERE x.persona_id = s.persona_id
      AND x.fecha_hora = DATEADD(HOUR, 7, DATEADD(DAY, s.dia_offset, CAST(w.inicio_semana AS DATETIME2)))
);

-- 8.3 Contactos sociales: Carlos 3 días, María 2 días, Jorge 0 días (0 % confirmado).
;WITH Semanas AS (
    SELECT DATEADD(WEEK, -n, @lunes_demo) AS inicio_semana
    FROM (VALUES (0), (1), (2), (3), (4), (5)) AS v(n)
), Contactos AS (
    SELECT @id_carlos_demo AS persona_id, 1 AS dia_offset
    UNION ALL SELECT @id_carlos_demo, 2
    UNION ALL SELECT @id_carlos_demo, 5
    UNION ALL SELECT @id_maria_demo, 1
    UNION ALL SELECT @id_maria_demo, 4
)
INSERT INTO contacto_social (persona_id, fecha_hora, modalidad, origen, estado)
SELECT c.persona_id,
       DATEADD(HOUR, 18, DATEADD(DAY, c.dia_offset, CAST(w.inicio_semana AS DATETIME2))),
       'Conversación presencial', 'Autorreporte', 'VALIDO'
FROM Contactos c
CROSS JOIN Semanas w
WHERE NOT EXISTS (
    SELECT 1 FROM contacto_social x
    WHERE x.persona_id = c.persona_id
      AND x.fecha_hora = DATEADD(HOUR, 18, DATEADD(DAY, c.dia_offset, CAST(w.inicio_semana AS DATETIME2)))
);

-- 8.4 Confirmaciones diarias: evita que las semanas queden PENDIENTE.
;WITH Semanas AS (
    SELECT DATEADD(WEEK, -n, @lunes_demo) AS inicio_semana
    FROM (VALUES (0), (1), (2), (3), (4), (5)) AS v(n)
), Dias AS (
    SELECT 0 AS n UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3
    UNION ALL SELECT 4 UNION ALL SELECT 5 UNION ALL SELECT 6
), Participantes AS (
    SELECT @id_carlos_demo AS persona_id
    UNION ALL SELECT @id_maria_demo
    UNION ALL SELECT @id_jorge_demo
), Habitos AS (
    SELECT 'ACTIVIDAD_FISICA' AS habito
    UNION ALL SELECT 'CONTACTO_SOCIAL'
)
INSERT INTO confirmacion_diaria (persona_id, fecha, habito, estado_confirmacion, fecha_confirmacion)
SELECT p.persona_id,
       DATEADD(DAY, d.n, CAST(w.inicio_semana AS DATE)),
       h.habito,
       CASE
           WHEN h.habito = 'ACTIVIDAD_FISICA' AND (
                (p.persona_id = @id_carlos_demo AND d.n IN (1, 3)) OR
                (p.persona_id = @id_maria_demo AND d.n IN (1, 3)) OR
                (p.persona_id = @id_jorge_demo AND d.n IN (1))
           ) THEN 'CONFIRMADO_CON_REGISTRO'
           WHEN h.habito = 'CONTACTO_SOCIAL' AND (
                (p.persona_id = @id_carlos_demo AND d.n IN (1, 2, 5)) OR
                (p.persona_id = @id_maria_demo AND d.n IN (1, 4))
           ) THEN 'CONFIRMADO_CON_REGISTRO'
           ELSE 'CONFIRMADO_SIN_ACTIVIDAD'
       END,
       GETDATE()
FROM Participantes p
CROSS JOIN Habitos h
CROSS JOIN Semanas w
CROSS JOIN Dias d
WHERE DATEADD(DAY, d.n, CAST(w.inicio_semana AS DATE)) <= CAST(GETDATE() AS DATE)
  AND NOT EXISTS (
      SELECT 1 FROM confirmacion_diaria x
      WHERE x.persona_id = p.persona_id
        AND x.fecha = DATEADD(DAY, d.n, CAST(w.inicio_semana AS DATE))
        AND x.habito = h.habito
  );

-- 8.5 Controles cardiometabólicos del mes anterior y del mes actual.
;WITH Meses AS (
    SELECT @mes_anterior_demo AS mes_periodo
    UNION ALL SELECT @primer_dia_demo
), Participantes AS (
    SELECT @id_carlos_demo AS persona_id
    UNION ALL SELECT @id_maria_demo
    UNION ALL SELECT @id_jorge_demo
)
INSERT INTO control_programado (persona_id, tipo_control, mes_periodo, fecha_prevista, criterio_meta_texto, valor_meta_max, valor_meta_max_diast, unidad, vigente)
SELECT p.persona_id, 'Presión arterial', m.mes_periodo, DATEADD(DAY, 19, m.mes_periodo), '<= 120/80 mmHg', 120.0, 80.0, 'mmHg', 1
FROM Participantes p CROSS JOIN Meses m
WHERE NOT EXISTS (
    SELECT 1 FROM control_programado c
    WHERE c.persona_id = p.persona_id AND c.tipo_control = 'Presión arterial' AND c.mes_periodo = m.mes_periodo
);

;WITH Meses AS (
    SELECT @mes_anterior_demo AS mes_periodo
    UNION ALL SELECT @primer_dia_demo
), Participantes AS (
    SELECT @id_carlos_demo AS persona_id
    UNION ALL SELECT @id_maria_demo
    UNION ALL SELECT @id_jorge_demo
)
INSERT INTO control_programado (persona_id, tipo_control, mes_periodo, fecha_prevista, criterio_meta_texto, valor_meta_min, valor_meta_max, unidad, vigente)
SELECT p.persona_id, 'Glucosa', m.mes_periodo, DATEADD(DAY, 19, m.mes_periodo), '70 - 100 mg/dL', 70.0, 100.0, 'mg/dL', 1
FROM Participantes p CROSS JOIN Meses m
WHERE NOT EXISTS (
    SELECT 1 FROM control_programado c
    WHERE c.persona_id = p.persona_id AND c.tipo_control = 'Glucosa' AND c.mes_periodo = m.mes_periodo
);

;WITH Meses AS (
    SELECT @mes_anterior_demo AS mes_periodo
    UNION ALL SELECT @primer_dia_demo
), Participantes AS (
    SELECT @id_carlos_demo AS persona_id
    UNION ALL SELECT @id_maria_demo
    UNION ALL SELECT @id_jorge_demo
)
INSERT INTO control_programado (persona_id, tipo_control, mes_periodo, fecha_prevista, criterio_meta_texto, valor_meta_max, unidad, vigente)
SELECT p.persona_id, 'Colesterol LDL', m.mes_periodo, DATEADD(DAY, 19, m.mes_periodo), '< 100 mg/dL', 100.0, 'mg/dL', 1
FROM Participantes p CROSS JOIN Meses m
WHERE NOT EXISTS (
    SELECT 1 FROM control_programado c
    WHERE c.persona_id = p.persona_id AND c.tipo_control = 'Colesterol LDL' AND c.mes_periodo = m.mes_periodo
);

;WITH Meses AS (
    SELECT @mes_anterior_demo AS mes_periodo
    UNION ALL SELECT @primer_dia_demo
), Participantes AS (
    SELECT @id_carlos_demo AS persona_id
    UNION ALL SELECT @id_maria_demo
    UNION ALL SELECT @id_jorge_demo
)
INSERT INTO control_programado (persona_id, tipo_control, mes_periodo, fecha_prevista, criterio_meta_texto, valor_meta_min, valor_meta_max, unidad, vigente)
SELECT p.persona_id, 'IMC', m.mes_periodo, DATEADD(DAY, 19, m.mes_periodo), '18.5 - 24.9 kg/m²', 18.5, 24.9, 'kg/m²', 1
FROM Participantes p CROSS JOIN Meses m
WHERE NOT EXISTS (
    SELECT 1 FROM control_programado c
    WHERE c.persona_id = p.persona_id AND c.tipo_control = 'IMC' AND c.mes_periodo = m.mes_periodo
);

-- 8.6 Resultados clínicos: Carlos 4/4, María 3/4, Jorge 2/4 dentro de meta.
;WITH Resultados AS (
    SELECT @id_carlos_demo AS persona_id, 'Presión arterial' AS tipo_control,
           CAST(NULL AS DECIMAL(6,2)) AS valor_numerico,
           CAST(118.0 AS DECIMAL(5,1)) AS valor_sistolica,
           CAST(76.0 AS DECIMAL(5,1)) AS valor_diastolica,
           CAST(1 AS BIT) AS dentro_de_meta
    UNION ALL SELECT @id_carlos_demo, 'Glucosa', CAST(90.0 AS DECIMAL(6,2)), CAST(NULL AS DECIMAL(5,1)), CAST(NULL AS DECIMAL(5,1)), CAST(1 AS BIT)
    UNION ALL SELECT @id_carlos_demo, 'Colesterol LDL', CAST(90.0 AS DECIMAL(6,2)), CAST(NULL AS DECIMAL(5,1)), CAST(NULL AS DECIMAL(5,1)), CAST(1 AS BIT)
    UNION ALL SELECT @id_carlos_demo, 'IMC', CAST(22.5 AS DECIMAL(6,2)), CAST(NULL AS DECIMAL(5,1)), CAST(NULL AS DECIMAL(5,1)), CAST(1 AS BIT)

    UNION ALL SELECT @id_maria_demo, 'Presión arterial', CAST(NULL AS DECIMAL(6,2)), CAST(118.0 AS DECIMAL(5,1)), CAST(76.0 AS DECIMAL(5,1)), CAST(1 AS BIT)
    UNION ALL SELECT @id_maria_demo, 'Glucosa', CAST(95.0 AS DECIMAL(6,2)), CAST(NULL AS DECIMAL(5,1)), CAST(NULL AS DECIMAL(5,1)), CAST(1 AS BIT)
    UNION ALL SELECT @id_maria_demo, 'Colesterol LDL', CAST(130.0 AS DECIMAL(6,2)), CAST(NULL AS DECIMAL(5,1)), CAST(NULL AS DECIMAL(5,1)), CAST(0 AS BIT)
    UNION ALL SELECT @id_maria_demo, 'IMC', CAST(23.0 AS DECIMAL(6,2)), CAST(NULL AS DECIMAL(5,1)), CAST(NULL AS DECIMAL(5,1)), CAST(1 AS BIT)

    UNION ALL SELECT @id_jorge_demo, 'Presión arterial', CAST(NULL AS DECIMAL(6,2)), CAST(118.0 AS DECIMAL(5,1)), CAST(76.0 AS DECIMAL(5,1)), CAST(1 AS BIT)
    UNION ALL SELECT @id_jorge_demo, 'Glucosa', CAST(110.0 AS DECIMAL(6,2)), CAST(NULL AS DECIMAL(5,1)), CAST(NULL AS DECIMAL(5,1)), CAST(0 AS BIT)
    UNION ALL SELECT @id_jorge_demo, 'Colesterol LDL', CAST(90.0 AS DECIMAL(6,2)), CAST(NULL AS DECIMAL(5,1)), CAST(NULL AS DECIMAL(5,1)), CAST(1 AS BIT)
    UNION ALL SELECT @id_jorge_demo, 'IMC', CAST(27.0 AS DECIMAL(6,2)), CAST(NULL AS DECIMAL(5,1)), CAST(NULL AS DECIMAL(5,1)), CAST(0 AS BIT)
)
INSERT INTO resultado_control (control_id, persona_id, tipo_control, fecha_medicion, valor_numerico, valor_sistolica, valor_diastolica, unidad, origen, validado, es_referencia, dentro_de_meta)
SELECT c.control_id, r.persona_id, r.tipo_control, CAST(c.mes_periodo AS DATETIME2),
       r.valor_numerico, r.valor_sistolica, r.valor_diastolica, c.unidad,
       CASE r.tipo_control
           WHEN 'Presión arterial' THEN 'Consultorio médico'
           WHEN 'IMC'              THEN 'Consultorio médico'
           ELSE 'Examen de laboratorio'
       END, 1, 1, r.dentro_de_meta
FROM Resultados r
INNER JOIN control_programado c
    ON c.persona_id = r.persona_id
   AND c.tipo_control = r.tipo_control
   AND c.mes_periodo IN (@mes_anterior_demo, @primer_dia_demo)
WHERE NOT EXISTS (
    SELECT 1 FROM resultado_control x
    WHERE x.control_id = c.control_id
      AND x.es_referencia = 1
);
GO

-- -----------------------------------------------------------------------------
-- 9. RECORDATORIOS PROGRAMADOS PARA P-001
-- -----------------------------------------------------------------------------
DECLARE @id_carlos_rec INT = (SELECT persona_id FROM persona WHERE codigo_interno = 'P-001');

IF NOT EXISTS (SELECT 1 FROM recordatorio WHERE persona_id = @id_carlos_rec AND tipo_aviso = 'ACTIVIDAD_FISICA')
BEGIN
    INSERT INTO recordatorio (persona_id, tipo_aviso, hora_programada, dias_semana, estado, destino_tipo)
    VALUES (@id_carlos_rec, 'ACTIVIDAD_FISICA', '07:00:00', 'L,M,X,J,V', 'ACTIVO', 'REGISTRO_ACTIVIDAD');
END

IF NOT EXISTS (SELECT 1 FROM recordatorio WHERE persona_id = @id_carlos_rec AND tipo_aviso = 'CONTACTO_SOCIAL')
BEGIN
    INSERT INTO recordatorio (persona_id, tipo_aviso, hora_programada, dias_semana, estado, destino_tipo)
    VALUES (@id_carlos_rec, 'CONTACTO_SOCIAL', '18:00:00', 'M,J,S', 'ACTIVO', 'REGISTRO_CONTACTO');
END

IF NOT EXISTS (SELECT 1 FROM recordatorio WHERE persona_id = @id_carlos_rec AND tipo_aviso = 'CONFIRMACION_DIARIA')
BEGIN
    INSERT INTO recordatorio (persona_id, tipo_aviso, hora_programada, dias_semana, estado, destino_tipo)
    VALUES (@id_carlos_rec, 'CONFIRMACION_DIARIA', '21:00:00', 'L,M,X,J,V,S,D', 'ACTIVO', 'CONFIRMACION_DIARIA');
END
GO

PRINT 'Seed base aplicado; comienza la carga sintética para el dashboard.';
GO

-- 10. COHORTE SINTÉTICA PARA EL DASHBOARD BI
-- Completa o recorta el KPI de Participantes hasta el objetivo configurado en
-- SEED_BI_TARGET (por defecto 1049), sin tocar datos de participantes reales.
-- Incluye seis semanas de hábitos y dos meses de controles cardiometabólicos.
-- Las filas usan códigos P-DEMO-* y son exclusivamente datos de demostración.
-- Nota: SEED_BI_TARGET es una variable de sqlcmd (init.sh la pasa con -v);
-- fuera de sqlcmd el TRY_CONVERT devuelve NULL y aplica el 1049 por defecto.
-- -----------------------------------------------------------------------------
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @seed_target INT = ISNULL(TRY_CONVERT(INT, '$(SEED_BI_TARGET)'), 1049);
DECLARE @seed_today DATE = CAST(GETDATE() AS DATE);
DECLARE @seed_current_month DATE = DATEFROMPARTS(YEAR(@seed_today), MONTH(@seed_today), 1);
DECLARE @seed_closed_month DATE = DATEADD(MONTH, -1, @seed_current_month);
DECLARE @seed_target_week DATE;
DECLARE @seed_target_week_end DATE;
DECLARE @seed_earliest_event_date DATE;
DECLARE @seed_base_count INT;
DECLARE @seed_demo_count INT;
DECLARE @seed_missing INT;
DECLARE @seed_max_number INT;
DECLARE @seed_final_count INT;

-- Mismo periodo que usa el resumen por defecto: última semana cerrada
-- disponible dentro del último mes cerrado.
;WITH EligibleWeeks AS (
    SELECT DATEADD(DAY,
                   -(DATEDIFF(DAY, CONVERT(DATE, '19000101', 112), CAST(s.fecha_hora AS DATE)) % 7),
                   CAST(s.fecha_hora AS DATE)) AS week_start,
           p.fecha_nacimiento,
           u.pais
    FROM sesion_fisica AS s
    JOIN persona AS p ON p.persona_id = s.persona_id
    JOIN ubicacion AS u ON u.ubicacion_id = p.ubicacion_id
    WHERE s.estado = 'VALIDO'

    UNION ALL

    SELECT DATEADD(DAY,
                   -(DATEDIFF(DAY, CONVERT(DATE, '19000101', 112), CAST(c.fecha_hora AS DATE)) % 7),
                   CAST(c.fecha_hora AS DATE)),
           p.fecha_nacimiento,
           u.pais
    FROM contacto_social AS c
    JOIN persona AS p ON p.persona_id = c.persona_id
    JOIN ubicacion AS u ON u.ubicacion_id = p.ubicacion_id
    WHERE c.estado = 'VALIDO'
)
SELECT @seed_target_week = MAX(w.week_start)
FROM EligibleWeeks AS w
CROSS APPLY (VALUES (
    DATEDIFF(YEAR, w.fecha_nacimiento, DATEADD(DAY, 6, w.week_start))
    - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, w.fecha_nacimiento, DATEADD(DAY, 6, w.week_start)), w.fecha_nacimiento) > DATEADD(DAY, 6, w.week_start) THEN 1 ELSE 0 END
)) AS a(edad)
WHERE w.week_start >= @seed_closed_month
  AND w.week_start < @seed_current_month
  AND DATEADD(DAY, 6, w.week_start) < @seed_today
  AND w.pais = 'Perú'
  AND a.edad BETWEEN 30 AND 65;

IF @seed_target_week IS NULL
    THROW 51000, 'No se encontró semana cerrada para preparar el seed del dashboard.', 1;

SET @seed_target_week_end = DATEADD(DAY, 6, @seed_target_week);
SET @seed_earliest_event_date = DATEADD(DAY, -35, @seed_target_week_end);

BEGIN TRY
    BEGIN TRANSACTION;

    -- Las confirmaciones P-DEMO no alimentan los hechos del dashboard. Limpia
    -- solo esos datos sintéticos, que inflan innecesariamente la extracción ETL.
    DELETE c
    FROM confirmacion_diaria AS c
    JOIN persona AS p ON p.persona_id = c.persona_id
    WHERE p.codigo_interno LIKE 'P-DEMO-%';

    CREATE TABLE #SeedLocations (
        location_order TINYINT NOT NULL PRIMARY KEY,
        distrito VARCHAR(80) NOT NULL UNIQUE,
        ubicacion_id INT NULL
    );

    INSERT INTO #SeedLocations (location_order, distrito)
    VALUES (1, 'Trujillo'), (2, 'Víctor Larco Herrera'), (3, 'Huanchaco'),
           (4, 'La Esperanza'), (5, 'El Porvenir'), (6, 'Moche');

    INSERT INTO ubicacion (pais, departamento, provincia, ciudad, distrito)
    SELECT 'Perú', 'La Libertad', 'Trujillo', 'Trujillo', l.distrito
    FROM #SeedLocations AS l
    WHERE NOT EXISTS (
        SELECT 1
        FROM ubicacion AS u
        WHERE u.pais = 'Perú'
          AND u.departamento = 'La Libertad'
          AND u.provincia = 'Trujillo'
          AND u.ciudad = 'Trujillo'
          AND u.distrito = l.distrito
    );

    UPDATE l
    SET ubicacion_id = u.ubicacion_id
    FROM #SeedLocations AS l
    JOIN ubicacion AS u
      ON u.pais = 'Perú'
     AND u.departamento = 'La Libertad'
     AND u.provincia = 'Trujillo'
     AND u.ciudad = 'Trujillo'
     AND u.distrito = l.distrito;

    IF EXISTS (SELECT 1 FROM #SeedLocations WHERE ubicacion_id IS NULL)
        THROW 51001, 'No fue posible resolver todas las ubicaciones demo.', 1;

    CREATE TABLE #KpiParticipants (persona_id INT NOT NULL PRIMARY KEY);

    -- Conteo actual sin la cohorte sintética. Replica país, rango de edad,
    -- semana cerrada y mes cerrado usados por el KPI del resumen.
    ;WITH CurrentParticipants AS (
        SELECT p.persona_id
        FROM sesion_fisica AS s
        JOIN persona AS p ON p.persona_id = s.persona_id
        JOIN ubicacion AS u ON u.ubicacion_id = p.ubicacion_id
        CROSS APPLY (VALUES (CAST(s.fecha_hora AS DATE))) AS d(event_date)
        CROSS APPLY (VALUES (DATEADD(DAY,
            -(DATEDIFF(DAY, CONVERT(DATE, '19000101', 112), d.event_date) % 7),
            d.event_date))) AS w(week_start)
        CROSS APPLY (VALUES (
            DATEDIFF(YEAR, p.fecha_nacimiento, @seed_target_week_end)
            - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, p.fecha_nacimiento, @seed_target_week_end), p.fecha_nacimiento) > @seed_target_week_end THEN 1 ELSE 0 END
        )) AS a(edad)
        WHERE s.estado = 'VALIDO'
          AND w.week_start = @seed_target_week
          AND u.pais = 'Perú'
          AND a.edad BETWEEN 30 AND 65
          AND p.codigo_interno NOT LIKE 'P-DEMO-%'

        UNION

        SELECT p.persona_id
        FROM contacto_social AS c
        JOIN persona AS p ON p.persona_id = c.persona_id
        JOIN ubicacion AS u ON u.ubicacion_id = p.ubicacion_id
        CROSS APPLY (VALUES (CAST(c.fecha_hora AS DATE))) AS d(event_date)
        CROSS APPLY (VALUES (DATEADD(DAY,
            -(DATEDIFF(DAY, CONVERT(DATE, '19000101', 112), d.event_date) % 7),
            d.event_date))) AS w(week_start)
        CROSS APPLY (VALUES (
            DATEDIFF(YEAR, p.fecha_nacimiento, @seed_target_week_end)
            - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, p.fecha_nacimiento, @seed_target_week_end), p.fecha_nacimiento) > @seed_target_week_end THEN 1 ELSE 0 END
        )) AS a(edad)
        WHERE c.estado = 'VALIDO'
          AND w.week_start = @seed_target_week
          AND u.pais = 'Perú'
          AND a.edad BETWEEN 30 AND 65
          AND p.codigo_interno NOT LIKE 'P-DEMO-%'

        UNION

        SELECT p.persona_id
        FROM resultado_control AS r
        JOIN persona AS p ON p.persona_id = r.persona_id
        JOIN ubicacion AS u ON u.ubicacion_id = p.ubicacion_id
        CROSS APPLY (VALUES (
            DATEDIFF(YEAR, p.fecha_nacimiento, EOMONTH(@seed_closed_month))
            - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, p.fecha_nacimiento, EOMONTH(@seed_closed_month)), p.fecha_nacimiento) > EOMONTH(@seed_closed_month) THEN 1 ELSE 0 END
        )) AS a(edad)
        WHERE DATEFROMPARTS(YEAR(r.fecha_medicion), MONTH(r.fecha_medicion), 1) = @seed_closed_month
          AND u.pais = 'Perú'
          AND a.edad BETWEEN 30 AND 65
          AND p.codigo_interno NOT LIKE 'P-DEMO-%'
    )
    INSERT INTO #KpiParticipants (persona_id)
    SELECT persona_id FROM CurrentParticipants;

    SELECT @seed_base_count = COUNT(*) FROM #KpiParticipants;

    SELECT @seed_demo_count = COUNT(*)
    FROM persona AS p
    JOIN ubicacion AS u ON u.ubicacion_id = p.ubicacion_id
    CROSS APPLY (VALUES (
        DATEDIFF(YEAR, p.fecha_nacimiento, @seed_target_week_end)
        - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, p.fecha_nacimiento, @seed_target_week_end), p.fecha_nacimiento) > @seed_target_week_end THEN 1 ELSE 0 END
    )) AS a(edad)
    WHERE p.codigo_interno LIKE 'P-DEMO-%'
      AND u.pais = 'Perú'
      AND a.edad BETWEEN 30 AND 65;

    SET @seed_missing = @seed_target - @seed_base_count - @seed_demo_count;

    -- Recorte: si el KPI vigente supera el objetivo, elimina el excedente del
    -- pool P-DEMO (los participantes reales jamás se borran).
    DECLARE @seed_excess INT = @seed_base_count + @seed_demo_count - @seed_target;
    IF @seed_excess > 0
    BEGIN
        CREATE TABLE #SeedPrune (persona_id INT NOT NULL PRIMARY KEY);
        ;WITH Excedente AS (
            SELECT p.persona_id,
                   ROW_NUMBER() OVER (ORDER BY TRY_CONVERT(INT, SUBSTRING(p.codigo_interno, 8, 12)) DESC) AS rn
            FROM persona AS p
            JOIN ubicacion AS u ON u.ubicacion_id = p.ubicacion_id
            CROSS APPLY (VALUES (
                DATEDIFF(YEAR, p.fecha_nacimiento, @seed_target_week_end)
                - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, p.fecha_nacimiento, @seed_target_week_end), p.fecha_nacimiento) > @seed_target_week_end THEN 1 ELSE 0 END
            )) AS a(edad)
            WHERE p.codigo_interno LIKE 'P-DEMO-%'
              AND u.pais = 'Perú'
              AND a.edad BETWEEN 30 AND 65
        )
        INSERT INTO #SeedPrune (persona_id)
        SELECT persona_id FROM Excedente WHERE rn <= @seed_excess;

        DELETE c FROM confirmacion_diaria AS c JOIN #SeedPrune AS t ON t.persona_id = c.persona_id;
        DELETE s FROM sesion_fisica AS s JOIN #SeedPrune AS t ON t.persona_id = s.persona_id;
        DELETE cs FROM contacto_social AS cs JOIN #SeedPrune AS t ON t.persona_id = cs.persona_id;
        DELETE r FROM resultado_control AS r JOIN #SeedPrune AS t ON t.persona_id = r.persona_id;
        DELETE cp FROM control_programado AS cp JOIN #SeedPrune AS t ON t.persona_id = cp.persona_id;
        DELETE m FROM meta_semanal AS m JOIN #SeedPrune AS t ON t.persona_id = m.persona_id;
        DELETE ev FROM evaluacion_salud_cerebral AS ev JOIN #SeedPrune AS t ON t.persona_id = ev.persona_id;
        DELETE sr FROM simulacion_riesgo AS sr JOIN #SeedPrune AS t ON t.persona_id = sr.persona_id;
        DELETE rec FROM recordatorio AS rec JOIN #SeedPrune AS t ON t.persona_id = rec.persona_id;
        DELETE lo FROM logro_obtenido AS lo JOIN #SeedPrune AS t ON t.persona_id = lo.persona_id;
        DELETE al FROM alerta AS al JOIN #SeedPrune AS t ON t.persona_id = al.persona_id;
        DELETE al2 FROM alerta AS al2
            JOIN cuenta_rol AS cr ON cr.cuenta_id = al2.destinatario_cuenta_id
            JOIN #SeedPrune AS t ON t.persona_id = cr.persona_titular_id;
        DELETE cr FROM cuenta_rol AS cr JOIN #SeedPrune AS t ON t.persona_id = cr.persona_titular_id;
        DELETE p FROM persona AS p JOIN #SeedPrune AS t ON t.persona_id = p.persona_id;

        SELECT @seed_demo_count = COUNT(*)
        FROM persona AS p
        JOIN ubicacion AS u ON u.ubicacion_id = p.ubicacion_id
        CROSS APPLY (VALUES (
            DATEDIFF(YEAR, p.fecha_nacimiento, @seed_target_week_end)
            - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, p.fecha_nacimiento, @seed_target_week_end), p.fecha_nacimiento) > @seed_target_week_end THEN 1 ELSE 0 END
        )) AS a(edad)
        WHERE p.codigo_interno LIKE 'P-DEMO-%'
          AND u.pais = 'Perú'
          AND a.edad BETWEEN 30 AND 65;

        PRINT CONCAT('Seed BI: recortados ', @seed_excess, ' participantes sintéticos.');
    END

    SET @seed_missing = @seed_target - @seed_base_count - @seed_demo_count;
    IF @seed_missing < 0
    BEGIN
        ROLLBACK TRANSACTION;
        PRINT 'Seed BI omitido: los participantes reales ya superan el objetivo; no se alteraron datos existentes.';
        RETURN;
    END

    SELECT @seed_max_number = ISNULL(MAX(TRY_CONVERT(INT, SUBSTRING(codigo_interno, 8, 12))), 0)
    FROM persona
    WHERE codigo_interno LIKE 'P-DEMO-%';

    CREATE TABLE #NewDemoPeople (
        seed_number INT NOT NULL PRIMARY KEY,
        codigo_interno VARCHAR(20) NOT NULL UNIQUE,
        fecha_nacimiento DATE NOT NULL,
        sexo CHAR(1) NOT NULL,
        ubicacion_id INT NOT NULL,
        activo BIT NOT NULL
    );

    CREATE TABLE #SeedDigits (digit TINYINT NOT NULL PRIMARY KEY);
    INSERT INTO #SeedDigits (digit)
    VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9);

    ;WITH Numbers AS (
        SELECT ROW_NUMBER() OVER (ORDER BY d0.digit, d1.digit, d2.digit, d3.digit) AS n
        FROM #SeedDigits AS d0
        CROSS JOIN #SeedDigits AS d1
        CROSS JOIN #SeedDigits AS d2
        CROSS JOIN #SeedDigits AS d3
    )
    INSERT INTO #NewDemoPeople (seed_number, codigo_interno, fecha_nacimiento, sexo, ubicacion_id, activo)
    SELECT @seed_max_number + n,
           'P-DEMO-' + RIGHT('000000000000' + CONVERT(VARCHAR(12), @seed_max_number + n), 12),
           DATEADD(YEAR, -(30 + ((@seed_max_number + n) % 35)), @seed_earliest_event_date),
           CASE WHEN (@seed_max_number + n) % 100 < 49 THEN 'F'
                WHEN (@seed_max_number + n) % 100 < 98 THEN 'M' ELSE 'O' END,
           l.ubicacion_id,
           CASE WHEN (@seed_max_number + n) % 20 = 0 THEN 0 ELSE 1 END
    FROM Numbers AS n
    JOIN #SeedLocations AS l ON l.location_order = ((@seed_max_number + n - 1) % 6) + 1
    WHERE n <= @seed_missing;

    INSERT INTO persona (codigo_interno, nombres, apellidos, fecha_nacimiento, sexo, ubicacion_id, fecha_alta, activo)
    SELECT n.codigo_interno,
           'Demo ' + RIGHT('000000000000' + CONVERT(VARCHAR(12), n.seed_number), 12),
           'Participante Sintético',
           n.fecha_nacimiento,
           n.sexo,
           n.ubicacion_id,
           DATEADD(DAY, -35, CAST(@seed_target_week AS DATETIME2)),
           n.activo
    FROM #NewDemoPeople AS n;

    CREATE TABLE #SeedPopulation (
        persona_id INT NOT NULL PRIMARY KEY,
        seed_number INT NOT NULL
    );

    INSERT INTO #SeedPopulation (persona_id, seed_number)
    SELECT p.persona_id, TRY_CONVERT(INT, SUBSTRING(p.codigo_interno, 8, 12))
    FROM persona AS p
    JOIN ubicacion AS u ON u.ubicacion_id = p.ubicacion_id
    CROSS APPLY (VALUES (
        DATEDIFF(YEAR, p.fecha_nacimiento, @seed_target_week_end)
        - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, p.fecha_nacimiento, @seed_target_week_end), p.fecha_nacimiento) > @seed_target_week_end THEN 1 ELSE 0 END
    )) AS a(edad)
    WHERE p.codigo_interno LIKE 'P-DEMO-%'
      AND u.pais = 'Perú'
      AND a.edad BETWEEN 30 AND 65;

    CREATE TABLE #SeedWeeks (
        week_offset INT NOT NULL PRIMARY KEY,
        inicio_semana DATE NOT NULL
    );

    INSERT INTO #SeedWeeks (week_offset, inicio_semana)
    SELECT v.week_offset, DATEADD(WEEK, -v.week_offset, @seed_target_week)
    FROM (VALUES (0), (1), (2), (3), (4), (5)) AS v(week_offset);

    INSERT INTO meta_semanal (persona_id, habito, inicio_semana, valor_meta, unidad, version_meta, origen_meta, vigente)
    SELECT p.persona_id, h.habito, w.inicio_semana, h.valor_meta, h.unidad, 1, 'ACORDADA', 1
    FROM #SeedPopulation AS p
    CROSS JOIN #SeedWeeks AS w
    CROSS JOIN (VALUES ('ACTIVIDAD_FISICA', 150, 'MINUTOS'), ('CONTACTO_SOCIAL', 3, 'DIAS')) AS h(habito, valor_meta, unidad)
    WHERE NOT EXISTS (
        SELECT 1 FROM meta_semanal AS m
        WHERE m.persona_id = p.persona_id AND m.habito = h.habito
          AND m.inicio_semana = w.inicio_semana AND m.vigente = 1
    );

    INSERT INTO sesion_fisica (persona_id, fecha_hora, tipo_actividad, duracion_minutos, origen, estado)
    SELECT p.persona_id,
           x.fecha_hora,
           CASE (p.seed_number + w.week_offset + e.event_number) % 8
             WHEN 0 THEN 'Caminata parque' WHEN 1 THEN 'Caminata ciudad'
             WHEN 2 THEN 'Ejercicio en casa' WHEN 3 THEN 'Gimnasio'
             WHEN 4 THEN 'Fútbol' WHEN 5 THEN 'Natación' WHEN 6 THEN 'Vóley' ELSE 'Otro' END,
           35 + ((p.seed_number * 7 + w.week_offset * 13 + e.event_number * 17) % 66),
           'Autorreporte', 'VALIDO'
    FROM #SeedPopulation AS p
    CROSS JOIN #SeedWeeks AS w
    CROSS JOIN (VALUES (1), (2), (3)) AS e(event_number)
    CROSS APPLY (VALUES (
        DATEADD(MINUTE, 420 + ((p.seed_number * 13 + w.week_offset * 7 + e.event_number * 11) % 480),
            CAST(DATEADD(DAY, 1 + ((e.event_number - 1) * 2) + ((p.seed_number + w.week_offset) % 2), w.inicio_semana) AS DATETIME2))
    )) AS x(fecha_hora)
    WHERE e.event_number <= 1 + ((p.seed_number + w.week_offset) % 3)
      AND NOT EXISTS (
          SELECT 1 FROM sesion_fisica AS s
          WHERE s.persona_id = p.persona_id AND s.fecha_hora = x.fecha_hora
      );

    INSERT INTO contacto_social (persona_id, fecha_hora, modalidad, origen, estado)
    SELECT p.persona_id,
           x.fecha_hora,
           CASE (p.seed_number + w.week_offset + e.event_number) % 5
             WHEN 0 THEN 'Llamadas' WHEN 1 THEN 'Visita familiar'
             WHEN 2 THEN 'Conversación presencial' WHEN 3 THEN 'Videollamada' ELSE 'Otro' END,
           'Autorreporte', 'VALIDO'
    FROM #SeedPopulation AS p
    CROSS JOIN #SeedWeeks AS w
    CROSS JOIN (VALUES (1), (2), (3)) AS e(event_number)
    CROSS APPLY (VALUES (
        DATEADD(MINUTE, 1080 + ((p.seed_number * 11 + w.week_offset * 17 + e.event_number * 19) % 300),
            CAST(DATEADD(DAY, 1 + ((e.event_number - 1) * 2) + ((p.seed_number + w.week_offset) % 2), w.inicio_semana) AS DATETIME2))
    )) AS x(fecha_hora)
    WHERE e.event_number <= 1 + ((p.seed_number + w.week_offset + 1) % 3)
      AND NOT EXISTS (
          SELECT 1 FROM contacto_social AS c
          WHERE c.persona_id = p.persona_id AND c.fecha_hora = x.fecha_hora
      );

    CREATE TABLE #SeedMonths (
        month_offset INT NOT NULL PRIMARY KEY,
        mes_periodo DATE NOT NULL
    );
    INSERT INTO #SeedMonths (month_offset, mes_periodo)
    VALUES (0, @seed_closed_month), (1, @seed_current_month);

    CREATE TABLE #SeedControlTypes (
        control_order TINYINT NOT NULL PRIMARY KEY,
        tipo_control VARCHAR(30) NOT NULL UNIQUE,
        criterio VARCHAR(80) NOT NULL,
        valor_meta_min NUMERIC(6,2) NULL,
        valor_meta_max NUMERIC(6,2) NULL,
        valor_meta_max_diast NUMERIC(6,2) NULL,
        unidad VARCHAR(20) NOT NULL,
        origen VARCHAR(25) NOT NULL
    );
    INSERT INTO #SeedControlTypes
    VALUES (1, 'Presión arterial', '<= 120/80 mmHg', NULL, 120, 80, 'mmHg', 'Consultorio médico'),
           (2, 'Glucosa', '70 - 100 mg/dL', 70, 100, NULL, 'mg/dL', 'Examen de laboratorio'),
           (3, 'Colesterol LDL', '< 100 mg/dL', NULL, 100, NULL, 'mg/dL', 'Examen de laboratorio'),
           (4, 'IMC', '18.5 - 24.9 kg/m²', 18.5, 24.9, NULL, 'kg/m²', 'Medición en casa');

    INSERT INTO control_programado (persona_id, tipo_control, mes_periodo, fecha_prevista, criterio_meta_texto, valor_meta_min, valor_meta_max, valor_meta_max_diast, unidad, vigente)
    SELECT p.persona_id, t.tipo_control, m.mes_periodo, DATEADD(DAY, 19, m.mes_periodo), t.criterio,
           t.valor_meta_min, t.valor_meta_max, t.valor_meta_max_diast, t.unidad, 1
    FROM #SeedPopulation AS p
    CROSS JOIN #SeedMonths AS m
    CROSS JOIN #SeedControlTypes AS t
    WHERE NOT EXISTS (
        SELECT 1 FROM control_programado AS c
        WHERE c.persona_id = p.persona_id AND c.tipo_control = t.tipo_control AND c.mes_periodo = m.mes_periodo
    );

    INSERT INTO resultado_control (control_id, persona_id, tipo_control, fecha_medicion, valor_numerico, valor_sistolica, valor_diastolica, unidad, origen, validado, es_referencia, dentro_de_meta)
    SELECT cp.control_id, p.persona_id, t.tipo_control,
           CAST(CASE WHEN m.month_offset = 1 THEN @seed_today ELSE DATEADD(DAY, 14, m.mes_periodo) END AS DATETIME2),
           v.valor_numerico, v.valor_sistolica, v.valor_diastolica, t.unidad, t.origen,
           CASE WHEN (p.seed_number + t.control_order + m.month_offset) % 11 = 0 THEN 0 ELSE 1 END,
           1,
           CASE
             WHEN t.control_order = 1 AND v.valor_sistolica <= 120 AND v.valor_diastolica <= 80 THEN 1
             WHEN t.control_order = 2 AND v.valor_numerico BETWEEN 70 AND 100 THEN 1
             WHEN t.control_order = 3 AND v.valor_numerico < 100 THEN 1
             WHEN t.control_order = 4 AND v.valor_numerico BETWEEN 18.5 AND 24.9 THEN 1
             ELSE 0
           END
    FROM #SeedPopulation AS p
    CROSS JOIN #SeedMonths AS m
    CROSS JOIN #SeedControlTypes AS t
    JOIN control_programado AS cp
      ON cp.persona_id = p.persona_id AND cp.tipo_control = t.tipo_control AND cp.mes_periodo = m.mes_periodo
    CROSS APPLY (VALUES (
        CASE t.control_order
          WHEN 1 THEN CAST(NULL AS NUMERIC(6,2))
          WHEN 2 THEN CAST(70 + ((p.seed_number * 17 + m.month_offset * 29) % 81) AS NUMERIC(6,2))
          WHEN 3 THEN CAST(60 + ((p.seed_number * 13 + m.month_offset * 23) % 111) AS NUMERIC(6,2))
          ELSE CAST(17.0 + ((p.seed_number * 11 + m.month_offset * 7) % 180) / 10.0 AS NUMERIC(6,2))
        END,
        CASE WHEN t.control_order = 1 THEN CAST(108 + ((p.seed_number * 7 + m.month_offset * 5) % 43) AS NUMERIC(5,1)) ELSE CAST(NULL AS NUMERIC(5,1)) END,
        CASE WHEN t.control_order = 1 THEN CAST(65 + ((p.seed_number * 11 + m.month_offset * 7) % 36) AS NUMERIC(5,1)) ELSE CAST(NULL AS NUMERIC(5,1)) END
    )) AS v(valor_numerico, valor_sistolica, valor_diastolica)
    WHERE (m.month_offset = 0 OR (p.seed_number + t.control_order) % 4 <> 0)
      AND NOT EXISTS (
          SELECT 1 FROM resultado_control AS r
          WHERE r.control_id = cp.control_id AND r.es_referencia = 1
      );

    INSERT INTO #KpiParticipants (persona_id)
    SELECT DISTINCT p.persona_id
    FROM #SeedPopulation AS p
    JOIN persona AS pe ON pe.persona_id = p.persona_id
    JOIN ubicacion AS u ON u.ubicacion_id = pe.ubicacion_id
    CROSS APPLY (VALUES (
        DATEDIFF(YEAR, pe.fecha_nacimiento, @seed_target_week_end)
        - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, pe.fecha_nacimiento, @seed_target_week_end), pe.fecha_nacimiento) > @seed_target_week_end THEN 1 ELSE 0 END
    )) AS a(edad)
    WHERE u.pais = 'Perú'
      AND a.edad BETWEEN 30 AND 65
      AND (
          EXISTS (SELECT 1 FROM sesion_fisica AS s WHERE s.persona_id = p.persona_id AND s.estado = 'VALIDO' AND CAST(s.fecha_hora AS DATE) >= @seed_target_week AND CAST(s.fecha_hora AS DATE) < DATEADD(DAY, 7, @seed_target_week))
          OR EXISTS (SELECT 1 FROM contacto_social AS c WHERE c.persona_id = p.persona_id AND c.estado = 'VALIDO' AND CAST(c.fecha_hora AS DATE) >= @seed_target_week AND CAST(c.fecha_hora AS DATE) < DATEADD(DAY, 7, @seed_target_week))
          OR EXISTS (SELECT 1 FROM resultado_control AS r WHERE r.persona_id = p.persona_id AND DATEFROMPARTS(YEAR(r.fecha_medicion), MONTH(r.fecha_medicion), 1) = @seed_closed_month)
      );

    SELECT @seed_final_count = COUNT(*) FROM #KpiParticipants;
    IF @seed_final_count <> @seed_target
        THROW 51004, 'La cohorte no alcanzó el objetivo configurado; se revirtió la carga.', 1;

    COMMIT TRANSACTION;
    PRINT CONCAT('Seed BI listo: ', @seed_final_count, ' participantes (objetivo ', @seed_target,
                 '); añadidos ', @seed_missing,
                 '; semana ', CONVERT(VARCHAR(10), @seed_target_week, 23), '.');
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
