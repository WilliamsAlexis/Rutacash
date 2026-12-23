import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../models/models.dart';
import '../theme/app_themes.dart';
import '../utils/formatters.dart';
import '../nube/respaldo_nube.dart';
import 'detalles_carrera.dart';
import 'glass_card.dart';
import 'clientes_widgets.dart';
import '../theme/tipografia.dart';

/// Frase que explica qué pasará con la copia en la nube al borrar o cambiar datos (o null si no aplica).
/// Con sesión de Google, los cambios se reflejan en la nube; en modo local no hay copia que los proteja.
String? avisoNube(AppState s, {bool total = false}) {
  final n = s.nube;
  if (n == null) return null;
  if (n.modoLocal) {
    return 'Modo local: no hay copia en la nube, así que no se podrá recuperar.';
  }
  if (!n.conSesion) return null;
  final cuando = n.politicaRed == PoliticaRed.manual ? 'cuando toques Sincronizar' : 'en unos segundos (o al volver el internet)';
  return total
      ? 'Tu cuenta está sincronizada: también se borrará de la nube $cuando, y después no podrás recuperarlo.'
      : 'Tu cuenta está sincronizada: el cambio también se hará en la nube $cuando.';
}

/// Diálogo de confirmación genérico. Devuelve true si el usuario acepta.
/// Con [estado], agrega el aviso de qué pasará en la nube ([total] para borrados grandes).
Future<bool> confirmar(
  BuildContext context, {
  required String titulo,
  required String mensaje,
  String aceptar = 'Aceptar',
  bool peligro = false,
  AppState? estado,
  bool total = false,
}) async {
  final aviso = estado == null ? null : avisoNube(estado, total: total);
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(titulo),
      content: aviso == null
          ? Text(mensaje)
          : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(mensaje),
              const SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(estado!.nube!.modoLocal ? Icons.warning_amber_rounded : Icons.cloud_sync_outlined, size: 20, color: const Color(0xFFFF9800)),
                const SizedBox(width: 8),
                Expanded(child: Text(aviso, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
              ]),
            ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(
          style: peligro ? FilledButton.styleFrom(backgroundColor: paletaDe(ctx).egreso) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(aceptar),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Pide un monto con teclado numérico. Devuelve null si se cancela.
Future<double?> pedirMonto(BuildContext context, {required String titulo, double? inicial, String boton = 'Guardar'}) {
  final ctrl = TextEditingController(text: inicial == null ? '' : _num(inicial));
  String? error;
  return showDialog<double>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSt) => AlertDialog(
        title: Text(titulo),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 36),
          decoration: InputDecoration(prefixText: 'S/ ', errorText: error, hintText: '0'),
          onSubmitted: (_) {},
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              final v = parseMonto(ctrl.text);
              if (v == null) {
                setSt(() => error = 'Escribe un monto válido');
              } else {
                Navigator.pop(ctx, v);
              }
            },
            child: Text(boton),
          ),
        ],
      ),
    ),
  );
}

String _num(double v) => v == v.roundToDouble() ? v.round().toString() : v.toString();

/// Resultado del formulario de gasto.
class DatosGasto {
  final double monto;
  final String categoria;
  final String? nota;
  const DatosGasto(this.monto, this.categoria, this.nota);
}

/// Hoja inferior para agregar o corregir un gasto.
Future<DatosGasto?> pedirGasto(BuildContext context, {Gasto? existente}) {
  return showModalBottomSheet<DatosGasto>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _GastoSheet(existente: existente),
  );
}

class _GastoSheet extends StatefulWidget {
  const _GastoSheet({this.existente});
  final Gasto? existente;
  @override
  State<_GastoSheet> createState() => _GastoSheetState();
}

class _GastoSheetState extends State<_GastoSheet> {
  late final _monto = TextEditingController(text: widget.existente == null ? '' : _num(widget.existente!.monto));
  late final _nota = TextEditingController(text: widget.existente?.nota);
  late String _cat = widget.existente?.categoria ?? categoriasGasto.first;
  String? _error;

  static const _iconos = {
    'Combustible': Icons.local_gas_station,
    'Cambio de aceite': Icons.oil_barrel,
    'Lavado': Icons.local_car_wash,
    'Reparación': Icons.build,
    'Repuestos': Icons.settings,
    'Comida': Icons.restaurant,
    'Otros': Icons.more_horiz,
  };

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.existente == null ? 'Agregar gasto' : 'Corregir gasto',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 14),
            TextField(
              controller: _monto,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 34),
              decoration: InputDecoration(prefixText: 'S/ ', labelText: 'Monto', errorText: _error),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in categoriasGasto)
                  ChoiceChip(
                    avatar: Icon(_iconos[c], size: 18, color: _cat == c ? Colors.white : p.acento),
                    label: Text(c),
                    selected: _cat == c,
                    selectedColor: p.acento2,
                    labelStyle: TextStyle(color: _cat == c ? Colors.white : p.texto, fontWeight: FontWeight.w600),
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _cat = c),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _nota,
              maxLength: 80,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nota (opcional)'),
            ),
            const SizedBox(height: 8),
            NeonButton(
              label: 'Guardar gasto',
              icon: Icons.check,
              onPressed: () {
                final v = parseMonto(_monto.text);
                if (v == null) {
                  setState(() => _error = 'Escribe un monto válido');
                  return;
                }
                Navigator.pop(context, DatosGasto(v, _cat, _nota.text));
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Colores fijos por medio de pago (se usan en chips, lista y gráfico).
Color colorMedio(String medio, RutaPalette p) {
  switch (medio) {
    case 'Yape':
      return const Color(0xFF9C4DFF);
    case 'Plin':
      return const Color(0xFF00B8D4);
    case 'Efectivo':
      return p.ingreso;
    case 'Adelanto':
      return const Color(0xFF26A69A);
    case 'A cuenta': // pendiente de cobro
      return const Color(0xFFFF7043);
    default:
      return const Color(0xFFFFB300);
  }
}

IconData iconoMedio(String medio) {
  switch (medio) {
    case 'Yape':
    case 'Plin':
      return Icons.qr_code_2;
    case 'Efectivo':
      return Icons.payments_outlined;
    case 'Adelanto':
      return Icons.savings_outlined;
    case 'A cuenta':
      return Icons.hourglass_bottom;
    default:
      return Icons.more_horiz;
  }
}

/// Selector de medio de pago (Efectivo, Yape, Plin, Otro).
class SelectorMedioPago extends StatelessWidget {
  const SelectorMedioPago({super.key, required this.valor, required this.onChanged});
  final String valor;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final m in mediosPago)
          ChoiceChip(
            avatar: Icon(iconoMedio(m), size: 18, color: valor == m ? Colors.white : colorMedio(m, p)),
            label: Text(m),
            selected: valor == m,
            selectedColor: colorMedio(m, p),
            showCheckmark: false,
            labelStyle: TextStyle(color: valor == m ? Colors.white : p.texto, fontWeight: FontWeight.w700),
            onSelected: (_) => onChanged(m),
          ),
      ],
    );
  }
}

/// Monto y medio de pago elegidos para una carrera.
typedef CarreraElegida = ({double monto, String medio, int? clienteId, String? clienteNombre, bool pagada, DetallesCarrera detalles});

/// Hoja inferior: elige cómo pagó (Yape, Plin, Efectivo, Otro) y toca el monto (S/3 a S/10) o "Otro monto".
Future<CarreraElegida?> elegirMontoCarrera(BuildContext context) {
  final estado = AppScope.of(context);
  return showModalBottomSheet<CarreraElegida>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final p = paletaDe(ctx);
      var medio = estado.ultimoMedio;
      var pagoCliente = false; // si hay cliente: ¿pagó la carrera?
      var detalles = DetallesCarrera.vacio;
      ClienteResumen? cliente;
      return StatefulBuilder(
        builder: (ctx, setSt) => SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Agregar carrera', style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 12),
                // Cliente (opcional): la carrera se anota a su cuenta.
                GlassCard(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  onTap: () async {
                    final c = await elegirCliente(ctx);
                    if (c != null) setSt(() => cliente = c);
                  },
                  child: Row(children: [
                    Icon(cliente == null ? Icons.person_search : Icons.person, color: p.acento),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(cliente == null ? 'Cliente (opcional)' : cliente!.cliente.nombre,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                        Text(cliente == null ? 'Toca para buscar o crear uno' : estadoSaldo(cliente!, ctx).texto,
                            style: TextStyle(color: cliente == null ? p.textoSuave : estadoSaldo(cliente!, ctx).color, fontSize: 12)),
                      ]),
                    ),
                    if (cliente != null)
                      IconButton(onPressed: () => setSt(() => cliente = null), icon: const Icon(Icons.close)),
                  ]),
                ),
                const SizedBox(height: 14),
                if (cliente == null || pagoCliente) ...[
                  Text('¿Cómo pagó?', style: TextStyle(color: p.textoSuave)),
                  const SizedBox(height: 8),
                  SelectorMedioPago(valor: medio, onChanged: (m) => setSt(() => medio = m)),
                ],
                if (cliente != null) ...[
                  if (pagoCliente) const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(pagoCliente ? 'Pagó esta carrera' : 'Aún no la paga', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      pagoCliente
                          ? 'Suma a tus ingresos con el medio elegido'
                          : cliente!.disponible > 0
                              ? 'Se descuenta de su adelanto (disponible ${soles(cliente!.disponible)}) si le alcanza; si no, queda pendiente'
                              : 'Queda PENDIENTE de cobro: no suma a tus ingresos hasta que pague',
                      style: TextStyle(color: pagoCliente || cliente!.disponible > 0 ? p.textoSuave : colorMedio(medioCuenta, p), fontSize: 12),
                    ),
                    value: pagoCliente,
                    onChanged: (v) => setSt(() => pagoCliente = v),
                  ),
                ],
                const SizedBox(height: 4),
                DetallesEditor(onChanged: (d) => detalles = d),
                const SizedBox(height: 12),
                Text('Toca el monto de la carrera', style: TextStyle(color: p.textoSuave)),
                const SizedBox(height: 8),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.25,
                  children: [
                    for (var m = 3; m <= 10; m++)
                      NeonButton(
                        label: 'S/$m',
                        fontSize: 26,
                        onPressed: () => Navigator.pop(ctx, (
                          monto: m.toDouble(),
                          medio: medio,
                          clienteId: cliente?.cliente.id,
                          clienteNombre: cliente?.cliente.nombre,
                          pagada: cliente == null || pagoCliente,
                          detalles: detalles,
                        )),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                NeonButton(
                  label: 'Otro monto',
                  icon: Icons.dialpad,
                  outlined: true,
                  color: p.acento2,
                  height: 58,
                  fontSize: 20,
                  onPressed: () async {
                    final v = await pedirMonto(ctx, titulo: 'Otro monto', boton: 'Registrar');
                    if (v != null && ctx.mounted) {
                      Navigator.pop(ctx, (
                        monto: v,
                        medio: medio,
                        clienteId: cliente?.cliente.id,
                        clienteNombre: cliente?.cliente.nombre,
                        pagada: cliente == null || pagoCliente,
                          detalles: detalles,
                      ));
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Corregir una carrera: monto y medio de pago.
Future<CarreraElegida?> pedirCorreccionCarrera(BuildContext context, Carrera c) {
  final ctrl = TextEditingController(text: _num(c.monto));
  var medio = c.medioPago;
  var detalles = c.detalles;
  String? error;
  return showDialog<CarreraElegida>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSt) => AlertDialog(
        title: const Text('Corregir carrera'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 36),
              decoration: InputDecoration(prefixText: 'S/ ', errorText: error),
            ),
            const SizedBox(height: 14),
            if (c.clienteId == null)
              SelectorMedioPago(valor: medio, onChanged: (m) => setSt(() => medio = m))
            else
              Text('De la cuenta de ${c.clienteNombre ?? "un cliente"}', style: TextStyle(color: paletaDe(ctx).textoSuave)),
            const SizedBox(height: 6),
            DetallesEditor(inicial: c.detalles, onChanged: (d) => detalles = d),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              final v = parseMonto(ctrl.text);
              if (v == null) {
                setSt(() => error = 'Escribe un monto válido');
              } else {
                Navigator.pop(ctx, (monto: v, medio: medio, clienteId: c.clienteId, clienteNombre: c.clienteNombre, pagada: c.pagada, detalles: detalles));
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
}
