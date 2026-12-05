import 'package:flutter/material.dart';

import '../app_state.dart';
import '../database/app_database.dart';
import '../models/models.dart';
import '../utils/formatters.dart';
import '../utils/lima_time.dart';
import '../widgets/glass_card.dart';
import '../widgets/turno_widgets.dart';

/// Lista de turnos anteriores por fecha.
class HistorialScreen extends StatefulWidget {
  const HistorialScreen({super.key});
  @override
  State<HistorialScreen> createState() => _HistorialScreenState();
}

class _HistorialScreenState extends State<HistorialScreen> {
  Future<List<TurnoLite>>? _futuro;
  Object? _huella;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = paletaDe(context);
    // Recarga cuando cambian los datos de hoy (o al abrir la pestaña por primera vez).
    final huella = Object.hash(s.turnoHoy?.id, s.turnoHoy?.horaCierre, s.resumenHoy?.ingresos, s.resumenHoy?.egresos);
    if (_futuro == null || huella != _huella) {
      _huella = huella;
      _futuro = s.db.historial();
    }
    return FutureBuilder<List<TurnoLite>>(
      future: _futuro,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('No se pudo cargar el historial', style: TextStyle(color: p.textoSuave)));
        }
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final lista = snap.data!;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
          children: [
            Text('Historial', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 4),
            Text('Tus turnos por fecha', style: TextStyle(color: p.textoSuave)),
            const SizedBox(height: 14),
            if (lista.isEmpty)
              GlassCard(
                child: Row(children: [
                  Icon(Icons.history, color: p.textoSuave),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Aún no tienes turnos. Apertura tu día desde Inicio.', style: TextStyle(color: p.textoSuave))),
                ]),
              ),
            for (final t in lista)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GlassCard(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetalleTurnoScreen(item: t))),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(fechaLarga(LimaTime.parseDia(t.turno.fecha)),
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                            const SizedBox(height: 2),
                            Text(
                              '${t.carreras} carreras · ${LimaTime.hhmm(t.turno.horaApertura)}'
                              '${t.turno.abierto ? ' · en curso' : ''}',
                              style: TextStyle(color: p.textoSuave, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(soles(t.neto),
                              style: TextStyle(
                                  fontFamily: 'Rajdhani',
                                  fontWeight: FontWeight.w700,
                                  fontSize: 26,
                                  color: t.neto >= 0 ? p.acento : p.egreso)),
                          Text('neto', style: TextStyle(color: p.textoSuave, fontSize: 11)),
                        ],
                      ),
                      Icon(Icons.chevron_right, color: p.textoSuave),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Detalle de un turno: carreras por monto, gastos y ganancia.
class DetalleTurnoScreen extends StatelessWidget {
  const DetalleTurnoScreen({super.key, required this.item});
  final TurnoLite item;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = paletaDe(context);
    return Scaffold(
      appBar: AppBar(title: Text(fechaLarga(LimaTime.parseDia(item.turno.fecha)))),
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
                              style: TextStyle(color: p.egreso, fontFamily: 'Rajdhani', fontWeight: FontWeight.w700, fontSize: 20)),
                        ]),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ListaMovimientos(resumen: r),
            ],
          );
        },
      ),
    );
  }
}
