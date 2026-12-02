export const EXTRACT_TABLES = [
  'persona',
  'ubicacion',
  'cuenta_rol',
  'meta_semanal',
  'sesion_fisica',
  'contacto_social',
  'confirmacion_diaria',
  'control_programado',
  'resultado_control'
] as const;

export type ExtractTable = (typeof EXTRACT_TABLES)[number];
