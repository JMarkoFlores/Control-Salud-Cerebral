import React, { useEffect, useState } from 'react';
import api from '../../api/client';
import { GaugeChart } from '../../components/GaugeChart';
import { formatDatePE, formatDateTimePE } from '../../utils/formatters';
import {
  Activity,
  Users,
  HeartPulse,
  TrendingUp,
  TrendingDown,
  Minus,
  Calendar,
  ArrowRight,
  X,
  CheckCircle2,
  XCircle,
  Clock,
} from 'lucide-react';
import {
  ResponsiveContainer,
  AreaChart,
  Area,
  XAxis,
  YAxis,
  CartesianGrid,
  Tooltip,
} from 'recharts';

interface SemanaResumen {
  periodo: string;
  inicioSemana: string;
  finSemana: string;
  mesControles: string;
  esSemanaActual: boolean;
  puntajeTotal: number;
  categoriaRiesgo: 'BAJO' | 'MODERADO' | 'ALTO';
  desglosePilares: {
    actividadFisica: number;
    contactoSocial: number;
    cardiometabolico: number;
  };
  deltaPuntaje: number | null;
  resumenRegistros: {
    totalSesiones: number;
    totalMinutos: number;
    totalContactos: number;
    diasSociales: number;
    controlesEnMeta: number;
    controlesRealizados: number;
    totalControlesMes: number;
  };
}

interface DetalleSemana {
  semana: {
    periodo: string;
    inicioSemana: string;
    finSemana: string;
    esSemanaActual: boolean;
    puntajeTotal: number;
    categoriaRiesgo: 'BAJO' | 'MODERADO' | 'ALTO';
    desglosePilares: {
      actividadFisica: number;
      contactoSocial: number;
      cardiometabolico: number;
    };
  };
  actividadFisica: {
    totalMinutos: number;
    metaMinutos: number;
    sesiones: any[];
  };
  contactoSocial: {
    diasUnicos: number;
    metaDias: number;
    contactos: any[];
  };
  cardiometabolico: {
    mesPeriodo: string;
    enMeta: number;
    conResultado: number;
    totalProgramados: number;
    controles: any[];
  };
}

const MESES_ES = [
  'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
  'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
];

function formatMesLabel(mesYmd: string): string {
  const [y, m] = mesYmd.split('-');
  const idx = parseInt(m, 10) - 1;
  return `${MESES_ES[idx] || m} ${y}`;
}

export const EvolucionCerebralTitular: React.FC = () => {
  const [semanas, setSemanas] = useState<SemanaResumen[]>([]);
  const [fechaInicio, setFechaInicio] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);

  const [semanaSeleccionada, setSemanaSeleccionada] = useState<SemanaResumen | null>(null);
  const [detalle, setDetalle] = useState<DetalleSemana | null>(null);
  const [loadingDetalle, setLoadingDetalle] = useState(false);

  const cargarEvolucion = async () => {
    try {
      setLoading(true);
      const res = await api.get('/dashboard/evolucion');
      if (res.data.success) {
        setSemanas(res.data.data.semanas || []);
        setFechaInicio(res.data.data.fechaInicioParticipacion || null);
      }
    } catch (err) {
      console.error('Error al cargar evolución cerebral:', err);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    cargarEvolucion();
  }, []);

  const abrirDetalleSemana = async (semana: SemanaResumen) => {
    setSemanaSeleccionada(semana);
    setDetalle(null);
    try {
      setLoadingDetalle(true);
      const res = await api.get(`/dashboard/evolucion/${semana.inicioSemana}`);
      if (res.data.success) {
        setDetalle(res.data.data);
      }
    } catch (err) {
      console.error('Error al cargar detalle de semana:', err);
    } finally {
      setLoadingDetalle(false);
    }
  };

  if (loading) {
    return (
      <div className="space-y-6 animate-pulse">
        <div className="h-24 bg-slate-200 rounded-2xl" />
        <div className="h-56 bg-slate-200 rounded-2xl" />
        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
          <div className="h-80 bg-slate-200 rounded-2xl" />
          <div className="h-80 bg-slate-200 rounded-2xl" />
        </div>
      </div>
    );
  }

  const semanaActual = semanas[0];
  const mejorPuntaje = semanas.reduce((max, s) => Math.max(max, s.puntajeTotal), 0);
  const dataGrafico = [...semanas].reverse().map((s) => ({
    semana: formatDatePE(s.inicioSemana).slice(0, 5),
    puntaje: s.puntajeTotal,
    fisico: s.desglosePilares.actividadFisica,
    social: s.desglosePilares.contactoSocial,
    cardio: s.desglosePilares.cardiometabolico,
  }));

  return (
    <div className="space-y-6">
      {/* Encabezado */}
      <div className="border-b border-health-border pb-4 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-extrabold text-health-dark">
            Control y Evolución de Puntaje Cerebral
          </h2>
          <p className="text-xs text-slate-500 mt-0.5">
            Historial semanal desde tu ingreso: Actividad Física (35%) + Contacto Social (35%) + Control Cardiometabólico mensual (30%). Haz clic en una tarjeta para ver tus registros.
          </p>
        </div>

        {fechaInicio && (
          <div className="inline-flex items-center gap-2 px-3 py-1.5 rounded-xl bg-white border border-health-border text-xs text-slate-600 shadow-sm shrink-0">
            <Calendar className="w-3.5 h-3.5 text-health-petroleo" />
            <span>
              En el programa desde <strong className="text-health-dark">{formatDatePE(fechaInicio)}</strong>
            </span>
          </div>
        )}
      </div>

      {/* Resumen + Gráfico de tendencia */}
      {semanas.length > 0 && (
        <div className="grid grid-cols-1 lg:grid-cols-3 gap-5">
          <div className="bg-white rounded-2xl border border-health-border p-5 shadow-card flex flex-col justify-between gap-4">
            <div>
              <span className="text-[11px] font-bold text-slate-400 uppercase tracking-wider block">
                Resumen de Progreso
              </span>
              <div className="mt-3 grid grid-cols-2 gap-3">
                <div className="p-3 rounded-xl bg-slate-50 border border-slate-100">
                  <span className="text-[10px] font-bold text-slate-500 uppercase block">Semana Actual</span>
                  <span className="text-2xl font-black text-health-petroleo mt-0.5 block">
                    {semanaActual?.puntajeTotal ?? 0} <span className="text-xs font-semibold text-slate-400">pts</span>
                  </span>
                </div>
                <div className="p-3 rounded-xl bg-slate-50 border border-slate-100">
                  <span className="text-[10px] font-bold text-slate-500 uppercase block">Mejor Semana</span>
                  <span className="text-2xl font-black text-emerald-600 mt-0.5 block">
                    {mejorPuntaje} <span className="text-xs font-semibold text-slate-400">pts</span>
                  </span>
                </div>
              </div>
            </div>

            <div className="pt-3 border-t border-slate-100 flex items-center justify-between text-xs">
              <span className="text-slate-500">
                Semanas registradas: <strong className="text-slate-800">{semanas.length}</strong>
              </span>
              {semanaActual?.deltaPuntaje !== null && semanaActual?.deltaPuntaje !== undefined ? (
                <span className={`inline-flex items-center gap-1 font-bold px-2.5 py-1 rounded-full ${
                  semanaActual.deltaPuntaje > 0
                    ? 'bg-emerald-50 text-emerald-700'
                    : semanaActual.deltaPuntaje < 0
                      ? 'bg-rose-50 text-rose-700'
                      : 'bg-slate-100 text-slate-600'
                }`}>
                  {semanaActual.deltaPuntaje > 0 ? (
                    <TrendingUp className="w-3.5 h-3.5" />
                  ) : semanaActual.deltaPuntaje < 0 ? (
                    <TrendingDown className="w-3.5 h-3.5" />
                  ) : (
                    <Minus className="w-3.5 h-3.5" />
                  )}
                  {semanaActual.deltaPuntaje > 0 ? `+${semanaActual.deltaPuntaje}` : semanaActual.deltaPuntaje} pts vs sem. ant.
                </span>
              ) : (
                <span className="text-[11px] text-slate-400 font-medium">Primera semana</span>
              )}
            </div>
          </div>

          <div className="lg:col-span-2 bg-white rounded-2xl border border-health-border p-5 shadow-card">
            <div className="flex items-center justify-between mb-3">
              <div>
                <h3 className="text-sm font-bold text-slate-800">Tendencia Semanal de Salud Cerebral</h3>
                <p className="text-[11px] text-slate-500">Evolución cronológica de tu puntaje global (0–100 pts)</p>
              </div>
            </div>
            <div className="h-44">
              <ResponsiveContainer width="100%" height="100%">
                <AreaChart data={dataGrafico} margin={{ top: 8, right: 12, left: -20, bottom: 0 }}>
                  <defs>
                    <linearGradient id="colorPuntajeCerebral" x1="0" y1="0" x2="0" y2="1">
                      <stop offset="5%" stopColor="#0F4C5C" stopOpacity={0.28} />
                      <stop offset="95%" stopColor="#0F4C5C" stopOpacity={0.02} />
                    </linearGradient>
                  </defs>
                  <CartesianGrid strokeDasharray="3 3" stroke="#E2E8F0" />
                  <XAxis dataKey="semana" tick={{ fontSize: 11, fill: '#64748B' }} />
                  <YAxis domain={[0, 100]} tick={{ fontSize: 11, fill: '#64748B' }} />
                  <Tooltip
                    contentStyle={{ borderRadius: 12, borderColor: '#E2E8F0', fontSize: 12 }}
                    formatter={(val: any) => [`${val} pts`, 'Salud Cerebral']}
                  />
                  <Area
                    type="monotone"
                    dataKey="puntaje"
                    stroke="#0F4C5C"
                    strokeWidth={2.5}
                    fill="url(#colorPuntajeCerebral)"
                    dot={{ r: 4, fill: '#10B981', stroke: '#0F4C5C', strokeWidth: 2 }}
                  />
                </AreaChart>
              </ResponsiveContainer>
            </div>
          </div>
        </div>
      )}

      {/* Grid de Tarjetas Semanales (mismo estilo de GaugeChart que Mi Dashboard) */}
      <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-6">
        {semanas.map((s) => {
          const delta = s.deltaPuntaje;
          const r = s.resumenRegistros;

          return (
            <GaugeChart
              key={s.periodo}
              title={`Semana ${formatDatePE(s.inicioSemana)} – ${formatDatePE(s.finSemana)}`}
              subtitle={`${s.esSemanaActual ? 'Semana actual • ' : ''}Control cardio: ${formatMesLabel(s.mesControles)}`}
              score={s.puntajeTotal}
              categoria={s.categoriaRiesgo}
              subscores={{
                actividad: s.desglosePilares.actividadFisica,
                social: s.desglosePilares.contactoSocial,
                cardio: s.desglosePilares.cardiometabolico,
              }}
              headerExtra={
                delta !== null ? (
                  <span
                    className={`text-[10px] font-bold px-2 py-0.5 rounded-full inline-flex items-center gap-1 ${
                      delta > 0
                        ? 'bg-emerald-50 text-emerald-700'
                        : delta < 0
                          ? 'bg-rose-50 text-rose-700'
                          : 'bg-slate-100 text-slate-500'
                    }`}
                  >
                    {delta > 0 ? `+${delta}` : delta} pts
                  </span>
                ) : (
                  <span className="text-[10px] font-semibold text-slate-400">Inicio</span>
                )
              }
              description={`${r.totalSesiones} sesión(es) (${r.totalMinutos} min) · ${r.diasSociales} día(s) social · ${r.controlesEnMeta}/${r.totalControlesMes} controles en meta`}
              onClick={() => abrirDetalleSemana(s)}
              footer={
                <div className="flex items-center justify-between text-xs font-bold text-health-petroleo group-hover:text-teal-900">
                  <span>Ver detalle de registros de la semana</span>
                  <ArrowRight className="w-4 h-4 group-hover:translate-x-1 transition-transform" />
                </div>
              }
            />
          );
        })}
      </div>

      {/* Modal de Detalle de la Semana */}
      {semanaSeleccionada && (
        <div
          onClick={() => setSemanaSeleccionada(null)}
          className="fixed inset-0 bg-slate-900/50 backdrop-blur-sm z-50 flex items-center justify-center p-4"
        >
          <div
            onClick={(e) => e.stopPropagation()}
            className="w-full max-w-3xl bg-white rounded-3xl shadow-modal border border-health-border max-h-[90vh] flex flex-col overflow-hidden"
          >
            {/* Cabecera Modal */}
            <div className="p-6 border-b border-slate-100 flex items-start justify-between gap-4 bg-slate-50/70">
              <div>
                <div className="flex items-center gap-2 flex-wrap">
                  <span className="text-[11px] font-bold px-2.5 py-0.5 rounded-full bg-health-petroleo text-white">
                    {semanaSeleccionada.esSemanaActual ? 'Semana Actual' : 'Semana Registrada'}
                  </span>
                  <span className="text-xs font-mono text-slate-500">{semanaSeleccionada.periodo}</span>
                </div>
                <h3 className="text-lg font-extrabold text-health-dark mt-1.5">
                  Del {formatDatePE(semanaSeleccionada.inicioSemana)} al {formatDatePE(semanaSeleccionada.finSemana)}
                </h3>
                <p className="text-xs text-slate-500 mt-0.5">
                  Puntaje global: <strong className="text-health-petroleo">{semanaSeleccionada.puntajeTotal} / 100 pts</strong>
                </p>
              </div>

              <button
                onClick={() => setSemanaSeleccionada(null)}
                className="p-2 rounded-xl border border-slate-200 text-slate-500 hover:bg-white hover:text-slate-800 transition-colors"
                aria-label="Cerrar detalle"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            {/* Contenido Modal */}
            <div className="p-6 overflow-y-auto space-y-6">
              {loadingDetalle || !detalle ? (
                <div className="space-y-4 animate-pulse">
                  <div className="h-24 bg-slate-100 rounded-2xl" />
                  <div className="h-24 bg-slate-100 rounded-2xl" />
                  <div className="h-32 bg-slate-100 rounded-2xl" />
                </div>
              ) : (
                <>
                  {/* 1. Actividad Física */}
                  <div className="rounded-2xl border border-slate-200 overflow-hidden">
                    <div className="px-4 py-3 bg-teal-50/60 border-b border-slate-200 flex items-center justify-between gap-2">
                      <div className="flex items-center gap-2">
                        <Activity className="w-4 h-4 text-health-petroleo" />
                        <h4 className="text-xs font-extrabold text-slate-800 uppercase tracking-wider">
                          Sesiones Físicas Registradas (35% • {detalle.semana.desglosePilares.actividadFisica} pts)
                        </h4>
                      </div>
                      <span className="text-xs font-bold text-health-petroleo">
                        {detalle.actividadFisica.totalMinutos} / {detalle.actividadFisica.metaMinutos} min
                      </span>
                    </div>

                    {detalle.actividadFisica.sesiones.length === 0 ? (
                      <p className="p-4 text-xs text-slate-400 italic">
                        No se registraron sesiones de actividad física en esta semana.
                      </p>
                    ) : (
                      <div className="divide-y divide-slate-100 text-xs">
                        {detalle.actividadFisica.sesiones.map((ses: any) => (
                          <div key={ses.sesion_id} className="px-4 py-2.5 flex items-center justify-between gap-3">
                            <div>
                              <span className="font-bold text-slate-800 block">{ses.tipo_actividad}</span>
                              <span className="text-[11px] text-slate-500 font-mono">
                                {formatDateTimePE(ses.fecha_hora)}
                              </span>
                            </div>
                            <div className="text-right">
                              <span className="font-extrabold text-health-petroleo block">
                                {ses.duracion_minutos} min
                              </span>
                              <span className="text-[10px] text-slate-400">{ses.origen}</span>
                            </div>
                          </div>
                        ))}
                      </div>
                    )}
                  </div>

                  {/* 2. Contacto Social */}
                  <div className="rounded-2xl border border-slate-200 overflow-hidden">
                    <div className="px-4 py-3 bg-emerald-50/60 border-b border-slate-200 flex items-center justify-between gap-2">
                      <div className="flex items-center gap-2">
                        <Users className="w-4 h-4 text-emerald-700" />
                        <h4 className="text-xs font-extrabold text-slate-800 uppercase tracking-wider">
                          Contactos Sociales Registrados (35% • {detalle.semana.desglosePilares.contactoSocial} pts)
                        </h4>
                      </div>
                      <span className="text-xs font-bold text-emerald-700">
                        {detalle.contactoSocial.diasUnicos} / {detalle.contactoSocial.metaDias} días
                      </span>
                    </div>

                    {detalle.contactoSocial.contactos.length === 0 ? (
                      <p className="p-4 text-xs text-slate-400 italic">
                        No se registraron interacciones sociales en esta semana.
                      </p>
                    ) : (
                      <div className="divide-y divide-slate-100 text-xs">
                        {detalle.contactoSocial.contactos.map((con: any) => (
                          <div key={con.contacto_id} className="px-4 py-2.5 flex items-center justify-between gap-3">
                            <div>
                              <span className="font-bold text-slate-800 block">{con.modalidad}</span>
                              <span className="text-[11px] text-slate-500 font-mono">
                                {formatDateTimePE(con.fecha_hora)}
                              </span>
                            </div>
                            <span className="text-[10px] font-semibold px-2 py-0.5 rounded-full bg-slate-100 text-slate-600">
                              {con.origen}
                            </span>
                          </div>
                        ))}
                      </div>
                    )}
                  </div>

                  {/* 3. Controles Cardiometabólicos del Mes */}
                  <div className="rounded-2xl border border-slate-200 overflow-hidden">
                    <div className="px-4 py-3 bg-rose-50/50 border-b border-slate-200 flex flex-col sm:flex-row sm:items-center justify-between gap-1">
                      <div className="flex items-center gap-2">
                        <HeartPulse className="w-4 h-4 text-rose-600" />
                        <h4 className="text-xs font-extrabold text-slate-800 uppercase tracking-wider">
                          Controles Cardiometabólicos — {formatMesLabel(detalle.cardiometabolico.mesPeriodo)} (30% • {detalle.semana.desglosePilares.cardiometabolico} pts)
                        </h4>
                      </div>
                      <span className="text-xs font-bold text-slate-700">
                        {detalle.cardiometabolico.enMeta} / {detalle.cardiometabolico.totalProgramados} en meta
                      </span>
                    </div>

                    {detalle.cardiometabolico.controles.length === 0 ? (
                      <p className="p-4 text-xs text-slate-400 italic">
                        No hubo controles cardiometabólicos programados para {formatMesLabel(detalle.cardiometabolico.mesPeriodo)}.
                      </p>
                    ) : (
                      <div className="divide-y divide-slate-100 text-xs">
                        {detalle.cardiometabolico.controles.map((ctrl: any) => {
                          const tiene = ctrl.resultado_id !== null && ctrl.resultado_id !== undefined;
                          const enMeta = Boolean(ctrl.dentro_de_meta);

                          return (
                            <div key={ctrl.control_id} className="px-4 py-3 flex items-center justify-between gap-3">
                              <div>
                                <span className="font-bold text-slate-800 block">{ctrl.tipo_control}</span>
                                <span className="text-[11px] text-slate-500">
                                  Meta: {ctrl.criterio_meta_texto}
                                  {tiene && ctrl.origen ? ` · Origen: ${ctrl.origen}` : ''}
                                </span>
                                {tiene && ctrl.fecha_medicion && (
                                  <span className="text-[10px] text-slate-400 font-mono block">
                                    Medido el {formatDateTimePE(ctrl.fecha_medicion)}
                                  </span>
                                )}
                              </div>

                              <div className="text-right shrink-0 flex flex-col items-end gap-1">
                                <span className="font-extrabold text-health-dark">
                                  {tiene
                                    ? ctrl.tipo_control === 'Presión arterial'
                                      ? `${ctrl.valor_sistolica}/${ctrl.valor_diastolica} ${ctrl.unidad}`
                                      : `${ctrl.valor_numerico} ${ctrl.unidad}`
                                    : 'Sin medición'}
                                </span>
                                {tiene ? (
                                  enMeta ? (
                                    <span className="inline-flex items-center gap-1 text-[10px] font-bold px-2 py-0.5 rounded-full bg-emerald-100 text-emerald-700">
                                      <CheckCircle2 className="w-3 h-3" /> En meta
                                    </span>
                                  ) : (
                                    <span className="inline-flex items-center gap-1 text-[10px] font-bold px-2 py-0.5 rounded-full bg-rose-100 text-rose-700">
                                      <XCircle className="w-3 h-3" /> Fuera de meta
                                    </span>
                                  )
                                ) : (
                                  <span className="inline-flex items-center gap-1 text-[10px] font-bold px-2 py-0.5 rounded-full bg-amber-100 text-amber-800">
                                    <Clock className="w-3 h-3" /> Pendiente
                                  </span>
                                )}
                              </div>
                            </div>
                          );
                        })}
                      </div>
                    )}
                  </div>
                </>
              )}
            </div>

            <div className="p-4 border-t border-slate-100 bg-slate-50/70 flex justify-end">
              <button
                onClick={() => setSemanaSeleccionada(null)}
                className="px-5 py-2 rounded-xl bg-health-petroleo text-white font-bold text-xs hover:bg-teal-900 transition-colors"
              >
                Cerrar
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
