import { BigQuery } from '@google-cloud/bigquery';
import { env } from '../config/env';
import {
  ActividadTipoRow,
  ControlRow,
  DashboardRepository,
  FcmRow,
  FilterOption,
  FilterOptions,
  Filters,
  IndicatorRow,
  MetaInfo,
  WeeklyRow
} from '../types';
import { endOfMonth, formatMonthLabel, formatWeekLabel, monthOf, yearOf } from '../utils/date';
import { STATE_LABELS } from '../utils/calc';
import { TtlCache } from '../utils/cache';

type Row = Record<string, unknown>;

const DATA_STATE_LABELS: Record<string, string> = {
  CONFIRMADO: 'Confirmado',
  EN_CURSO: 'En curso',
  PENDIENTE: 'Pendiente',
  SIN_META: 'Sin meta',
  DENTRO_META: 'Dentro de meta',
  FUERA_META: 'Fuera de meta',
  META_INCOMPLETA: 'Meta incompleta',
  NO_PROGRAMADO: 'No programado',
  NO_VIGENTE: 'No vigente'
};
const PENDING_REASON_LABELS: Record<string, string> = {
  PENDIENTE: 'Pendiente',
  META_INCOMPLETA: 'Meta incompleta',
  NO_PROGRAMADO: 'No programado',
  SIN_META: 'Sin meta',
  NO_VIGENTE: 'No vigente'
};
const PERIOD_SITUATIONS: FilterOption[] = [
  { value: 'PERIODO_CERRADO', label: 'Periodo cerrado' },
  { value: 'PERIODO_EN_CURSO', label: 'Periodo en curso' },
  { value: 'NO_APLICA', label: 'No aplica' }
];

const NUMERIC_COLUMNS = new Set([
  'key_persona', 'key_ubicacion', 'edad', 'en_rango_edad', 'anio', 'semana',
  'trimestre', 'mes', 'numerador', 'denominador', 'porcentaje', 'es_evaluable',
  'periodo_cerrado', 'version_meta', 'minutos_realizados', 'meta_minutos_semanal',
  'dias_con_contacto', 'meta_dias_semanal', 'factores_evaluados',
  'factores_pendientes', 'factores_no_programados', 'factores_sin_seguimiento',
  'factores_dentro_meta', 'factores_previstos', 'resultado_referencia'
]);

function primitive(value: unknown): unknown {
  if (value === null || value === undefined) return null;
  if (typeof value === 'bigint') return Number(value);
  if (typeof value === 'object' && value !== null && 'value' in value) {
    return (value as { value: unknown }).value;
  }
  return value;
}

function dateOnly(value: unknown): unknown {
  const normalized = primitive(value);
  if (normalized instanceof Date) return normalized.toISOString().slice(0, 10);
  if (typeof normalized === 'string' && /^\d{4}-\d{2}-\d{2}/.test(normalized)) {
    return normalized.slice(0, 10);
  }
  return normalized;
}

function normalizeRow(source: Row): Row {
  const result: Row = {};
  for (const [key, raw] of Object.entries(source)) {
    const value = primitive(raw);
    if (value == null) {
      result[key] = null;
    } else if (value instanceof Date) {
      result[key] = dateOnly(value);
    } else if (NUMERIC_COLUMNS.has(key)) {
      const number = Number(value);
      result[key] = Number.isFinite(number) ? number : null;
    } else {
      result[key] = value;
    }
  }
  return result;
}

function unique<T>(items: T[]): T[] {
  return Array.from(new Set(items));
}

function sortText(items: string[]): string[] {
  return [...items].sort((a, b) => a.localeCompare(b, 'es'));
}

function options(values: string[], labels?: Record<string, string>): FilterOption[] {
  return values.map((value) => ({ value, label: labels?.[value] ?? value }));
}

function credentialsFromEnv(): Record<string, unknown> | undefined {
  const raw = env.BQ_CREDENTIALS_JSON?.trim();
  if (!raw) return undefined;
  const text = raw.startsWith('{') ? raw : Buffer.from(raw, 'base64').toString('utf8');
  try {
    return JSON.parse(text) as Record<string, unknown>;
  } catch {
    throw new Error('BQ_CREDENTIALS_JSON no contiene un JSON de service account válido.');
  }
}

class WhereBuilder {
  private readonly clauses: string[];
  private readonly parameters: Array<{ name: string; value: unknown }> = [];
  private next = 0;

  constructor(fixed: string[] = ["v.pais = 'Perú'", 'v.en_rango_edad = 1']) {
    this.clauses = [...fixed];
  }

  private bind(value: unknown, dateExpression = false): string {
    const name = `p${this.next++}`;
    this.parameters.push({ name, value });
    return dateExpression ? `DATE(@${name})` : `@${name}`;
  }

  equals(column: string, value: unknown, dateExpression = false): void {
    if (value !== undefined && value !== null && value !== '') {
      this.clauses.push(`${column} = ${this.bind(value, dateExpression)}`);
    }
  }

  in(column: string, values: unknown[], dateExpression = false): void {
    if (values.length === 0) return;
    this.clauses.push(
      `${column} IN (${values.map((value) => this.bind(value, dateExpression)).join(', ')})`
    );
  }

  where(): string {
    return this.clauses.length > 0 ? `WHERE ${this.clauses.join(' AND ')}` : '';
  }

  params(): Record<string, unknown> {
    return Object.fromEntries(this.parameters.map(({ name, value }) => [name, value]));
  }
}

export class BigQueryRepository implements DashboardRepository {
  private readonly bigquery = new BigQuery({
    projectId: env.BQ_PROJECT_ID,
    location: env.BQ_LOCATION,
    credentials: credentialsFromEnv() as never
  });
  private readonly metaCache = new TtlCache<MetaInfo>(env.CACHE_TTL_MS, 1);
  private readonly optionsCache = new TtlCache<FilterOptions>(env.CACHE_TTL_MS);

  private view(name: string): string {
    return `\`${env.BQ_PROJECT_ID}.${env.BQ_DATASET_BI}.${name}\``;
  }

  async close(): Promise<void> {
    // El cliente de BigQuery no mantiene un pool que cerrar.
  }

  private async query<T extends object>(
    viewName: string,
    filters: Filters,
    granularity: 'week' | 'month'
  ): Promise<T[]> {
    const where = new WhereBuilder();
    where.equals('v.departamento', filters.department);
    where.equals('v.provincia', filters.province);
    where.in('v.distrito', filters.districts);
    where.in('v.sexo', filters.sexes);
    where.in('v.grupo_edad', filters.ageGroups);
    where.in('v.estado_persona', filters.personStates);
    where.equals('v.key_persona', filters.participant);
    if (filters.onlyClosed) where.equals('v.periodo_cerrado', 1);
    where.in('v.anio', filters.years);

    if (granularity === 'week') {
      if (filters.months.length > 0) {
        where.in('EXTRACT(MONTH FROM v.periodo)', filters.months);
      }
      where.in('v.periodo', filters.weeks, true);
    } else {
      if (filters.weeks.length > 0) {
        where.in(
          "FORMAT_DATE('%Y-%m', v.periodo)",
          unique(filters.weeks.map((week) => week.slice(0, 7)))
        );
      } else if (filters.months.length > 0) {
        where.in('v.mes', filters.months);
      }
    }

    const [rows] = await this.bigquery.query({
      query: `SELECT v.* FROM ${this.view(viewName)} AS v ${where.where()}`,
      location: env.BQ_LOCATION,
      params: where.params(),
      maximumBytesBilled: String(env.BQ_MAX_BYTES_BILLED),
      useLegacySql: false
    });
    return (rows as Row[]).map((row) => normalizeRow(row) as T);
  }

  async getMeta(): Promise<MetaInfo> {
    const cached = this.metaCache.get('meta');
    if (cached) return cached;

    const [rows] = await this.bigquery.query({
      query: `
        SELECT
          (SELECT MAX(fecha_corte) FROM ${this.view('v_Indicadores')} WHERE pais = 'Perú' AND en_rango_edad = 1) AS fechaCorte,
          (SELECT MAX(periodo) FROM ${this.view('v_IndicadoresSemanales')} WHERE pais = 'Perú' AND en_rango_edad = 1 AND periodo_cerrado = 1) AS lastClosedWeek,
          (SELECT MAX(periodo) FROM ${this.view('v_IndicadorFCM')} WHERE pais = 'Perú' AND en_rango_edad = 1 AND periodo_cerrado = 1) AS lastClosedMonth`,
      location: env.BQ_LOCATION,
      maximumBytesBilled: String(env.BQ_MAX_BYTES_BILLED),
      useLegacySql: false
    });
    const row = normalizeRow((rows[0] ?? {}) as Row);
    const fechaCorte = (row.fechaCorte as string | null) ?? null;
    const lastClosedWeek = (row.lastClosedWeek as string | null) ?? null;
    const lastClosedMonth = (row.lastClosedMonth as string | null) ?? null;
    let lastClosedWeekInLastClosedMonth: string | null = null;
    if (lastClosedMonth) {
      const weeks = await this.getWeeklyRows({
        years: [yearOf(lastClosedMonth)], months: [monthOf(lastClosedMonth)], weeks: [],
        districts: [], sexes: [], ageGroups: [], personStates: [], onlyClosed: true,
        cafState: [], ccsState: [], dataState: [], metaOrigin: [], controlType: [],
        resultOrigin: [], validation: [], pendingIndicator: [], pendingReason: [],
        periodSituation: [], compareBy: 'distrito'
      });
      lastClosedWeekInLastClosedMonth = weeks.reduce<string | null>(
        (latest, item) => item.periodo > (latest ?? '') ? item.periodo : latest, null
      );
    }
    const meta: MetaInfo = {
      source: 'bigquery', fechaCorte, lastClosedWeek, lastClosedMonth,
      lastClosedWeekInLastClosedMonth,
      defaults: {
        years: lastClosedWeek ? [yearOf(lastClosedWeek)] : [],
        months: lastClosedWeek ? [monthOf(lastClosedWeek)] : [],
        weeks: lastClosedWeek ? [lastClosedWeek] : [],
        from: lastClosedMonth ?? undefined,
        to: lastClosedMonth ? endOfMonth(lastClosedMonth) : undefined
      }
    };
    this.metaCache.set('meta', meta);
    return meta;
  }

  getWeeklyRows(filters: Filters): Promise<WeeklyRow[]> {
    return this.query<WeeklyRow>('v_IndicadoresSemanales', filters, 'week');
  }

  getActividadPorTipo(filters: Filters): Promise<ActividadTipoRow[]> {
    return this.query<ActividadTipoRow>('v_ActividadPorTipo', filters, 'week');
  }

  getFcmRows(filters: Filters): Promise<FcmRow[]> {
    return this.query<FcmRow>('v_IndicadorFCM', filters, 'month');
  }

  async getControlRows(filters: Filters): Promise<ControlRow[]> {
    const rows = await this.query<ControlRow>(
      'v_ControlesDetalle',
      { ...filters, onlyClosed: false },
      'month'
    );
    const withClosedFlag = rows.map((row) => ({
      ...row,
      periodo_cerrado: row.fin_periodo < row.fecha_corte ? 1 : 0
    }));
    return filters.onlyClosed
      ? withClosedFlag.filter((row) => row.periodo_cerrado === 1)
      : withClosedFlag;
  }

  async getIndicatorRows(filters: Filters): Promise<IndicatorRow[]> {
    const [weekly, fcm] = await Promise.all([
      this.getWeeklyRows(filters),
      this.getFcmRows(filters)
    ]);
    return [
      ...weekly.map((row) => ({ ...row, periodicidad: 'SEMANAL' as const } as IndicatorRow)),
      ...fcm.map((row) => ({ ...row, periodicidad: 'MENSUAL' as const } as IndicatorRow))
    ];
  }

  async getFilterOptions(filters: Filters): Promise<FilterOptions> {
    const cacheKey = JSON.stringify(filters);
    const cached = this.optionsCache.get(cacheKey);
    if (cached) return cached;
    const optionsResult = await this.loadFilterOptions(filters);
    this.optionsCache.set(cacheKey, optionsResult);
    return optionsResult;
  }

  private async loadFilterOptions(filters: Filters): Promise<FilterOptions> {
    const [weeklyFiltered, fcmFiltered, controlsFiltered, yearRows, monthRows, weekRows,
      locationRows, provinceRows, districtRows, sexRows, ageRows, stateRows, participantRows] = await Promise.all([
      this.getWeeklyRows(filters), this.getFcmRows(filters), this.getControlRows(filters),
      this.getIndicatorRows({ ...filters, years: [], months: [], weeks: [] }),
      this.getIndicatorRows({ ...filters, months: [], weeks: [] }),
      this.getWeeklyRows({ ...filters, weeks: [] }),
      this.getIndicatorRows({ ...filters, department: undefined, province: undefined, districts: [] }),
      this.getIndicatorRows({ ...filters, province: undefined, districts: [] }),
      this.getIndicatorRows({ ...filters, districts: [] }),
      this.getIndicatorRows({ ...filters, sexes: [] }),
      this.getIndicatorRows({ ...filters, ageGroups: [] }),
      this.getIndicatorRows({ ...filters, personStates: [] }),
      this.getIndicatorRows({ ...filters, participant: undefined })
    ]);
    const allFiltered = [...weeklyFiltered, ...fcmFiltered, ...controlsFiltered];
    const uniqueStrings = (values: Array<string | null | undefined>) => unique(values.filter((v): v is string => !!v));
    const cafStates = uniqueStrings(weeklyFiltered.filter((row) => row.codigo_indicador === 'CAF').map((row) => row.estado_indicador));
    const ccsStates = uniqueStrings(weeklyFiltered.filter((row) => row.codigo_indicador === 'CCS').map((row) => row.estado_indicador));
    const dataStates = uniqueStrings(allFiltered.map((row) => row.estado_datos));
    const pendingReasons = uniqueStrings([
      ...weeklyFiltered.filter((row) => ['PENDIENTE', 'SIN_META'].includes(row.estado_datos)).map((row) => row.estado_datos),
      ...controlsFiltered.filter((row) => ['PENDIENTE', 'META_INCOMPLETA', 'NO_PROGRAMADO', 'SIN_META', 'NO_VIGENTE'].includes(row.estado_datos)).map((row) => row.estado_datos)
    ]);
    const years = unique(yearRows.map((row) => yearOf(row.periodo))).sort((a, b) => b - a);
    const months = unique(monthRows.map((row) => monthOf(row.periodo))).sort((a, b) => a - b);
    const weeks = unique(weekRows.map((row) => row.periodo)).sort();
    const meta = await this.getMeta();
    return {
      years,
      months: months.map((month) => ({ value: String(month), label: formatMonthLabel(month) })),
      weeks: weeks.map((week) => ({ value: week, label: formatWeekLabel(week) })),
      departments: sortText(uniqueStrings(locationRows.map((row) => row.departamento))),
      provinces: sortText(uniqueStrings(provinceRows.map((row) => row.provincia))),
      districts: sortText(uniqueStrings(districtRows.map((row) => row.distrito))),
      sexes: options(sortText(uniqueStrings(sexRows.map((row) => row.sexo))), { M: 'Masculino', F: 'Femenino' }),
      ageGroups: ['30-39', '40-49', '50-59', '60-65'].filter((group) => ageRows.some((row) => row.grupo_edad === group)),
      personStates: sortText(uniqueStrings(stateRows.map((row) => row.estado_persona))),
      participants: unique(participantRows.map((row) => row.key_persona)).sort((a, b) => a - b),
      indicators: [
        { value: 'CAF', label: 'Actividad física' },
        { value: 'CCS', label: 'Contacto social' },
        { value: 'FCM', label: 'Cardiometabólicos' }
      ],
      cafStates: options(sortText(cafStates), STATE_LABELS as Record<string, string>),
      ccsStates: options(sortText(ccsStates), STATE_LABELS as Record<string, string>),
      dataStates: options(sortText(dataStates), DATA_STATE_LABELS),
      metaOrigins: sortText(uniqueStrings(weeklyFiltered.map((row) => row.origen_meta))),
      controlTypes: sortText(uniqueStrings(controlsFiltered.map((row) => row.tipo_control))),
      resultOrigins: sortText(uniqueStrings(controlsFiltered.map((row) => row.origen_resultado))),
      validations: sortText(uniqueStrings(controlsFiltered.map((row) => row.estado_validacion))),
      pendingReasons: options(sortText(pendingReasons), PENDING_REASON_LABELS),
      periodSituations: PERIOD_SITUATIONS,
      defaults: meta.defaults
    };
  }
}
