import { Request, Response, NextFunction } from 'express';
import { getPool, sql } from '../config/database';
import { ORIGENES_POR_TIPO_CONTROL, OrigenResultadoControl, TipoControl } from '../config/constants';
import { ControlRepository } from '../repositories/control.repository';
import { EvaluacionService } from '../services/evaluacion.service';
import { getFirstDayOfMonth, formatDateDMY, formatDateYMD } from '../utils/dateUtils';
import { errorPlausibilidad, evaluarDentroDeMeta } from '../utils/limitesCardiometabolicos';

export class ControlController {
  private controlRepo = new ControlRepository();
  private evalService = new EvaluacionService();

  getControlesMes = async (req: Request, res: Response, next: NextFunction): Promise<void> => {
    try {
      const personaId = req.user!.persona_id;
      const mes = (req.query.mes as string) || getFirstDayOfMonth();

      const controles = await this.controlRepo.getControlesProgramadosMes(personaId, mes);
      res.json({ success: true, data: { mesPeriodo: mes, controles } });
    } catch (error) {
      next(error);
    }
  };

  crearControlProgramado = async (req: Request, res: Response, next: NextFunction): Promise<void> => {
    try {
      const personaId = req.user!.persona_id;
      const {
        tipo_control,
        mes_periodo,
        fecha_prevista,
        criterio_meta_texto,
        valor_meta_min,
        valor_meta_max,
        valor_meta_max_diast,
        unidad,
      } = req.body;

      if (!tipo_control || !mes_periodo || !fecha_prevista || !criterio_meta_texto || !unidad) {
        res.status(400).json({ success: false, error: { message: 'Faltan campos obligatorios para agendar el control.' } });
        return;
      }

      const controlId = await this.controlRepo.createControlProgramado({
        persona_id: personaId,
        tipo_control,
        mes_periodo,
        fecha_prevista,
        criterio_meta_texto,
        valor_meta_min: valor_meta_min ? parseFloat(valor_meta_min) : undefined,
        valor_meta_max: valor_meta_max ? parseFloat(valor_meta_max) : undefined,
        valor_meta_max_diast: valor_meta_max_diast ? parseFloat(valor_meta_max_diast) : undefined,
        unidad,
      });

      await this.evalService.recalcularSaludCerebral(personaId);

      res.status(201).json({
        success: true,
        data: { message: 'Control cardiometabólico programado con éxito.', controlId },
      });
    } catch (error) {
      next(error);
    }
  };

  getHistorialResultados = async (req: Request, res: Response, next: NextFunction): Promise<void> => {
    try {
      const personaId = req.user!.persona_id;
      const historial = await this.controlRepo.getHistorialResultados(personaId);
      res.json({ success: true, data: historial });
    } catch (error) {
      next(error);
    }
  };

  crearResultado = async (req: Request, res: Response, next: NextFunction): Promise<void> => {
    try {
      const personaId = req.user!.persona_id;
      const {
        control_id,
        tipo_control,
        fecha_medicion,
        valor_numerico,
        valor_sistolica,
        valor_diastolica,
        unidad,
        origen,
        es_referencia,
      } = req.body;

      if (!tipo_control || !fecha_medicion || !unidad) {
        res.status(400).json({ success: false, error: { message: 'Tipo de control, fecha y unidad son obligatorios.' } });
        return;
      }

      const origenesPermitidos = ORIGENES_POR_TIPO_CONTROL[tipo_control as TipoControl] as readonly string[] | undefined;
      if (!origenesPermitidos) {
        res.status(400).json({ success: false, error: { message: 'Tipo de control no válido.' } });
        return;
      }

      if (origen && typeof origen === 'string' && !origenesPermitidos.includes(origen)) {
        res.status(400).json({
          success: false,
          error: {
            message: `Origen no válido para ${tipo_control}. Valores permitidos: ${origenesPermitidos.join(', ')}.`,
          },
        });
        return;
      }

      const origenFinal: OrigenResultadoControl =
        typeof origen === 'string' && origenesPermitidos.includes(origen)
          ? (origen as OrigenResultadoControl)
          : (origenesPermitidos[0] as OrigenResultadoControl);

      // Validación de plausibilidad clínica del valor medido
      const errorValor = errorPlausibilidad(tipo_control, {
        sistolica: valor_sistolica,
        diastolica: valor_diastolica,
        numerico: valor_numerico,
      });
      if (errorValor) {
        res.status(400).json({ success: false, error: { message: errorValor } });
        return;
      }

      // Evaluar dentro_de_meta si está vinculado a un control programado del mes de la toma
      let finalControlId: number | null = control_id ? parseInt(control_id, 10) : null;
      let dentro_de_meta: boolean | null = null;

      const pool = await getPool();
      if (req.body.es_libre !== true) {
        const fechaBaseStr = typeof fecha_medicion === 'string' ? fecha_medicion.slice(0, 10) : formatDateYMD(fecha_medicion);
        const mesPeriodo = getFirstDayOfMonth(new Date(fechaBaseStr + 'T00:00:00'));

        // Si se envió un control_id de otro mes (p. ej. al cambiar la fecha de la toma), re-vincular al mes real de la fecha
        if (finalControlId) {
          const checkCtrl = await pool.request()
            .input('cid', sql.Int, finalControlId)
            .input('pid', sql.Int, personaId)
            .query(`
              SELECT CONVERT(VARCHAR(10), mes_periodo, 120) AS mes_periodo, tipo_control
              FROM control_programado
              WHERE control_id = @cid AND persona_id = @pid AND vigente = 1
            `);
          const row = checkCtrl.recordset[0];
          if (!row || row.mes_periodo !== mesPeriodo || row.tipo_control !== tipo_control) {
            finalControlId = null;
          }
        }

        if (!finalControlId) {
          await this.controlRepo.ensureControlesMes(personaId, mesPeriodo);
          const autoCtrl = await pool.request()
            .input('pid', sql.Int, personaId)
            .input('tc', sql.VarChar(30), tipo_control)
            .input('mes', sql.Date, mesPeriodo)
            .query(`
              SELECT TOP 1 control_id
              FROM control_programado
              WHERE persona_id = @pid AND tipo_control = @tc AND mes_periodo = @mes AND vigente = 1
            `);
          if (autoCtrl.recordset.length > 0) {
            finalControlId = autoCtrl.recordset[0].control_id;
          }
        }
      }

      if (finalControlId) {
        const ctrlRes = await pool.request()
          .input('cid', sql.Int, finalControlId)
          .query(`SELECT valor_meta_min, valor_meta_max, valor_meta_max_diast, criterio_meta_texto FROM control_programado WHERE control_id = @cid`);

        if (ctrlRes.recordset.length > 0) {
          const ctrl = ctrlRes.recordset[0];
          dentro_de_meta = evaluarDentroDeMeta(
            tipo_control,
            { sistolica: valor_sistolica, diastolica: valor_diastolica, numerico: valor_numerico },
            { min: ctrl.valor_meta_min, max: ctrl.valor_meta_max, maxDiast: ctrl.valor_meta_max_diast },
          );
        }
      }

      const { resultadoId, actualizado } = await this.controlRepo.upsertResultadoControl({
        control_id: finalControlId,
        persona_id: personaId,
        tipo_control,
        fecha_medicion,
        valor_numerico: valor_numerico ? parseFloat(valor_numerico) : null,
        valor_sistolica: valor_sistolica ? parseFloat(valor_sistolica) : null,
        valor_diastolica: valor_diastolica ? parseFloat(valor_diastolica) : null,
        unidad,
        origen: origenFinal,
        es_referencia: es_referencia !== undefined ? Boolean(es_referencia) : true,
        dentro_de_meta,
      });

      // Recalcular FCM y salud cerebral
      await this.evalService.recalcularSaludCerebral(personaId);

      res.status(actualizado ? 200 : 201).json({
        success: true,
        data: {
          message: actualizado
            ? 'Medición del mes actualizada exitosamente.'
            : 'Resultado clínico registrado exitosamente.',
          resultadoId,
          actualizado,
          dentro_de_meta,
        },
      });
    } catch (error) {
      next(error);
    }
  };

  getResumenConsultaMedica = async (req: Request, res: Response, next: NextFunction): Promise<void> => {
    try {
      const personaId = req.user!.persona_id;
      const historial = await this.controlRepo.getHistorialResultados(personaId, 20);

      const resumen = historial.map(r => ({
        tipo: r.tipo_control,
        fecha: formatDateDMY(r.fecha_medicion),
        valorTexto: r.tipo_control === 'Presión arterial' ? `${r.valor_sistolica}/${r.valor_diastolica} ${r.unidad}` : `${r.valor_numerico} ${r.unidad}`,
        enMeta: r.dentro_de_meta === 1 ? 'Sí (En meta)' : (r.dentro_de_meta === 0 ? 'No (Fuera de meta)' : 'Libre sin meta'),
        criterioMeta: r.criterio_meta_texto || 'Medición libre',
        origen: r.origen,
      }));

      res.json({
        success: true,
        data: {
          paciente: {
            nombres: req.user!.nombres,
            apellidos: req.user!.apellidos,
            codigo_interno: req.user!.codigo_interno,
          },
          fechaEmision: formatDateDMY(new Date()),
          totalMediciones: resumen.length,
          mediciones: resumen,
        },
      });
    } catch (error) {
      next(error);
    }
  };
}
