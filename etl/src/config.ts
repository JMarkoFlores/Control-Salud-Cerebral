function required(name: string): string {
  const value = process.env[name]?.trim();
  if (!value) throw new Error(`[etl-mart] Falta la variable de entorno ${name}.`);
  return value;
}

export const config = {
  runId: process.env.RUN_ID?.trim() || process.env.CLOUD_RUN_EXECUTION?.trim() || `local-${Date.now()}`,
  extractUrl: required('EXTRACT_API_URL').replace(/\/$/, ''),
  extractToken: required('EXTRACT_API_TOKEN'),
  projectId: required('BQ_PROJECT_ID'),
  location: process.env.BQ_LOCATION?.trim() || 'US',
  stgDataset: process.env.BQ_DATASET_STG?.trim() || 'mart_stg',
  martDataset: process.env.BQ_DATASET_MART?.trim() || 'prevencion_cognitiva_mart',
  biDataset: process.env.BQ_DATASET_BI?.trim() || 'bi',
  maxBytesBilled: Number(process.env.BQ_MAX_BYTES_BILLED || 2_000_000_000),
  workDir: process.env.ETL_WORK_DIR?.trim() || `/tmp/etl-${process.env.RUN_ID || Date.now()}`
};
