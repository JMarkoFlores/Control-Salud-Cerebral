/**
 * Consultas de extracción. Solo SELECT y columnas explícitas.
 * Las fechas se convierten a texto ISO en SQL Server para evitar ambigüedades
 * de zona horaria entre el driver, Node y BigQuery.
 */
export const EXTRACT_TABLES = {
  persona: `
    SELECT persona_id,
           nombres,
           apellidos,
           CONVERT(varchar(10), fecha_nacimiento, 23) AS fecha_nacimiento,
           sexo,
           ubicacion_id,
           CONVERT(varchar(19), fecha_alta, 120) AS fecha_alta,
           activo
    FROM [dbo].[persona]`,
  ubicacion: `
    SELECT ubicacion_id, pais, departamento, provincia, ciudad, distrito
    FROM [dbo].[ubicacion]`,
  cuenta_rol: `
    SELECT cuenta_id,
           persona_titular_id,
           rol,
           autorizado,
           CONVERT(varchar(10), fecha_inicio, 23) AS fecha_inicio,
           CONVERT(varchar(10), fecha_fin, 23) AS fecha_fin
    FROM [dbo].[cuenta_rol]`,
  meta_semanal: `
    SELECT meta_id,
           persona_id,
           habito,
           CONVERT(varchar(10), inicio_semana, 23) AS inicio_semana,
           valor_meta,
           unidad,
           version_meta,
           origen_meta,
           vigente,
           CONVERT(varchar(19), fecha_registro, 120) AS fecha_registro
    FROM [dbo].[meta_semanal]`,
  sesion_fisica: `
    SELECT sesion_id,
           persona_id,
           CONVERT(varchar(19), fecha_hora, 120) AS fecha_hora,
           tipo_actividad,
           duracion_minutos,
           origen,
           estado
    FROM [dbo].[sesion_fisica]`,
  contacto_social: `
    SELECT contacto_id,
           persona_id,
           CONVERT(varchar(19), fecha_hora, 120) AS fecha_hora,
           modalidad,
           origen,
           estado
    FROM [dbo].[contacto_social]`,
  confirmacion_diaria: `
    SELECT confirmacion_id,
           persona_id,
           CONVERT(varchar(10), fecha, 23) AS fecha,
           habito,
           estado_confirmacion,
           CONVERT(varchar(19), fecha_confirmacion, 120) AS fecha_confirmacion
    FROM [dbo].[confirmacion_diaria]`,
  control_programado: `
    SELECT control_id,
           persona_id,
           tipo_control,
           CONVERT(varchar(10), mes_periodo, 23) AS mes_periodo,
           CONVERT(varchar(10), fecha_prevista, 23) AS fecha_prevista,
           criterio_meta_texto,
           valor_meta_min,
           valor_meta_max,
           valor_meta_max_diast,
           unidad,
           vigente
    FROM [dbo].[control_programado]`,
  resultado_control: `
    SELECT resultado_id,
           control_id,
           persona_id,
           tipo_control,
           CONVERT(varchar(19), fecha_medicion, 120) AS fecha_medicion,
           valor_numerico,
           valor_sistolica,
           valor_diastolica,
           unidad,
           origen,
           validado,
           es_referencia,
           dentro_de_meta
    FROM [dbo].[resultado_control]`
} as const;

export type ExtractTable = keyof typeof EXTRACT_TABLES;

export function isExtractTable(value: string): value is ExtractTable {
  return Object.prototype.hasOwnProperty.call(EXTRACT_TABLES, value);
}
