import { config } from './config';
import { bigquery } from './load';

export interface RunCounts {
  habitos: number;
  controles: number;
  fechaCorte: string | null;
}

export async function startRun(runId: string): Promise<void> {
  await bigquery.query({
    query: `
      INSERT INTO \`${config.projectId}.${config.martDataset}.ETL_RUNS\`
        (execution_id, inicio, estado, mensaje)
      VALUES (@runId, CURRENT_TIMESTAMP(), 'EN_EJECUCION', 'ETL iniciado')`,
    location: config.location,
    params: { runId },
    types: { runId: 'STRING' }
  });
}

export async function finishRun(
  runId: string,
  estado: 'OK' | 'ERROR',
  counts: RunCounts,
  duracionMs: number,
  mensaje: string
): Promise<void> {
  await bigquery.query({
    query: `
      UPDATE \`${config.projectId}.${config.martDataset}.ETL_RUNS\`
      SET fin = CURRENT_TIMESTAMP(),
          estado = @estado,
          filas_habitos = @habitos,
          filas_controles = @controles,
          fecha_corte = IF(@fechaCorte IS NULL, NULL, DATE(@fechaCorte)),
          duracion_ms = @duracionMs,
          mensaje = @mensaje
      WHERE execution_id = @runId`,
    location: config.location,
    params: {
      runId,
      estado,
      habitos: counts.habitos,
      controles: counts.controles,
      fechaCorte: counts.fechaCorte,
      duracionMs,
      mensaje
    },
    types: {
      runId: 'STRING',
      estado: 'STRING',
      habitos: 'INT64',
      controles: 'INT64',
      fechaCorte: 'STRING',
      duracionMs: 'INT64',
      mensaje: 'STRING'
    }
  });
}

export async function getCounts(): Promise<RunCounts> {
  const [rows] = await bigquery.query({
    query: `
      SELECT
        (SELECT COUNT(*) FROM \`${config.projectId}.${config.martDataset}.FACT_SECCION_FISICA\`)
        + (SELECT COUNT(*) FROM \`${config.projectId}.${config.martDataset}.FACT_CONTROL_SOCIAL\`) AS habitos,
        (SELECT COUNT(*) FROM \`${config.projectId}.${config.martDataset}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES\`) AS controles,
        (
          SELECT MAX(fecha_corte)
          FROM (
            SELECT fecha_corte FROM \`${config.projectId}.${config.martDataset}.FACT_SECCION_FISICA\`
            UNION ALL
            SELECT fecha_corte FROM \`${config.projectId}.${config.martDataset}.FACT_CONTROL_SOCIAL\`
            UNION ALL
            SELECT fecha_corte FROM \`${config.projectId}.${config.martDataset}.FACT_CONTROLES_CARDIOMETABOLICOS_MENSUALES\`
          )
        ) AS fecha_corte`,
    location: config.location
  });
  const row = rows[0] as { habitos?: unknown; controles?: unknown; fecha_corte?: unknown } | undefined;
  const fecha = row?.fecha_corte as { value?: string } | string | null | undefined;
  return {
    habitos: Number(row?.habitos ?? 0),
    controles: Number(row?.controles ?? 0),
    fechaCorte: typeof fecha === 'string' ? fecha : fecha?.value ?? null
  };
}
