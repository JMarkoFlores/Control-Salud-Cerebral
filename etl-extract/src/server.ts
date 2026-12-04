import crypto from 'crypto';
import express, { NextFunction, Request, Response } from 'express';
import rateLimit from 'express-rate-limit';
import { config } from './config';
import { closePool, getPool } from './db';
import { EXTRACT_TABLES, isExtractTable } from './tables';

const app = express();
app.disable('x-powered-by');
app.set('trust proxy', 1);

const limiter = rateLimit({
  windowMs: 60_000,
  limit: 120,
  standardHeaders: true,
  legacyHeaders: false
});

function safeEqual(left: string, right: string): boolean {
  const leftBuffer = Buffer.from(left);
  const rightBuffer = Buffer.from(right);
  return leftBuffer.length === rightBuffer.length && crypto.timingSafeEqual(leftBuffer, rightBuffer);
}

function authorize(req: Request, res: Response, next: NextFunction): void {
  const header = req.headers.authorization;
  if (!header || !header.startsWith('Bearer ')) {
    res.status(401).json({ error: 'Token de extracción requerido.' });
    return;
  }
  if (!safeEqual(header.slice('Bearer '.length), config.token)) {
    res.status(401).json({ error: 'Token de extracción inválido.' });
    return;
  }
  next();
}

// GET /health
app.get('/health', (_req, res) => {
  res.json({ ok: true, service: 'etl-extract', timeZone: process.env.TZ || 'America/Lima' });
});

// GET /v1/extract/:tabla
app.get('/v1/extract/:tabla', limiter, authorize, async (req: Request, res: Response) => {
  const table = req.params.tabla;
  if (!isExtractTable(table)) {
    res.status(404).json({ error: 'Tabla de extracción no permitida.' });
    return;
  }

  let request: ReturnType<Awaited<ReturnType<typeof getPool>>['request']> | null = null;
  try {
    const pool = await getPool();
    res.status(200);
    res.setHeader('Content-Type', 'application/x-ndjson; charset=utf-8');
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('X-Content-Type-Options', 'nosniff');

    request = pool.request();
    request.stream = true;

    // ponytail: escribir sin backpressure propio (buffer de Node soporta el
    // tamaño del piloto); el pause/resume previo detenía el flujo tras ~1.8k filas.
    request.on('row', (row: Record<string, unknown>) => {
      res.write(`${JSON.stringify(row)}\n`);
    });
    request.on('error', (error: Error) => {
      console.error(`[etl-extract] Error extrayendo ${table}:`, error.message);
      if (res.headersSent) {
        res.destroy(error);
      } else {
        res.status(500).json({ error: 'No fue posible extraer la tabla.' });
      }
    });
    request.on('done', () => {
      if (!res.writableEnded) res.end();
    });

    req.on('close', () => {
      if (!res.writableEnded) request?.cancel();
    });

    request.query(EXTRACT_TABLES[table]);
  } catch (error) {
    console.error(`[etl-extract] Error preparando ${table}:`, error);
    if (!res.headersSent) {
      res.status(500).json({ error: 'No fue posible preparar la extracción.' });
    } else {
      res.destroy(error instanceof Error ? error : undefined);
    }
  }
});

const server = app.listen(config.port, () => {
  console.log(`[etl-extract] escuchando en el puerto ${config.port}`);
});

async function shutdown(signal: string): Promise<void> {
  console.log(`[etl-extract] ${signal}; cerrando.`);
  server.close(async () => {
    await closePool().catch(() => undefined);
    process.exit(0);
  });
}

process.on('SIGTERM', () => void shutdown('SIGTERM'));
process.on('SIGINT', () => void shutdown('SIGINT'));
