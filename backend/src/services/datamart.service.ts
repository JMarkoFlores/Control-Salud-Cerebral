import crypto from 'crypto';
import { BigQuery } from '@google-cloud/bigquery';
import { GoogleAuth } from 'google-auth-library';
import { env } from '../config/env';

/**
 * Disparo asíncrono del Cloud Run Job que reconstruye el Data Mart en BigQuery.
 * El job escribe su avance en ETL_RUNS; el frontend consulta por runId.
 */
export interface DataMartRefreshStatus {
  runId: string;
  estado: 'EN_EJECUCION' | 'OK' | 'ERROR';
  filas: { habitos: number; controles: number };
  fechaCorte: string | null;
  duracionMs: number;
  mensaje: string;
}

function credentials(): Record<string, unknown> | undefined {
  const raw = env.GCP.credentialsJson.trim();
  if (!raw) return undefined;
  const text = raw.startsWith('{') ? raw : Buffer.from(raw, 'base64').toString('utf8');
  try {
    return JSON.parse(text) as Record<string, unknown>;
  } catch {
    throw new Error('GCP_CREDENTIALS_JSON no contiene un JSON de service account válido.');
  }
}

function requireGcpConfig(): void {
  if (!env.GCP.projectId) {
    const error: any = new Error('GCP_PROJECT_ID no está configurado.');
    error.statusCode = 503;
    throw error;
  }
}

function bigqueryClient(): BigQuery {
  requireGcpConfig();
  return new BigQuery({
    projectId: env.GCP.projectId,
    credentials: credentials() as never
  });
}

export async function triggerDataMartRefresh(): Promise<{ runId: string; estado: 'EN_EJECUCION' }> {
  requireGcpConfig();
  const runId = crypto.randomUUID();
  const auth = new GoogleAuth({
    credentials: credentials() as never,
    scopes: ['https://www.googleapis.com/auth/cloud-platform']
  });
  const client = await auth.getClient();
  const access = await client.getAccessToken();
  const token = typeof access === 'string' ? access : access?.token;
  if (!token) {
    const error: any = new Error('No fue posible obtener un token para ejecutar el ETL.');
    error.statusCode = 503;
    throw error;
  }

  const url = `https://run.googleapis.com/v2/projects/${env.GCP.projectId}/locations/${env.GCP.region}/jobs/${env.GCP.etlJobName}:run`;
  const response = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json'
    },
    body: JSON.stringify({
      overrides: {
        containerOverrides: [
          { env: [{ name: 'RUN_ID', value: runId }] }
        ]
      }
    })
  });

  if (!response.ok) {
    const detail = (await response.text()).slice(0, 500);
    const error: any = new Error(`Cloud Run rechazó la ejecución (${response.status}): ${detail}`);
    error.statusCode = 502;
    throw error;
  }

  return { runId, estado: 'EN_EJECUCION' };
}

function dateOnly(value: unknown): string | null {
  if (value == null) return null;
  if (typeof value === 'string') return value.slice(0, 10);
  if (typeof value === 'object' && value !== null && 'value' in value) {
    return String((value as { value: unknown }).value).slice(0, 10);
  }
  return String(value);
}

export async function getDataMartRefreshStatus(runId: string): Promise<DataMartRefreshStatus> {
  const bigquery = bigqueryClient();
  const [rows] = await bigquery.query({
    query: `
      SELECT execution_id, estado, filas_habitos, filas_controles,
             fecha_corte, duracion_ms, mensaje
      FROM \`${env.GCP.projectId}.${env.GCP.bqDatasetMart}.ETL_RUNS\`
      WHERE execution_id = @runId
      ORDER BY inicio DESC
      LIMIT 1`,
    params: { runId },
    types: { runId: 'STRING' },
    useLegacySql: false
  });
  const row = rows[0] as Record<string, unknown> | undefined;
  if (!row) {
    return {
      runId,
      estado: 'EN_EJECUCION',
      filas: { habitos: 0, controles: 0 },
      fechaCorte: null,
      duracionMs: 0,
      mensaje: 'ETL en ejecución.'
    };
  }
  return {
    runId,
    estado: String(row.estado) === 'ERROR' ? 'ERROR' : String(row.estado) === 'OK' ? 'OK' : 'EN_EJECUCION',
    filas: {
      habitos: Number(row.filas_habitos ?? 0),
      controles: Number(row.filas_controles ?? 0)
    },
    fechaCorte: dateOnly(row.fecha_corte),
    duracionMs: Number(row.duracion_ms ?? 0),
    mensaje: String(row.mensaje ?? '')
  };
}
