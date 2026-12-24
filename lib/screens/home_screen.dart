import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../models/models.dart';
import '../utils/comprobante.dart';
import '../widgets/aviso_carrera.dart';
import '../utils/formatters.dart';
import '../utils/lima_time.dart';
import '../widgets/compartible.dart';
import '../widgets/dialogs.dart';
import '../widgets/foto_perfil.dart';
import '../widgets/glass_card.dart';
import '../widgets/medios_pago_chart.dart';
import '../widgets/mensaje_animo.dart';
import '../widgets/profit_chart.dart';
import '../widgets/turno_widgets.dart';
import '../theme/tipografia.dart';

/// Pantalla de inicio: apertura de turno, registro de carreras/gastos, resumen y gráfico.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  /// Ejecuta una acción y muestra el error (si lo hay) sin cerrar la app.
  Future<void> _seguro(BuildContext context, Future<void> Function() accion) async {
    try {
      await accion();
    } catch (e) {
      if (context.mounted) {
        final msg = e is StateError ? e.message : 'Ocurrió un error: $e';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = paletaDe(context);
    final u = s.usuario!;
    final r = s.resumenHoy;
    final turno = s.turnoHoy;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      children: [
        // ── Saludo ──
        Row(children: [
          const FotoPerfil(radius: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Hola, ${u.primerNombre} 👋', style: Theme.of(context).textTheme.headlineMedium),
              Text(fechaLarga(LimaTime.now()), style: TextStyle(color: p.textoSuave, fontSize: 15)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),

        // ── Apertura del turno ──
        _TarjetaTurno(
          turno: turno,
          onAperturar: () async {
            final ok = await confirmar(context,
                titulo: 'Aperturar turno',
                mensaje: '¿Aperturar tu turno de hoy? Solo se puede aperturar un turno por día.',
                aceptar: 'Sí, aperturar');
            if (!ok || !context.mounted) return;
            await _seguro(context, () async {
              HapticFeedback.mediumImpact();
              await s.aperturar();
            });
          },
          onCerrar: () => _cerrar(context, s),
          onReabrir: () async {
            final ok = await confirmar(context,
                titulo: 'Reabrir turno',
                mensaje: '¿Reabrir el turno de hoy para registrar más movimientos? Seguirá siendo el mismo turno.',
                aceptar: 'Sí, reabrir');
            if (!ok || !context.mounted) return;
            await _seguro(context, s.reabrirTurno);
          },
        ),
        const SizedBox(height: 14),

        // ── Tarjetas de resumen ──
        ResumenDelDia(r: r, nombre: u.nombreCompleto),
        const SizedBox(height: 14),

        // ── Registro de carreras ──
        if (s.puedeRegistrar) ...[
          NeonButton(
            label: 'Agregar carrera',
            icon: Icons.two_wheeler,
            height: 74,
            fontSize: 26,
            onPressed: () async {
              final e = await elegirMontoCarrera(context);
              if (e == null || !context.mounted) return;
              final m = e.monto;
              await _seguro(context, () async {
                HapticFeedback.lightImpact();
                final carreraId = await s.agregarCarrera(m, e.medio, e.clienteId, e.pagada, e.detalles);
                if (context.mounted) {
                  mostrarAvisoCarrera(
                    context,
                    mensaje: e.clienteNombre == null
                        ? 'Carrera de ${soles(m)} registrada\n${e.medio}'
                        : 'Carrera de ${soles(m)} para ${e.clienteNombre}\n${e.pagada ? 'pagada (${e.medio})' : 'se descuenta del adelanto o queda pendiente'}',
                    onComprobante: () => compartirComprobante(context, carreraId),
                  );
                }
              });
            },
          ),
          const SizedBox(height: 12),
          NeonButton(
            label: 'Agregar gasto',
            icon: Icons.local_gas_station,
            outlined: true,
            color: p.egreso,
            height: 58,
            onPressed: () async {
              final g = await pedirGasto(context);
              if (g != null && context.mounted) {
                await _seguro(context, () => s.agregarGasto(g.monto, g.categoria, g.nota));
              }
            },
          ),
          const SizedBox(height: 14),
        ] else if (turno == null)
          _Aviso(icon: Icons.lock_outline, texto: 'Apertura tu día para registrar carreras y gastos.'),

        if (r != null) ...[
          ResumenPorMonto(resumen: r, plegable: true),
          const SizedBox(height: 14),
          MediosPagoCard(titulo: 'Medios de pago (hoy)', datos: r.porMedio, plegable: true),
          const SizedBox(height: 14),
        ],

        // ── Gráfico ──
        const GananciaChart(plegable: true),
        const SizedBox(height: 14),

        // ── Movimientos del turno ──
        if (r != null)
          ListaMovimientos(
            resumen: r,
            plegable: true,
            onEditar: s.puedeRegistrar ? (m) => _corregir(context, s, r, m) : null,
            onEliminar: s.puedeRegistrar ? (m) => _eliminar(context, s, m) : null,
            onCompartir: (m) => compartirComprobante(context, m.id),
          ),
      ],
    );
  }

  Future<void> _cerrar(BuildContext context, AppState s) async {
    final ok = await confirmar(context,
        titulo: 'Cerrar turno',
        mensaje: 'Después de cerrar no podrás registrar más movimientos hoy. ¿Cerrar el turno?',
        aceptar: 'Cerrar turno');
    if (!ok || !context.mounted) return;
    await _seguro(context, () async {
      await s.cerrarTurno();
      if (!context.mounted || s.resumenHoy == null) return;
      final r = s.resumenHoy!;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Resumen del turno'),
          content: ResumenFinal(resumen: r),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Listo'))],
        ),
      );
    });
  }

  Future<void> _corregir(BuildContext context, AppState s, ResumenTurno r, Movimiento m) async {
    if (m.esIngreso) {
      final c = r.carreras.firstWhere((x) => x.id == m.id);
      final v = await pedirCorreccionCarrera(context, c);
      if (v != null && context.mounted) await _seguro(context, () => s.corregirCarrera(m.id, v.monto, v.medio, v.detalles));
    } else {
      final g = r.gastos.firstWhere((x) => x.id == m.id);
      final d = await pedirGasto(context, existente: g);
      if (d != null && context.mounted) {
        await _seguro(context, () => s.corregirGasto(m.id, d.monto, d.categoria, d.nota));
      }
    }
  }

  Future<void> _eliminar(BuildContext context, AppState s, Movimiento m) async {
    final ok = await confirmar(context,
        titulo: 'Eliminar ${m.esIngreso ? 'carrera' : 'gasto'}',
        mensaje: '¿Eliminar ${soles(m.monto)} de las ${LimaTime.hhmm(m.fechaHora)}?',
        aceptar: 'Eliminar',
        peligro: true,
        estado: s);
    if (!ok || !context.mounted) return;
    await _seguro(context, () => m.esIngreso ? s.eliminarCarrera(m.id) : s.eliminarGasto(m.id));
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso({required this.icon, required this.texto});
  final IconData icon;
  final String texto;
  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return GlassCard(
      child: Row(children: [
        Icon(icon, color: p.textoSuave),
        const SizedBox(width: 12),
        Expanded(child: Text(texto, style: TextStyle(color: p.textoSuave))),
      ]),
    );
  }
}

/// Botón "Aperturar mi día" / estado del turno de hoy.
class _TarjetaTurno extends StatelessWidget {
  const _TarjetaTurno({required this.turno, required this.onAperturar, required this.onCerrar, required this.onReabrir});
  final Turno? turno;
  final VoidCallback onAperturar;
  final VoidCallback onCerrar;
  final VoidCallback onReabrir;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    if (turno == null) {
      return NeonButton(
        label: 'Aperturar mi día',
        icon: Icons.play_circle_fill,
        height: 84,
        fontSize: 28,
        onPressed: onAperturar,
      );
    }
    final t = turno!;
    return GlassCard(
      glow: t.abierto,
      child: Column(
        children: [
          Row(
            children: [
              Icon(t.abierto ? Icons.lock_clock : Icons.lock, color: t.abierto ? p.ingreso : p.textoSuave, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Turno de hoy ya aperturado',
                        style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 22)),
                    Text(
                      'Apertura: ${LimaTime.hhmm(t.horaApertura)}'
                      '${t.horaCierre != null ? ' · Cierre: ${LimaTime.hhmm(t.horaCierre!)}' : ' · En curso'}',
                      style: TextStyle(color: p.textoSuave),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!t.abierto) ...[
            const SizedBox(height: 12),
            NeonButton(label: 'Reabrir turno de hoy', icon: Icons.lock_open, outlined: true, height: 52, fontSize: 19, onPressed: onReabrir),
          ],
          if (t.abierto) ...[
            const SizedBox(height: 12),
            NeonButton(label: 'Cerrar turno', icon: Icons.stop_circle_outlined, outlined: true, height: 52, fontSize: 19, onPressed: onCerrar),
          ],
        ],
      ),
    );
  }
}

/// Ganancia neta, ingresos, egresos, carreras y promedio del día, con botón para compartirlo como imagen.
class ResumenDelDia extends StatelessWidget {
  const ResumenDelDia({super.key, required this.r, this.nombre});
  final ResumenTurno? r;
  final String? nombre;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    final neto = r?.neto ?? 0;
    Widget mini(String titulo, double valor, String Function(double) f, Color color, IconData icono) => Expanded(
          child: GlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(icono, size: 16, color: color),
                  const SizedBox(width: 6),
                  Flexible(child: Text(titulo, style: TextStyle(color: p.textoSuave, fontSize: 13))),
                ]),
                const SizedBox(height: 4),
                NumeroAnimado(valor: valor, formato: f, color: color),
              ],
            ),
          ),
        );
    return Compartible(
      nombre: 'resumen_del_dia',
      builder: (context, capturando, boton) => Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Row(children: [
            Expanded(
              child: Text(
                capturando && nombre != null ? 'Resumen de hoy · $nombre' : 'Resumen de hoy',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            boton,
          ]),
        ),
        GlassCard(
          glow: true,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Ganancia neta', style: TextStyle(color: p.textoSuave)),
              NumeroAnimado(
                valor: neto,
                formato: (v) => soles(v),
                color: neto >= 0 ? p.acento : p.egreso,
                style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 58, height: 1.1),
              ),
            ],
          ),
        ),
        TarjetaAnimo(resumen: r),
        const SizedBox(height: 10),
        Row(children: [
          mini('Ingresos del día', r?.ingresos ?? 0, soles, p.ingreso, Icons.south_west),
          const SizedBox(width: 10),
          mini('Egresos del día', r?.egresos ?? 0, soles, p.egreso, Icons.north_east),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          mini('Carreras', (r?.numCarreras ?? 0).toDouble(), (v) => v.round().toString(), p.texto, Icons.two_wheeler),
          const SizedBox(width: 10),
          mini('Promedio/carrera', r?.promedio ?? 0, soles, p.texto, Icons.analytics_outlined),
        ]),
      ],
      ),
    );
  }
}

