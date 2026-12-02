import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { config } from './config';
import { bigquery } from './load';

const SQL_DIR = process.env.SQL_DIR?.trim() || path.resolve(__dirname, '..', 'sql');

function replacements(runId: string): Record<string, string> {
  return {
    PROJECT_ID: config.projectId,
    LOCATION: config.location,
    STG: config.stgDataset,
    MART: config.martDataset,
    BI: config.biDataset,
    RUN_ID: runId
  };
}

export async function runSqlFile(fileName: string, runId: string): Promise<void> {
  const template = await readFile(path.join(SQL_DIR, fileName), 'utf8');
  const query = Object.entries(replacements(runId)).reduce(
    (text, [key, value]) => text.split(`{{${key}}}`).join(value),
    template
  );
  console.log(`[etl-mart] ejecutando ${fileName}`);
  await bigquery.query({
    query,
    location: config.location,
    maximumBytesBilled: String(config.maxBytesBilled),
    useLegacySql: false
  });
}
