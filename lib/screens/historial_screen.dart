import 'package:flutter/material.dart';

import '../app_state.dart';
import '../database/app_database.dart';
import '../models/models.dart';
import '../theme/app_themes.dart';
import '../utils/formatters.dart';
import '../utils/lima_time.dart';
import '../utils/comprobante.dart';
import '../utils/reporte_imagen.dart';
import '../widgets/glass_card.dart';
import '../widgets/medios_pago_chart.dart';
import '../widgets/turno_widgets.dart';
import '../theme/tipografia.dart';

class _DatosHistorial {
  final Map<String, TurnoLite> porFecha;
  _DatosHistorial(this.porFecha);
}

/// Historial en calendario: los días con turno aperturado se marcan como "trabajados".
class HistorialScreen extends StatefulWidget {
  const HistorialScreen({super.key});
  @override
  State<HistorialScreen> createState() => _HistorialScreenState();
}

class _HistorialScreenState extends State<HistorialScreen> {
  Future<_DatosHistorial>? _futuro;
  Object? _huella;
  late DateTime _mes = DateTime(LimaTime.now().year, LimaTime.now().month);
  late String _seleccionado = LimaTime.hoy(); // por defecto: hoy
  Future<DatosMedios>? _medios;
  String? _mediosMes;

  void _cambiarMes(int delta) => setState(() {
        _mes = DateTime(_mes.year, _mes.month + delta);
        _mediosMes = null;
      });

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = paletaDe(context);
    // Recarga cuando cambian los datos de hoy.
    final huella = Object.hash(s.turnoHoy?.id, s.turnoHoy?.horaCierre, s.resumenHoy?.ingresos,
        s.resumenHoy?.egresos, s.resumenHoy?.numCarreras);
    if (_futuro == null || huella != _huella) {
      _huella = huella;
      _futuro = s.db.historial().then((l) => _DatosHistorial({for (final t in l) t.turno.fecha: t}));
      _mediosMes = null;
    }
    final claveMes = '${_mes.year}-${_mes.month}-$huella';
    if (_mediosMes != claveMes) {
      _mediosMes = claveMes;
      final ini = LimaTime.diaDe(DateTime(_mes.year, _mes.month, 1));
      final fin = LimaTime.diaDe(DateTime(_mes.year, _mes.month + 1, 0));
      _medios = s.db.mediosPagoEntre(ini, fin);
    }

    return FutureBuilder<_DatosHistorial>(
      future: _futuro,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('No se pudo cargar el historial', style: TextStyle(color: p.textoSuave)));
        }
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final datos = snap.data!.porFecha;
        final delMes = datos.values.where((t) {
          final d = LimaTime.parseDia(t.turno.fecha);
          return d.year == _mes.year && d.month == _mes.month;
        }).toList();
        final ingresosMes = delMes.fold(0.0, (a, t) => a + t.ingresos);
        final netoMes = delMes.fold(0.0, (a, t) => a + t.neto);
        final carrerasMes = delMes.fold(0, (a, t) => a + t.carreras);
        final sel = datos[_seleccionado];

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
          children: [
            Text('Historial', style: Theme.of(context).textTheme.headlineMedium),
            Text('Los días que aperturaste aparecen marcados', style: TextStyle(color: p.textoSuave)),
            const SizedBox(height: 14),
            _Calendario(
              mes: _mes,
              trabajados: datos.keys.toSet(),
              seleccionado: _seleccionado,
              hoy: LimaTime.hoy(),
              onDia: (f) => setState(() => _seleccionado = f),
              onMes: _cambiarMes,
            ),
            const SizedBox(height: 14),

            // ── Día seleccionado ──
            GlassCard(
              glow: sel != null,
              onTap: sel == null
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetalleTurnoScreen(item: sel))),
              child: sel == null
                  ? Row(children: [
                      Icon(Icons.event_busy, color: p.textoSuave),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${fechaLarga(LimaTime.parseDia(_seleccionado))}\n'
                          '${_seleccionado == LimaTime.hoy() ? 'Hoy aún no aperturas tu día.' : 'No trabajaste este día.'}',
                          style: TextStyle(color: p.textoSuave),
                        ),
                      ),
                    ])
                  : Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(fechaLarga(LimaTime.parseDia(_seleccionado)),
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          Text(
                            '${sel.carreras} carreras · ${LimaTime.hhmm(sel.turno.horaApertura)}'
                            '${sel.turno.abierto ? ' · en curso' : ''}',
                            style: TextStyle(color: p.textoSuave, fontSize: 13),
                          ),
                          Text('Ingresos ${soles(sel.ingresos)} · Gastos ${soles(sel.egresos)}',
                              style: TextStyle(color: p.textoSuave, fontSize: 13)),
                        ]),
                      ),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(soles(sel.neto),
                            style: TextStyle(
                                fontFamily: Tipografia.titulo,
                                fontWeight: FontWeight.w700,
                                fontSize: 28,
                                color: sel.neto >= 0 ? p.acento : p.egreso)),
                        Text('Ver detalle ›', style: TextStyle(color: p.textoSuave, fontSize: 12)),
                      ]),
                    ]),
            ),
            const SizedBox(height: 14),

            // ── Resumen del mes ──
            GlassCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Resumen de ${_nombreMes(_mes).toLowerCase()}', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                Row(children: [
                  _Dato('Días trabajados', '${delMes.length}'),
                  _Dato('Carreras', '$carrerasMes'),
                  _Dato('Ingresos', soles(ingresosMes)),
                  _Dato('Neto', soles(netoMes), color: netoMes >= 0 ? p.acento : p.egreso),
                ]),
                if (delMes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  NeonButton(
                    label: 'Compartir reporte del mes',
                    icon: Icons.share,
                    outlined: true,
                    height: 50,
                    fontSize: 18,
                    onPressed: () async {
                      try {
                        final medios = await (_medios ?? Future.value(<String, ({int carreras, double total})>{}));
                        final png = await reporteMesPng(nombreMes: '${_nombreMes(_mes)} ${_mes.year}', dias: delMes, medios: medios, p: p);
                        await compartirPng(png, 'reporte_${_mes.year}_${_mes.month}', texto: 'Reporte de ${_nombreMes(_mes)}');
                      } catch (e) {
                        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo compartir: $e')));
                      }
                    },
                  ),
                ],
              ]),
            ),
            const SizedBox(height: 14),

            // ── Medios de pago del mes ──
            FutureBuilder<DatosMedios>(
              future: _medios,
              builder: (context, m) => MediosPagoCard(
                titulo: 'Medios de pago · ${_nombreMes(_mes)}',
                datos: m.data ?? const {},
              ),
            ),
          ],
        );
      },
    );
  }
}

String _nombreMes(DateTime d) {
  const n = ['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];
  return n[d.month - 1];
}

class _Dato extends StatelessWidget {
  const _Dato(this.titulo, this.valor, {this.color});
  final String titulo;
  final String valor;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(valor, style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 22, color: color)),
        ),
        Text(titulo, style: TextStyle(color: p.textoSuave, fontSize: 11)),
      ]),
    );
  }
}

/// Calendario mensual (lunes a domingo). Día trabajado = punto de color; hoy = anillo; seleccionado = relleno.
class _Calendario extends StatelessWidget {
  const _Calendario({
    required this.mes,
    required this.trabajados,
    required this.seleccionado,
    required this.hoy,
    required this.onDia,
    required this.onMes,
  });

  final DateTime mes;
  final Set<String> trabajados;
  final String seleccionado;
  final String hoy;
  final ValueChanged<String> onDia;
  final ValueChanged<int> onMes;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    final primero = DateTime(mes.year, mes.month, 1);
    final diasMes = DateTime(mes.year, mes.month + 1, 0).day;
    final huecos = primero.weekday - 1; // lunes = 0
    final esMesActual = mes.year == LimaTime.now().year && mes.month == LimaTime.now().month;

    return GlassCard(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
      child: Column(children: [
        Row(children: [
          IconButton(onPressed: () => onMes(-1), icon: const Icon(Icons.chevron_left)),
          Expanded(
            child: Text('${_nombreMes(mes)} ${mes.year}',
                textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
          ),
          // No se navega a meses futuros.
          IconButton(onPressed: esMesActual ? null : () => onMes(1), icon: const Icon(Icons.chevron_right)),
        ]),
        Row(children: [
          for (final l in const ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
            Expanded(child: Center(child: Text(l, style: TextStyle(color: p.textoSuave, fontWeight: FontWeight.w700)))),
        ]),
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1,
          children: [
            for (var i = 0; i < huecos; i++) const SizedBox(),
            for (var d = 1; d <= diasMes; d++) _celda(context, p, DateTime(mes.year, mes.month, d)),
          ],
        ),
        const SizedBox(height: 6),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: p.ingreso, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text('Día trabajado', style: TextStyle(color: p.textoSuave, fontSize: 12)),
          const SizedBox(width: 16),
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.acento, width: 2)),
          ),
          const SizedBox(width: 6),
          Text('Hoy', style: TextStyle(color: p.textoSuave, fontSize: 12)),
        ]),
      ]),
    );
  }

  Widget _celda(BuildContext context, RutaPalette p, DateTime d) {
    final f = LimaTime.diaDe(d);
    final trabajado = trabajados.contains(f);
    final esHoy = f == hoy;
    final sel = f == seleccionado;
    final futuro = f.compareTo(hoy) > 0;
    final textoSel = p.claro ? Colors.white : const Color(0xFF031018);
    return Padding(
      padding: const EdgeInsets.all(3),
      child: GestureDetector(
        onTap: futuro ? null : () => onDia(f),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: sel ? p.gradienteAcento : null,
            border: esHoy && !sel ? Border.all(color: p.acento, width: 2) : null,
            boxShadow: sel ? [BoxShadow(color: p.acento.withValues(alpha: 0.5), blurRadius: 10)] : null,
          ),
          child: Stack(alignment: Alignment.center, children: [
            Text('${d.day}',
                style: TextStyle(
                  fontWeight: trabajado || esHoy ? FontWeight.w800 : FontWeight.w500,
                  color: sel ? textoSel : (futuro ? p.textoSuave.withValues(alpha: 0.4) : p.texto),
                )),
            if (trabajado)
              Positioned(
                bottom: 4,
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(color: sel ? textoSel : p.ingreso, shape: BoxShape.circle),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Detalle de un turno: carreras por monto, medios de pago, gastos y ganancia.
class DetalleTurnoScreen extends StatelessWidget {
  const DetalleTurnoScreen({super.key, required this.item});
  final TurnoLite item;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = paletaDe(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(fechaLarga(LimaTime.parseDia(item.turno.fecha))),
        actions: [
          IconButton(
            tooltip: 'Compartir reporte',
            icon: const Icon(Icons.share),
            onPressed: () async {
              try {
                final r = await s.db.resumenTurno(item.turno);
                final png = await reporteDiaPng(r, p);
                await compartirPng(png, 'reporte_${item.turno.fecha}', texto: 'Reporte del ${item.turno.fecha}');
              } catch (e) {
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo compartir: $e')));
              }
            },
          ),
        ],
      ),
      body: FutureBuilder<ResumenTurno>(
        future: s.db.resumenTurno(item.turno),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final r = snap.data!;
          final t = r.turno;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              GlassCard(
                glow: true,
                child: Column(children: [
                  Text(
                    'Apertura ${LimaTime.hhmm(t.horaApertura)}'
                    '${t.horaCierre != null ? ' · Cierre ${LimaTime.hhmm(t.horaCierre!)}' : ' · En curso'}',
                    style: TextStyle(color: p.textoSuave),
                  ),
                  const SizedBox(height: 10),
                  ResumenFinal(resumen: r),
                ]),
              ),
              const SizedBox(height: 14),
              ResumenPorMonto(resumen: r),
              const SizedBox(height: 14),
              MediosPagoCard(datos: r.porMedio),
              const SizedBox(height: 14),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Gastos', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    if (r.gastos.isEmpty) Text('Sin gastos.', style: TextStyle(color: p.textoSuave)),
                    for (final g in r.gastos)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
                          Expanded(
                            child: Text(
                              '${g.categoria}${g.nota != null ? ' · ${g.nota}' : ''}  (${LimaTime.hhmm(g.fechaHora)})',
                              style: TextStyle(color: p.textoSuave),
                            ),
                          ),
                          Text('-${soles(g.monto)}',
                              style: TextStyle(color: p.egreso, fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 20)),
                        ]),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ListaMovimientos(resumen: r, onCompartir: (m) => compartirComprobante(context, m.id)),
            ],
          );
        },
      ),
    );
  }
}
