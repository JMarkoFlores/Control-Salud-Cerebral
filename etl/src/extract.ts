import { createWriteStream } from 'node:fs';
import { mkdir, stat } from 'node:fs/promises';
import path from 'node:path';
import { Readable } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import { config } from './config';
import { EXTRACT_TABLES, ExtractTable } from './tables';

export async function extractTable(table: ExtractTable): Promise<string> {
  const response = await fetch(`${config.extractUrl}/${table}`, {
    headers: { Authorization: `Bearer ${config.extractToken}` }
  });
  if (!response.ok) {
    throw new Error(`[etl-mart] Extracción ${table} falló: HTTP ${response.status}`);
  }
  if (!response.body) {
    throw new Error(`[etl-mart] Extracción ${table} no devolvió cuerpo.`);
  }

  await mkdir(config.workDir, { recursive: true });
  const file = path.join(config.workDir, `${table}.ndjson`);
  await pipeline(Readable.fromWeb(response.body as never), createWriteStream(file));
  const info = await stat(file);
  console.log(`[etl-mart] ${table}: ${info.size} bytes`);
  return file;
}

export async function extractAll(): Promise<Record<ExtractTable, string>> {
  const files = {} as Record<ExtractTable, string>;
  for (const table of EXTRACT_TABLES) {
    files[table] = await extractTable(table);
  }
  return files;
}
