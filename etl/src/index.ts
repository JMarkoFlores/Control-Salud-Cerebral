import { config } from './config';
import { finishRun, getCounts, startRun } from './audit';
import { extractAll } from './extract';
import { loadAll } from './load';
import { runSqlFile } from './sql';

async function main(): Promise<void> {
  const startedAt = Date.now();
  const runId = config.runId;
  let counts = { habitos: 0, controles: 0, fechaCorte: null as string | null };

  console.log(`[etl-mart] inicio run=${runId} proyecto=${config.projectId} ubicación=${config.location}`);

  // Los datasets son infraestructura y los crea infra/00_setup.sh.
  // El job no debe ejecutar CREATE SCHEMA: requiere bigquery.datasets.create.
  await runSqlFile('01_DDL.sql', runId);
  await startRun(runId);

  try {
    const files = await extractAll();
    await loadAll(files);
    await runSqlFile('02_Dimensiones.sql', runId);
    await runSqlFile('03_Hechos.sql', runId);
    await runSqlFile('04_Vistas.sql', runId);
    await runSqlFile('05_Validacion.sql', runId);

    counts = await getCounts();
    const duracionMs = Date.now() - startedAt;
    await finishRun(runId, 'OK', counts, duracionMs, 'ETL completado');
    console.log(
      `[etl-mart] OK run=${runId} hábitos=${counts.habitos} controles=${counts.controles} corte=${counts.fechaCorte ?? 'sin datos'}`
    );
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    const duracionMs = Date.now() - startedAt;
    await finishRun(runId, 'ERROR', counts, duracionMs, message.slice(0, 1000)).catch((auditError) => {
      console.error('[etl-mart] No se pudo registrar el error en ETL_RUNS:', auditError);
    });
    throw error;
  }
}

main()
  .then(() => process.exit(0))
  .catch((error: unknown) => {
    console.error('[etl-mart] ERROR:', error instanceof Error ? error.stack ?? error.message : error);
    process.exit(1);
  });
