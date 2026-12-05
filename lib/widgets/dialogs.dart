import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../models/models.dart';
import '../utils/formatters.dart';
import 'glass_card.dart';

/// Diálogo de confirmación genérico. Devuelve true si el usuario acepta.
Future<bool> confirmar(
  BuildContext context, {
  required String titulo,
  required String mensaje,
  String aceptar = 'Aceptar',
  bool peligro = false,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(titulo),
      content: Text(mensaje),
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
          style: const TextStyle(fontFamily: 'Rajdhani', fontWeight: FontWeight.w700, fontSize: 36),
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
              style: const TextStyle(fontFamily: 'Rajdhani', fontWeight: FontWeight.w700, fontSize: 34),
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

/// Hoja inferior con botones de monto (S/3 a S/10) y "Otro monto". Devuelve el monto elegido.
Future<double?> elegirMontoCarrera(BuildContext context) {
  return showModalBottomSheet<double>(
    context: context,
    builder: (ctx) {
      final p = paletaDe(ctx);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Agregar carrera', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text('Toca el monto de la carrera', style: TextStyle(color: p.textoSuave)),
              const SizedBox(height: 14),
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.25,
                children: [
                  for (var m = 3; m <= 10; m++)
                    NeonButton(label: 'S/$m', fontSize: 26, onPressed: () => Navigator.pop(ctx, m.toDouble())),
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
                  if (v != null && ctx.mounted) Navigator.pop(ctx, v);
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}
