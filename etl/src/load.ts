import { BigQuery } from '@google-cloud/bigquery';
import { stat } from 'node:fs/promises';
import { config } from './config';
import { schemaFor } from './schemas';
import { ExtractTable } from './tables';

export const bigquery = new BigQuery({
  projectId: config.projectId,
  location: config.location
});

export async function loadTable(table: ExtractTable, file: string): Promise<void> {
  const dataset = bigquery.dataset(config.stgDataset);
  const target = dataset.table(table);
  const info = await stat(file);

  if (info.size === 0) {
    await target.delete({ ignoreNotFound: true });
    await dataset.createTable(table, { schema: { fields: schemaFor(table) } });
    console.log(`[etl-mart] ${table}: tabla vacía creada`);
    return;
  }

  const [job] = await target.load(file, {
    sourceFormat: 'NEWLINE_DELIMITED_JSON',
    writeDisposition: 'WRITE_TRUNCATE',
    createDisposition: 'CREATE_IF_NEEDED',
    autodetect: false,
    schema: { fields: schemaFor(table) },
    maxBadRecords: 0,
    ignoreUnknownValues: false,
    location: config.location
  });
  await (job as unknown as { promise: () => Promise<unknown> }).promise();
  console.log(`[etl-mart] ${table}: cargada en ${config.stgDataset}`);
}

export async function loadAll(files: Record<ExtractTable, string>): Promise<void> {
  for (const [table, file] of Object.entries(files) as Array<[ExtractTable, string]>) {
    await loadTable(table, file);
  }
}
