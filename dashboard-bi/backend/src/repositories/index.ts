import { DashboardRepository } from '../types';
import { env } from '../config/env';
import { BigQueryRepository } from './bigquery';
import { MockRepository } from './mock';
import { SqlServerRepository } from './sqlserver';

export function createRepository(): DashboardRepository {
  if (env.DATA_SOURCE === 'bigquery') return new BigQueryRepository();
  if (env.DATA_SOURCE === 'sqlserver') return new SqlServerRepository();
  return new MockRepository();
}
