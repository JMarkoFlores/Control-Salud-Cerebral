import dotenv from 'dotenv';

dotenv.config();

function required(name: string, minLength = 1): string {
  const value = process.env[name]?.trim();
  if (!value) {
    throw new Error(`[etl-extract] Falta la variable de entorno ${name}.`);
  }
  if (value.length < minLength) {
    throw new Error(`[etl-extract] ${name} debe tener al menos ${minLength} caracteres.`);
  }
  return value;
}

export const config = {
  port: Number(process.env.PORT || 4100),
  token: required('EXTRACT_TOKEN', 32),
  db: {
    server: process.env.ETL_DB_SERVER || 'sqlserver',
    port: Number(process.env.ETL_DB_PORT || 1433),
    database: process.env.ETL_DB_DATABASE || 'prevencion_cognitiva_oltp',
    user: required('ETL_DB_USER'),
    password: required('ETL_DB_PASSWORD'),
    encrypt: process.env.ETL_DB_ENCRYPT !== 'false',
    trustServerCertificate: process.env.ETL_DB_TRUST_SERVER_CERTIFICATE !== 'false',
    connectionTimeout: Number(process.env.ETL_DB_CONNECTION_TIMEOUT || 15000),
    requestTimeout: Number(process.env.ETL_DB_REQUEST_TIMEOUT || 300000)
  }
};
