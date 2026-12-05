import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/models.dart';
import '../utils/formatters.dart';
import '../utils/lima_time.dart';
import 'glass_card.dart';

const edadMinima = 16;

/// Valida la fecha de nacimiento: no futura, edad mínima y límite razonable.
String? validarNacimiento(DateTime? d) {
  if (d == null) return 'Elige tu fecha de nacimiento';
  final hoy = LimaTime.now();
  if (d.isAfter(DateTime(hoy.year, hoy.month, hoy.day))) return 'La fecha no puede ser futura';
  final edad = LimaTime.edad(d);
  if (edad < edadMinima) return 'Debes tener al menos $edadMinima años';
  if (edad > 100) return 'Revisa la fecha: la edad no es razonable';
  return null;
}

/// Formulario reutilizado en el registro inicial y en la edición del perfil.
class FormularioUsuario extends StatefulWidget {
  const FormularioUsuario({super.key, this.inicial, required this.textoBoton, required this.onGuardar});

  final Usuario? inicial;
  final String textoBoton;
  final Future<void> Function(Usuario) onGuardar;

  @override
  State<FormularioUsuario> createState() => _FormularioUsuarioState();
}

class _FormularioUsuarioState extends State<FormularioUsuario> {
  final _form = GlobalKey<FormState>();
  late final _nombres = TextEditingController(text: widget.inicial?.nombres);
  late final _apellidos = TextEditingController(text: widget.inicial?.apellidos);
  late Sexo? _sexo = widget.inicial?.sexo;
  late DateTime? _nacimiento = widget.inicial?.fechaNacimiento;
  String? _errorSexo, _errorFecha;
  bool _guardando = false;

  @override
  void dispose() {
    _nombres.dispose();
    _apellidos.dispose();
    super.dispose();
  }

  String? _validarNombre(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return 'Campo obligatorio';
    if (t.length < 2) return 'Muy corto';
    if (RegExp(r'[0-9]').hasMatch(t)) return 'No uses números';
    return null;
  }

  Future<void> _elegirFecha() async {
    final hoy = LimaTime.now();
    final f = await showDatePicker(
      context: context,
      initialDate: _nacimiento ?? DateTime(hoy.year - 30, 1, 1),
      firstDate: DateTime(hoy.year - 100),
      lastDate: DateTime(hoy.year, hoy.month, hoy.day),
      helpText: 'Fecha de nacimiento',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (f != null) {
      setState(() {
        _nacimiento = f;
        _errorFecha = null;
      });
    }
  }

  Future<void> _guardar() async {
    final okCampos = _form.currentState!.validate();
    setState(() {
      _errorSexo = _sexo == null ? 'Elige una opción' : null;
      _errorFecha = validarNacimiento(_nacimiento);
    });
    if (!okCampos || _errorSexo != null || _errorFecha != null) return;
    setState(() => _guardando = true);
    try {
      await widget.onGuardar(Usuario(
        nombres: capitalizar(_nombres.text),
        apellidos: capitalizar(_apellidos.text),
        sexo: _sexo!,
        fechaNacimiento: _nacimiento!,
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo guardar: $e')));
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _nombres,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nombres', prefixIcon: Icon(Icons.person_outline)),
            validator: _validarNombre,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _apellidos,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Apellidos', prefixIcon: Icon(Icons.badge_outlined)),
            validator: _validarNombre,
          ),
          const SizedBox(height: 18),
          Text('Sexo', style: TextStyle(color: p.textoSuave)),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final s in Sexo.values) ...[
                Expanded(child: _OpcionSexo(sexo: s, activo: _sexo == s, onTap: () => setState(() {
                      _sexo = s;
                      _errorSexo = null;
                    }))),
                if (s == Sexo.masculino) const SizedBox(width: 12),
              ],
            ],
          ),
          if (_errorSexo != null) _Error(_errorSexo!),
          const SizedBox(height: 18),
          GlassCard(
            onTap: _elegirFecha,
            child: Row(
              children: [
                Icon(Icons.cake_outlined, color: p.acento),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Fecha de nacimiento', style: TextStyle(color: p.textoSuave, fontSize: 13)),
                      Text(_nacimiento == null ? 'Toca para elegir' : fechaCorta(_nacimiento!),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                Icon(Icons.calendar_month, color: p.textoSuave),
              ],
            ),
          ),
          if (_errorFecha != null) _Error(_errorFecha!),
          const SizedBox(height: 28),
          NeonButton(
            label: _guardando ? 'Guardando…' : widget.textoBoton,
            icon: Icons.check_circle_outline,
            onPressed: _guardando ? null : _guardar,
          ),
        ],
      ),
    );
  }
}

class _Error extends StatelessWidget {
  const _Error(this.texto);
  final String texto;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6, left: 12),
        child: Text(texto, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
      );
}

class _OpcionSexo extends StatelessWidget {
  const _OpcionSexo({required this.sexo, required this.activo, required this.onTap});
  final Sexo sexo;
  final bool activo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: activo ? p.gradienteAcento : null,
        border: Border.all(color: activo ? Colors.transparent : p.borde),
        boxShadow: activo ? [BoxShadow(color: p.acento.withValues(alpha: 0.4), blurRadius: 16)] : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                Icon(sexo == Sexo.masculino ? Icons.male : Icons.female,
                    size: 30, color: activo ? (p.claro ? Colors.white : const Color(0xFF031018)) : p.acento),
                const SizedBox(height: 4),
                Text(sexo.etiqueta,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: activo ? (p.claro ? Colors.white : const Color(0xFF031018)) : p.texto,
                    )),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
