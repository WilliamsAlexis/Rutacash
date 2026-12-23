import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/models.dart';
import '../utils/formatters.dart';
import '../utils/lima_time.dart';
import 'dialogs.dart';
import 'compartible.dart';
import 'glass_card.dart';
import '../theme/tipografia.dart';

/// "S/3 → 8 carreras = S/24" por cada monto, y debajo el total de carreras e ingresos.
class ResumenPorMonto extends StatefulWidget {
  const ResumenPorMonto({super.key, required this.resumen, this.plegable = false});
  final ResumenTurno resumen;

  /// Si es true, arranca oculto con botón "Mostrar" / "Ocultar".
  final bool plegable;

  @override
  State<ResumenPorMonto> createState() => _ResumenPorMontoState();
}

class _ResumenPorMontoState extends State<ResumenPorMonto> {
  late bool _abierto = !widget.plegable;

  @override
  Widget build(BuildContext context) => Compartible(nombre: 'carreras_por_monto', builder: _contenido);

  Widget _contenido(BuildContext context, bool cap, Widget boton) {
    final abierto = _abierto || cap;
    final p = paletaDe(context);
    final resumen = widget.resumen;
    final grupos = resumen.porMonto;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text('Carreras por monto (${resumen.numCarreras})', style: Theme.of(context).textTheme.titleMedium),
            ),
            boton,
            if (widget.plegable && !cap)
              TextButton.icon(
                onPressed: () => setState(() => _abierto = !_abierto),
                icon: AnimatedRotation(
                  turns: _abierto ? 0.5 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: const Icon(Icons.expand_more),
                ),
                label: Text(_abierto ? 'Ocultar' : 'Mostrar'),
              ),
          ]),
          if (abierto) ...[
          const SizedBox(height: 10),
          if (grupos.isEmpty)
            Text('Todavía no hay carreras.', style: TextStyle(color: p.textoSuave))
          else
            for (final e in grupos.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 62,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p.acento.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: p.borde),
                      ),
                      child: Text(solesCorto(e.key),
                          style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 20)),
                    ),
                    const SizedBox(width: 10),
                    Text('→ ${e.value} ${e.value == 1 ? 'carrera' : 'carreras'}',
                        style: TextStyle(color: p.textoSuave, fontSize: 15)),
                    const Spacer(),
                    Text('= ${soles(e.key * e.value)}',
                        style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 22)),
                  ],
                ),
              ),
          Divider(color: p.borde, height: 24),
          Row(
            children: [
              Text('Total: ${resumen.numCarreras} ${resumen.numCarreras == 1 ? 'carrera' : 'carreras'}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const Spacer(),
              NumeroAnimado(
                valor: resumen.ingresos,
                formato: soles,
                color: p.ingreso,
                style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 28),
              ),
            ],
          ),
          ],
        ],
      ),
    );
  }
}

/// Lista de movimientos del turno con la hora de cada uno.
class ListaMovimientos extends StatefulWidget {
  const ListaMovimientos({super.key, required this.resumen, this.onEditar, this.onEliminar, this.onCompartir, this.plegable = false});
  final ResumenTurno resumen;
  final void Function(Movimiento)? onEditar;
  final void Function(Movimiento)? onEliminar;

  /// Comprobante de una carrera (solo se ofrece en los ingresos).
  final void Function(Movimiento)? onCompartir;

  /// Si es true, el panel arranca oculto y tiene botón "Mostrar todos" / "Ocultar".
  final bool plegable;

  @override
  State<ListaMovimientos> createState() => _ListaMovimientosState();
}

class _ListaMovimientosState extends State<ListaMovimientos> {
  late bool _abierto = !widget.plegable;

  @override
  Widget build(BuildContext context) => Compartible(nombre: 'movimientos', builder: _contenido);

  Widget _contenido(BuildContext context, bool cap, Widget boton) {
    final abierto = _abierto || cap;
    final p = paletaDe(context);
    final resumen = widget.resumen;
    final onEditar = widget.onEditar, onEliminar = widget.onEliminar, onCompartir = widget.onCompartir;
    final movs = resumen.movimientos;
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 4, 0),
            child: Row(children: [
              Expanded(
                child: Text('Movimientos (${movs.length})', style: Theme.of(context).textTheme.titleMedium),
              ),
              boton,
            if (widget.plegable && !cap)
                TextButton.icon(
                  onPressed: () => setState(() => _abierto = !_abierto),
                  icon: AnimatedRotation(
                    turns: _abierto ? 0.5 : 0,
                    duration: const Duration(milliseconds: 250),
                    child: const Icon(Icons.expand_more),
                  ),
                  label: Text(_abierto ? 'Ocultar' : 'Mostrar todos'),
                ),
            ]),
          ),
          if (abierto) ...[
          if (movs.isEmpty)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Text('Sin movimientos.', style: TextStyle(color: p.textoSuave)),
            ),
          for (final m in movs)
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10),
              leading: CircleAvatar(
                radius: 20,
                backgroundColor: (m.pendiente ? colorMedio(medioCuenta, p) : (m.esIngreso ? p.ingreso : p.egreso)).withValues(alpha: 0.15),
                child: Icon(m.pendiente ? Icons.hourglass_bottom : (m.esIngreso ? Icons.south_west : Icons.north_east),
                    size: 20, color: m.pendiente ? colorMedio(medioCuenta, p) : (m.esIngreso ? p.ingreso : p.egreso)),
              ),
              title: Text(m.titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                '${LimaTime.hhmm(m.fechaHora)}${m.cliente != null ? ' · Cliente: ${m.cliente}' : (m.medio != null ? ' · ${m.medio}' : '')}${m.pendiente ? ' · PENDIENTE de cobro' : (m.cliente != null && m.medio != null ? ' · ${m.medio}${m.deAdelanto ? ' (de su adelanto)' : ''}' : '')}${m.nota != null ? ' · ${m.nota}' : ''}${m.detalle != null ? '\n${m.detalle}' : ''}',
                style: TextStyle(color: m.pendiente ? colorMedio(medioCuenta, p) : p.textoSuave),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${m.pendiente ? '' : (m.esIngreso ? '+' : '-')}${soles(m.monto)}',
                    style: TextStyle(
                      fontFamily: Tipografia.titulo,
                      fontWeight: FontWeight.w700,
                      fontSize: 20,
                      color: m.pendiente ? colorMedio(medioCuenta, p) : (m.esIngreso ? p.ingreso : p.egreso),
                    ),
                  ),
                  if (onEditar != null || onEliminar != null || (onCompartir != null && m.esIngreso))
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert, color: p.textoSuave),
                      onSelected: (v) => switch (v) {
                        'e' => onEditar?.call(m),
                        'c' => onCompartir?.call(m),
                        _ => onEliminar?.call(m),
                      },
                      itemBuilder: (_) => [
                        if (onCompartir != null && m.esIngreso) const PopupMenuItem(value: 'c', child: Text('Compartir comprobante')),
                        if (onEditar != null) const PopupMenuItem(value: 'e', child: Text('Corregir')),
                        if (onEliminar != null) const PopupMenuItem(value: 'x', child: Text('Eliminar')),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Resumen final del turno (cierre o detalle del historial).
class ResumenFinal extends StatelessWidget {
  const ResumenFinal({super.key, required this.resumen});
  final ResumenTurno resumen;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    Widget fila(String a, String b, {Color? color, bool grande = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Text(a, style: TextStyle(color: p.textoSuave)),
            const Spacer(),
            Text(b,
                style: TextStyle(
                    fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: grande ? 30 : 20, color: color)),
          ]),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      fila('Carreras', '${resumen.numCarreras}'),
      fila('Ingresos', soles(resumen.ingresos), color: p.ingreso),
      fila('Egresos', soles(resumen.egresos), color: p.egreso),
      fila('Promedio por carrera', soles(resumen.promedio)),
      Divider(color: p.borde),
      fila('Ganancia neta', soles(resumen.neto), color: resumen.neto >= 0 ? p.acento : p.egreso, grande: true),
    ]);
  }
}
