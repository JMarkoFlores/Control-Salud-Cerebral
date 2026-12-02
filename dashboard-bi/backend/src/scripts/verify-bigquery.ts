import { BigQuery } from '@google-cloud/bigquery';
import { env } from '../config/env';
import { BigQueryRepository } from '../repositories/bigquery';
import { emptyFilters } from '../utils/filters';
import { aggregate } from '../utils/calc';
import { IndicatorCode } from '../types';

function assertEqual(name: string, actual: number, expected: number): void {
  if (Math.abs(actual - expected) > 0.01) {
    throw new Error(`${name}: API ${actual}, vista directa ${expected}`);
  }
}

function credentials(): Record<string, unknown> | undefined {
  const raw = env.BQ_CREDENTIALS_JSON?.trim();
  if (!raw) return undefined;
  const text = raw.startsWith('{') ? raw : Buffer.from(raw, 'base64').toString('utf8');
  return JSON.parse(text) as Record<string, unknown>;
}

async function main(): Promise<void> {
  if (env.DATA_SOURCE !== 'bigquery') {
    throw new Error('Ejecute con DATA_SOURCE=bigquery.');
  }

  const repository = new BigQueryRepository();
  const direct = new BigQuery({
    projectId: env.BQ_PROJECT_ID,
    location: env.BQ_LOCATION,
    credentials: credentials() as never
  });

  try {
    const filters = emptyFilters();
    const [meta, weekly, fcm, controls, options] = await Promise.all([
      repository.getMeta(),
      repository.getWeeklyRows(filters),
      repository.getFcmRows(filters),
      repository.getControlRows(filters),
      repository.getFilterOptions(filters)
    ]);

    const [directRows] = await direct.query({
      query: `
        SELECT codigo_indicador,
               SUM(IF(es_evaluable = 1, numerador, NULL)) AS numerador,
               SUM(IF(es_evaluable = 1, denominador, NULL)) AS denominador,
               SUM(IF(es_evaluable = 1, 1, 0)) AS evaluables
        FROM \`${env.BQ_PROJECT_ID}.${env.BQ_DATASET_BI}.v_Indicadores\`
        WHERE pais = 'Perú' AND en_rango_edad = 1
        GROUP BY codigo_indicador`,
      location: env.BQ_LOCATION,
      useLegacySql: false
    });
    const directByCode = new Map<string, Record<string, unknown>>(
      (directRows as Array<Record<string, unknown>>).map((row) => [String(row.codigo_indicador), row])
    );

    const rowsByCode: Record<IndicatorCode, Array<{ numerador: number | null; denominador: number | null; es_evaluable: number | boolean | null }>> = {
      CAF: weekly.filter((row) => row.codigo_indicador === 'CAF'),
      CCS: weekly.filter((row) => row.codigo_indicador === 'CCS'),
      FCM: fcm
    };

    for (const code of ['CAF', 'CCS', 'FCM'] as const) {
      const result = aggregate(rowsByCode[code], code);
      const expected = directByCode.get(code);
      if (!expected) {
        if (result.evaluables !== 0) throw new Error(`${code}: faltan filas en la vista consolidada.`);
        continue;
      }
      assertEqual(`${code} numerador`, result.numerator, Number(expected.numerador ?? 0));
      assertEqual(`${code} denominador`, result.denominator, Number(expected.denominador ?? 0));
      assertEqual(`${code} evaluables`, result.evaluables, Number(expected.evaluables ?? 0));
    }

    let directTableDenied = false;
    try {
      await direct.query({
        query: `SELECT key_persona FROM \`${env.BQ_PROJECT_ID}.${env.BQ_DATASET_MART}.DIM_PERSONA\` LIMIT 1`,
        location: env.BQ_LOCATION,
        useLegacySql: false
      });
    } catch {
      directTableDenied = true;
    }

    const closedControls = await repository.getControlRows({ ...filters, onlyClosed: true });
    if (closedControls.some((row) => row.periodo_cerrado !== 1)) {
      throw new Error('El filtro de periodos cerrados dejó pasar un control abierto.');
    }

    console.log(`BigQuery verificado · corte=${meta.fechaCorte ?? 'sin datos'} · CAF=${aggregate(rowsByCode.CAF, 'CAF').evaluables} · CCS=${aggregate(rowsByCode.CCS, 'CCS').evaluables} · FCM=${aggregate(rowsByCode.FCM, 'FCM').evaluables} evaluables`);
    console.log(`Filtros disponibles · años=${options.years.length} · distritos=${options.districts.length} · controles=${controls.length}`);
    console.log(directTableDenied
      ? 'Totales de API coinciden con bi.v_Indicadores; lectura directa de DIM_PERSONA denegada.'
      : 'Totales de API coinciden con bi.v_Indicadores; advertencia: el SA puede leer DIM_PERSONA (configurar vista autorizada).');
  } finally {
    // Sin pool persistente.
  }
}

main().catch((error: unknown) => {
  console.error(error instanceof Error ? error.message : 'Falló la verificación BigQuery.');
  process.exitCode = 1;
});
