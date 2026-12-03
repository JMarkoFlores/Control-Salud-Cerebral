import { KpiService } from './kpi.service';
import { EvaluacionRepository } from '../repositories/evaluacion.repository';
import { LogroRepository } from '../repositories/logro.repository';
import { HabitoRepository } from '../repositories/habito.repository';
import { ControlRepository } from '../repositories/control.repository';
import { PESOS_SALUD_CEREBRAL, CATEGORIAS_RIESGO } from '../config/constants';
import {
  getMondayOfCurrentWeek,
  getSundayOfCurrentWeek,
  getFirstDayOfMonth,
  formatDateYMD,
  parseToDate,
} from '../utils/dateUtils';

export class EvaluacionService {
  private kpiService = new KpiService();
  private evalRepo = new EvaluacionRepository();
  private logroRepo = new LogroRepository();
  private habitoRepo = new HabitoRepository();
  private controlRepo = new ControlRepository();

  /**
   * Recalcula la evaluación de salud cerebral y evalúa logros de forma inmediata
   */
  async recalcularSaludCerebral(personaId: number): Promise<any> {
    const monday = getMondayOfCurrentWeek();
    const sunday = getSundayOfCurrentWeek();
    const periodo = `W-${monday}`;

    // 1. Obtener los 3 KPIs
    const [caf, ccs, fcm] = await Promise.all([
      this.kpiService.calcularCAF(personaId, monday),
      this.kpiService.calcularCCS(personaId, monday),
      this.kpiService.calcularFCM(personaId),
    ]);

    // Subpuntajes normalizados a 100 (con tope)
    const puntajeActividad = Math.min(100, Math.max(0, caf.porcentaje ?? 0));
    const puntajeSocial = Math.min(100, Math.max(0, ccs.porcentaje ?? 0));
    const puntajeCardiometabolico = Math.min(100, Math.max(0, fcm.porcentaje ?? 0));

    // Puntaje total ponderado
    const puntajeTotalRaw =
      (puntajeActividad * PESOS_SALUD_CEREBRAL.ACTIVIDAD_FISICA) +
      (puntajeSocial * PESOS_SALUD_CEREBRAL.CONTACTO_SOCIAL) +
      (puntajeCardiometabolico * PESOS_SALUD_CEREBRAL.CARDIOMETABOLICO);

    const puntajeTotal = Math.round(puntajeTotalRaw * 10) / 10;

    // Categoría de riesgo
    const categoriaRiesgo = this.clasificarRiesgo(puntajeTotal);

    // 2. Guardar en base de datos
    await this.evalRepo.saveEvaluacion({
      persona_id: personaId,
      periodo_referencia: periodo,
      puntaje_total: puntajeTotal,
      puntaje_actividad: puntajeActividad,
      puntaje_social: puntajeSocial,
      puntaje_cardiometabolico: puntajeCardiometabolico,
      categoria_riesgo: categoriaRiesgo,
      version_algoritmo: 'v1.0',
    });

    // 3. Evaluar y otorgar logros automáticamente
    await this.evaluarLogros(personaId, periodo, {
      caf,
      ccs,
      fcm,
      puntajeTotal,
      monday,
      sunday,
    });

    return {
      periodo,
      puntajeTotal,
      puntajeActividad,
      puntajeSocial,
      puntajeCardiometabolico,
      categoriaRiesgo,
      categoriaDetalle: CATEGORIAS_RIESGO[categoriaRiesgo],
      caf,
      ccs,
      fcm,
    };
  }

  private async evaluarLogros(
    personaId: number,
    periodo: string,
    data: { caf: any; ccs: any; fcm: any; puntajeTotal: number; monday: string; sunday: string }
  ): Promise<void> {
    try {
      // LOG-01: Primer Paso Activo (si tiene al menos 1 sesión válida histórica)
      const sesiones = await this.habitoRepo.getSesionesFisicas(personaId, '2020-01-01', '2030-12-31', true);
      if (sesiones.length > 0) {
        await this.logroRepo.otorgarLogroSiNoExiste(personaId, 'LOG-01', 'PERMANENTE');
      }

      // LOG-02: Semana Dorada Física (CAF >= 100%)
      if ((data.caf.porcentaje ?? 0) >= 100) {
        await this.logroRepo.otorgarLogroSiNoExiste(personaId, 'LOG-02', periodo);
      }

      // LOG-03: Vínculo Social Constante (CCS >= 100%)
      if ((data.ccs.porcentaje ?? 0) >= 100) {
        await this.logroRepo.otorgarLogroSiNoExiste(personaId, 'LOG-03', periodo);
      }

      // LOG-04: Corazón y Mente Protegidos (FCM = 100%)
      if (data.fcm.porcentaje === 100) {
        await this.logroRepo.otorgarLogroSiNoExiste(personaId, 'LOG-04', periodo);
      }

      // LOG-05: Constancia Trujillana (Todos los días de la semana confirmados)
      const confirmaciones = await this.habitoRepo.getConfirmacionesSemana(personaId, data.monday, data.sunday);
      const diasConfirmados = new Set(confirmaciones.map(c => c.fecha));
      if (diasConfirmados.size >= 7) {
        await this.logroRepo.otorgarLogroSiNoExiste(personaId, 'LOG-05', periodo);
      }

      // LOG-06: Puntaje de Excelencia (Puntaje Total >= 80)
      if (data.puntajeTotal >= 80) {
        await this.logroRepo.otorgarLogroSiNoExiste(personaId, 'LOG-06', periodo);
      }
    } catch (e: any) {
      console.warn('[EvaluacionService] Error al evaluar logros:', e.message);
    }
  }

  private clasificarRiesgo(puntajeTotal: number): 'BAJO' | 'MODERADO' | 'ALTO' {
    if (puntajeTotal >= 80) return 'BAJO';
    if (puntajeTotal >= 50) return 'MODERADO';
    return 'ALTO';
  }

  private mesReferenciaSemana(monday: string, sunday: string, currentMonday: string): string {
    return monday === currentMonday ? getFirstDayOfMonth() : getFirstDayOfMonth(sunday);
  }

  /**
   * Lista todas las semanas desde que el titular empezó a usar la plataforma hasta la semana actual,
   * con su puntaje cerebral, desglose por pilar, variación semanal y conteos resumidos.
   */
  async getEvolucionSemanal(personaId: number) {
    await this.recalcularSaludCerebral(personaId);

    const [historial, fechaInicio] = await Promise.all([
      this.evalRepo.getHistorialEvaluaciones(personaId),
      this.evalRepo.getFechaInicioParticipacion(personaId),
    ]);

    const currentMonday = getMondayOfCurrentWeek();
    const startMonday = fechaInicio ? getMondayOfCurrentWeek(fechaInicio) : currentMonday;

    const evalPorPeriodo = new Map<string, any>();
    for (const ev of historial) {
      if (!evalPorPeriodo.has(ev.periodo_referencia)) {
        evalPorPeriodo.set(ev.periodo_referencia, ev);
      }
    }

    // Construir secuencia cronológica de lunes desde startMonday hasta currentMonday
    const mondays: string[] = [];
    const cursor = parseToDate(`${startMonday} 00:00:00`);
    let guard = 0;
    while (formatDateYMD(cursor) <= currentMonday && guard < 156) {
      mondays.push(formatDateYMD(cursor));
      cursor.setDate(cursor.getDate() + 7);
      guard++;
    }
    if (mondays.length === 0) mondays.push(currentMonday);

    const controlesPorMes = new Map<string, any[]>();
    const cronologicas: any[] = [];

    for (const monday of mondays) {
      const sunday = getSundayOfCurrentWeek(monday);
      const periodo = `W-${monday}`;
      const mesPeriodo = this.mesReferenciaSemana(monday, sunday, currentMonday);

      if (!controlesPorMes.has(mesPeriodo)) {
        const controlesMes = await this.controlRepo.getControlesProgramadosMes(
          personaId,
          mesPeriodo,
          monday === currentMonday,
        );
        controlesPorMes.set(mesPeriodo, controlesMes);
      }

      const [sesiones, contactos] = await Promise.all([
        this.habitoRepo.getSesionesFisicas(personaId, monday, sunday, true),
        this.habitoRepo.getContactosSociales(personaId, monday, sunday, true),
      ]);

      const controlesMes = controlesPorMes.get(mesPeriodo) || [];
      const totalMinutos = sesiones.reduce((sum: number, s: any) => sum + Number(s.duracion_minutos || 0), 0);
      const diasSociales = new Set(
        contactos.map((c: any) => (typeof c.fecha_hora === 'string' ? c.fecha_hora.slice(0, 10) : formatDateYMD(c.fecha_hora))),
      ).size;
      const controlesEnMeta = controlesMes.filter((c: any) => c.dentro_de_meta === 1 || c.dentro_de_meta === true).length;
      const controlesRealizados = controlesMes.filter((c: any) => c.resultado_id !== null && c.resultado_id !== undefined).length;

      const saved = evalPorPeriodo.get(periodo);
      let puntajeTotal: number;
      let puntajeActividad: number;
      let puntajeSocial: number;
      let puntajeCardiometabolico: number;
      let categoriaRiesgo: 'BAJO' | 'MODERADO' | 'ALTO';

      if (saved) {
        puntajeTotal = Number(saved.puntaje_total);
        puntajeActividad = Number(saved.puntaje_actividad);
        puntajeSocial = Number(saved.puntaje_social);
        puntajeCardiometabolico = Number(saved.puntaje_cardiometabolico);
        categoriaRiesgo = saved.categoria_riesgo;
      } else {
        const [caf, ccs] = await Promise.all([
          this.kpiService.calcularCAF(personaId, monday),
          this.kpiService.calcularCCS(personaId, monday),
        ]);
        const fcmPct = controlesMes.length > 0 ? (controlesEnMeta / controlesMes.length) * 100 : 0;
        puntajeActividad = Math.min(100, Math.max(0, caf.porcentaje ?? 0));
        puntajeSocial = Math.min(100, Math.max(0, ccs.porcentaje ?? 0));
        puntajeCardiometabolico = Math.min(100, Math.max(0, Math.round(fcmPct * 10) / 10));
        puntajeTotal = Math.round(
          ((puntajeActividad * PESOS_SALUD_CEREBRAL.ACTIVIDAD_FISICA) +
            (puntajeSocial * PESOS_SALUD_CEREBRAL.CONTACTO_SOCIAL) +
            (puntajeCardiometabolico * PESOS_SALUD_CEREBRAL.CARDIOMETABOLICO)) * 10,
        ) / 10;
        categoriaRiesgo = this.clasificarRiesgo(puntajeTotal);
      }

      const prev = cronologicas[cronologicas.length - 1];
      const deltaPuntaje = prev ? Math.round((puntajeTotal - prev.puntajeTotal) * 10) / 10 : null;

      cronologicas.push({
        periodo,
        inicioSemana: monday,
        finSemana: sunday,
        mesControles: mesPeriodo,
        esSemanaActual: monday === currentMonday,
        puntajeTotal,
        categoriaRiesgo,
        desglosePilares: {
          actividadFisica: puntajeActividad,
          contactoSocial: puntajeSocial,
          cardiometabolico: puntajeCardiometabolico,
        },
        deltaPuntaje,
        resumenRegistros: {
          totalSesiones: sesiones.length,
          totalMinutos,
          totalContactos: contactos.length,
          diasSociales,
          controlesEnMeta,
          controlesRealizados,
          totalControlesMes: controlesMes.length,
        },
      });
    }

    return {
      fechaInicioParticipacion: fechaInicio,
      semanas: [...cronologicas].reverse(),
    };
  }

  /**
   * Detalle completo de una semana específica: sesiones físicas, contactos sociales
   * y controles cardiometabólicos del mes asociado.
   */
  async getDetalleSemana(personaId: number, fechaReferencia: string) {
    const currentMonday = getMondayOfCurrentWeek();
    const monday = getMondayOfCurrentWeek(fechaReferencia);
    const sunday = getSundayOfCurrentWeek(monday);
    const periodo = `W-${monday}`;
    const mesPeriodo = this.mesReferenciaSemana(monday, sunday, currentMonday);

    if (monday === currentMonday) {
      await this.recalcularSaludCerebral(personaId);
    }

    const [sesiones, contactos, metaAct, metaSoc, controlesMes, historial] = await Promise.all([
      this.habitoRepo.getSesionesFisicas(personaId, monday, sunday, true),
      this.habitoRepo.getContactosSociales(personaId, monday, sunday, true),
      this.habitoRepo.getMetaVigente(personaId, 'ACTIVIDAD_FISICA', monday),
      this.habitoRepo.getMetaVigente(personaId, 'CONTACTO_SOCIAL', monday),
      this.controlRepo.getControlesProgramadosMes(personaId, mesPeriodo, monday === currentMonday),
      this.evalRepo.getHistorialEvaluaciones(personaId),
    ]);

    const saved = historial.find((ev: any) => ev.periodo_referencia === periodo);
    const totalMinutos = sesiones.reduce((sum: number, s: any) => sum + Number(s.duracion_minutos || 0), 0);
    const diasUnicos = new Set(
      contactos.map((c: any) => (typeof c.fecha_hora === 'string' ? c.fecha_hora.slice(0, 10) : formatDateYMD(c.fecha_hora))),
    ).size;
    const controlesEnMeta = controlesMes.filter((c: any) => c.dentro_de_meta === 1 || c.dentro_de_meta === true).length;
    const controlesRealizados = controlesMes.filter((c: any) => c.resultado_id !== null && c.resultado_id !== undefined).length;

    let puntajeTotal: number;
    let puntajeActividad: number;
    let puntajeSocial: number;
    let puntajeCardiometabolico: number;
    let categoriaRiesgo: 'BAJO' | 'MODERADO' | 'ALTO';

    if (saved) {
      puntajeTotal = Number(saved.puntaje_total);
      puntajeActividad = Number(saved.puntaje_actividad);
      puntajeSocial = Number(saved.puntaje_social);
      puntajeCardiometabolico = Number(saved.puntaje_cardiometabolico);
      categoriaRiesgo = saved.categoria_riesgo;
    } else {
      const [caf, ccs] = await Promise.all([
        this.kpiService.calcularCAF(personaId, monday),
        this.kpiService.calcularCCS(personaId, monday),
      ]);
      const fcmPct = controlesMes.length > 0 ? (controlesEnMeta / controlesMes.length) * 100 : 0;
      puntajeActividad = Math.min(100, Math.max(0, caf.porcentaje ?? 0));
      puntajeSocial = Math.min(100, Math.max(0, ccs.porcentaje ?? 0));
      puntajeCardiometabolico = Math.min(100, Math.max(0, Math.round(fcmPct * 10) / 10));
      puntajeTotal = Math.round(
        ((puntajeActividad * PESOS_SALUD_CEREBRAL.ACTIVIDAD_FISICA) +
          (puntajeSocial * PESOS_SALUD_CEREBRAL.CONTACTO_SOCIAL) +
          (puntajeCardiometabolico * PESOS_SALUD_CEREBRAL.CARDIOMETABOLICO)) * 10,
      ) / 10;
      categoriaRiesgo = this.clasificarRiesgo(puntajeTotal);
    }

    return {
      semana: {
        periodo,
        inicioSemana: monday,
        finSemana: sunday,
        esSemanaActual: monday === currentMonday,
        puntajeTotal,
        categoriaRiesgo,
        desglosePilares: {
          actividadFisica: puntajeActividad,
          contactoSocial: puntajeSocial,
          cardiometabolico: puntajeCardiometabolico,
        },
      },
      actividadFisica: {
        totalMinutos,
        metaMinutos: metaAct?.valor_meta ?? 150,
        sesiones,
      },
      contactoSocial: {
        diasUnicos,
        metaDias: metaSoc?.valor_meta ?? 3,
        contactos,
      },
      cardiometabolico: {
        mesPeriodo,
        enMeta: controlesEnMeta,
        conResultado: controlesRealizados,
        totalProgramados: controlesMes.length,
        controles: controlesMes,
      },
    };
  }
}
