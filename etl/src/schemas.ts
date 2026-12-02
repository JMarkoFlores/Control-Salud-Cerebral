import { ExtractTable } from './tables';

export interface FieldSchema {
  name: string;
  type: 'INT64' | 'STRING' | 'DATE' | 'DATETIME' | 'BOOL' | 'NUMERIC';
  mode: 'NULLABLE' | 'REQUIRED';
}

const field = (name: string, type: FieldSchema['type'], mode: FieldSchema['mode'] = 'NULLABLE'): FieldSchema => ({
  name,
  type,
  mode
});

export const TABLE_SCHEMAS: Record<ExtractTable, FieldSchema[]> = {
  persona: [
    field('persona_id', 'INT64', 'REQUIRED'),
    field('nombres', 'STRING', 'REQUIRED'),
    field('apellidos', 'STRING', 'REQUIRED'),
    field('fecha_nacimiento', 'DATE', 'REQUIRED'),
    field('sexo', 'STRING'),
    field('ubicacion_id', 'INT64', 'REQUIRED'),
    field('fecha_alta', 'DATETIME', 'REQUIRED'),
    field('activo', 'BOOL', 'REQUIRED')
  ],
  ubicacion: [
    field('ubicacion_id', 'INT64', 'REQUIRED'),
    field('pais', 'STRING', 'REQUIRED'),
    field('departamento', 'STRING', 'REQUIRED'),
    field('provincia', 'STRING', 'REQUIRED'),
    field('ciudad', 'STRING', 'REQUIRED'),
    field('distrito', 'STRING', 'REQUIRED')
  ],
  cuenta_rol: [
    field('cuenta_id', 'INT64', 'REQUIRED'),
    field('persona_titular_id', 'INT64', 'REQUIRED'),
    field('rol', 'STRING', 'REQUIRED'),
    field('autorizado', 'BOOL', 'REQUIRED'),
    field('fecha_inicio', 'DATE', 'REQUIRED'),
    field('fecha_fin', 'DATE')
  ],
  meta_semanal: [
    field('meta_id', 'INT64', 'REQUIRED'),
    field('persona_id', 'INT64', 'REQUIRED'),
    field('habito', 'STRING', 'REQUIRED'),
    field('inicio_semana', 'DATE', 'REQUIRED'),
    field('valor_meta', 'INT64', 'REQUIRED'),
    field('unidad', 'STRING', 'REQUIRED'),
    field('version_meta', 'INT64', 'REQUIRED'),
    field('origen_meta', 'STRING', 'REQUIRED'),
    field('vigente', 'BOOL', 'REQUIRED'),
    field('fecha_registro', 'DATETIME', 'REQUIRED')
  ],
  sesion_fisica: [
    field('sesion_id', 'INT64', 'REQUIRED'),
    field('persona_id', 'INT64', 'REQUIRED'),
    field('fecha_hora', 'DATETIME', 'REQUIRED'),
    field('tipo_actividad', 'STRING', 'REQUIRED'),
    field('duracion_minutos', 'INT64', 'REQUIRED'),
    field('origen', 'STRING', 'REQUIRED'),
    field('estado', 'STRING', 'REQUIRED')
  ],
  contacto_social: [
    field('contacto_id', 'INT64', 'REQUIRED'),
    field('persona_id', 'INT64', 'REQUIRED'),
    field('fecha_hora', 'DATETIME', 'REQUIRED'),
    field('modalidad', 'STRING', 'REQUIRED'),
    field('origen', 'STRING', 'REQUIRED'),
    field('estado', 'STRING', 'REQUIRED')
  ],
  confirmacion_diaria: [
    field('confirmacion_id', 'INT64', 'REQUIRED'),
    field('persona_id', 'INT64', 'REQUIRED'),
    field('fecha', 'DATE', 'REQUIRED'),
    field('habito', 'STRING', 'REQUIRED'),
    field('estado_confirmacion', 'STRING', 'REQUIRED'),
    field('fecha_confirmacion', 'DATETIME')
  ],
  control_programado: [
    field('control_id', 'INT64', 'REQUIRED'),
    field('persona_id', 'INT64', 'REQUIRED'),
    field('tipo_control', 'STRING', 'REQUIRED'),
    field('mes_periodo', 'DATE', 'REQUIRED'),
    field('fecha_prevista', 'DATE', 'REQUIRED'),
    field('criterio_meta_texto', 'STRING', 'REQUIRED'),
    field('valor_meta_min', 'NUMERIC'),
    field('valor_meta_max', 'NUMERIC'),
    field('valor_meta_max_diast', 'NUMERIC'),
    field('unidad', 'STRING', 'REQUIRED'),
    field('vigente', 'BOOL', 'REQUIRED')
  ],
  resultado_control: [
    field('resultado_id', 'INT64', 'REQUIRED'),
    field('control_id', 'INT64'),
    field('persona_id', 'INT64', 'REQUIRED'),
    field('tipo_control', 'STRING', 'REQUIRED'),
    field('fecha_medicion', 'DATETIME', 'REQUIRED'),
    field('valor_numerico', 'NUMERIC'),
    field('valor_sistolica', 'NUMERIC'),
    field('valor_diastolica', 'NUMERIC'),
    field('unidad', 'STRING', 'REQUIRED'),
    field('origen', 'STRING', 'REQUIRED'),
    field('validado', 'BOOL', 'REQUIRED'),
    field('es_referencia', 'BOOL', 'REQUIRED'),
    field('dentro_de_meta', 'BOOL')
  ]
};

export function schemaFor(table: ExtractTable): FieldSchema[] {
  return TABLE_SCHEMAS[table];
}
