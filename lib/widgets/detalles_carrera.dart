import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/models.dart';

/// Interruptor "Detalles adicionales" que despliega: para quién es la carrera (si no es el cliente),
/// lugar de partida y destino. Avisa con [onChanged] cada vez que se escribe; al apagarlo devuelve vacío.
class DetallesEditor extends StatefulWidget {
  const DetallesEditor({super.key, this.inicial = DetallesCarrera.vacio, required this.onChanged});

  final DetallesCarrera inicial;
  final ValueChanged<DetallesCarrera> onChanged;

  @override
  State<DetallesEditor> createState() => _DetallesEditorState();
}

class _DetallesEditorState extends State<DetallesEditor> {
  late bool _abierto = !widget.inicial.esVacio;
  late final _pasajero = TextEditingController(text: widget.inicial.pasajero);
  late final _origen = TextEditingController(text: widget.inicial.origen);
  late final _destino = TextEditingController(text: widget.inicial.destino);

  @override
  void dispose() {
    _pasajero.dispose();
    _origen.dispose();
    _destino.dispose();
    super.dispose();
  }

  void _emitir() => widget.onChanged(
      _abierto ? DetallesCarrera.de(pasajero: _pasajero.text, origen: _origen.text, destino: _destino.text) : DetallesCarrera.vacio);

  Widget _campo(TextEditingController c, String etiqueta, IconData icono) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
          controller: c,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 80,
          decoration: InputDecoration(labelText: etiqueta, prefixIcon: Icon(icono), counterText: ''),
          onChanged: (_) => _emitir(),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Detalles adicionales', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('Si es para otra persona, partida y destino', style: TextStyle(color: p.textoSuave, fontSize: 12)),
        value: _abierto,
        onChanged: (v) {
          setState(() => _abierto = v);
          _emitir();
        },
      ),
      if (_abierto) ...[
        _campo(_pasajero, 'Carrera para otra persona (nombre)', Icons.person_outline),
        _campo(_origen, 'Lugar de partida', Icons.trip_origin),
        _campo(_destino, 'Destino', Icons.place_outlined),
      ],
    ]);
  }
}
