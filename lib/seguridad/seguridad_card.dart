import 'package:flutter/material.dart';

import '../app_state.dart';
import '../widgets/dialogs.dart';
import '../widgets/glass_card.dart';
import 'pantallas.dart';
import 'seguridad.dart';

/// Sección "Seguridad" del Perfil: número verificado, patrón / contraseña y huella.
class SeguridadCard extends StatefulWidget {
  const SeguridadCard({super.key});
  @override
  State<SeguridadCard> createState() => _SeguridadCardState();
}

class _SeguridadCardState extends State<SeguridadCard> {
  Future<bool>? _huellaPosible;

  void _aviso(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _cambiarNumero(Seguridad s) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (ctx) => VerificarTelefonoScreen(
        seguridad: s,
        atras: true,
        titulo: s.tieneTelefono ? 'Cambiar mi número' : 'Verifica tu número',
        pedirCorreo: !s.tieneCorreo,
        onVerificado: (n, c) async {
          await s.guardarTelefono(n, correo: c);
          if (ctx.mounted) Navigator.of(ctx).pop();
        },
      ),
    ));
  }

  Future<void> _editarCorreo(Seguridad s) async {
    final ctrl = TextEditingController(text: s.correo);
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('Mi correo'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: InputDecoration(labelText: 'Correo electrónico', errorText: error),
          ),
          actions: [
            if (s.tieneCorreo)
              TextButton(
                onPressed: () async {
                  await s.guardarCorreo(null);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                },
                child: const Text('Quitar'),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                try {
                  await s.guardarCorreo(ctrl.text);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on SeguridadError catch (e) {
                  setSt(() => error = e.mensaje);
                }
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) _aviso(s.tieneCorreo ? 'Correo guardado' : 'Correo quitado');
  }

  Future<void> _poner(Seguridad s, Bloqueo tipo) async {
    if (!s.tieneTelefono) {
      _aviso('Primero verifica tu número de celular: se usa para recuperar el acceso.');
      return;
    }
    final ok = await configurarBloqueo(context, s, tipo);
    if (ok && mounted) _aviso(tipo == Bloqueo.patron ? 'Patrón guardado' : 'Contraseña guardada');
  }

  Future<void> _quitar(Seguridad s) async {
    final ok = await confirmar(context,
        titulo: 'Quitar el bloqueo',
        mensaje: 'Rutacash se abrirá sin pedir patrón, contraseña ni huella. ¿Continuar?',
        aceptar: 'Quitar',
        peligro: true);
    if (ok) await s.quitarBloqueo();
  }

  Future<void> _huella(Seguridad s, bool activar) async {
    try {
      if (activar && !await s.pedirHuella('Confirma tu huella para activarla')) {
        _aviso('No se pudo confirmar la huella');
        return;
      }
      await s.usarHuella(activar);
    } on SeguridadError catch (e) {
      _aviso(e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).seguridad;
    final p = paletaDe(context);
    _huellaPosible ??= s.huellaDisponible();
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final tipo = s.bloqueo;
        Widget boton(String texto, IconData icono, VoidCallback f, {bool peligro = false}) => ListTile(
              dense: true,
              leading: Icon(icono, color: peligro ? p.egreso : p.acento),
              title: Text(texto, style: peligro ? TextStyle(color: p.egreso) : null),
              onTap: f,
            );
        return GlassCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            ListTile(
              leading: Icon(Icons.phone_android, color: p.acento),
              title: Text(s.tieneTelefono ? 'Mi número: ${s.telefonoOculto}' : 'Número sin verificar'),
              subtitle: Text(s.tieneTelefono ? 'Verificado por mensaje de texto' : 'Verifícalo para poder recuperar el acceso'),
              trailing: TextButton(onPressed: () => _cambiarNumero(s), child: Text(s.tieneTelefono ? 'Cambiar' : 'Verificar')),
            ),
            ListTile(
              leading: Icon(Icons.alternate_email, color: p.acento),
              title: Text(s.tieneCorreo ? 'Mi correo: ${s.correoOculto}' : 'Sin correo'),
              subtitle: const Text('Opcional: también podrás recibir el código por correo'),
              trailing: TextButton(onPressed: () => _editarCorreo(s), child: Text(s.tieneCorreo ? 'Cambiar' : 'Agregar')),
            ),
            Divider(height: 1, color: p.borde),
            ListTile(
              leading: Icon(tipo == Bloqueo.ninguno ? Icons.lock_open : Icons.lock, color: p.acento),
              title: Text(switch (tipo) {
                Bloqueo.ninguno => 'Sin bloqueo',
                Bloqueo.patron => 'Bloqueo con patrón',
                Bloqueo.clave => 'Bloqueo con contraseña',
              }),
              subtitle: Text(tipo == Bloqueo.ninguno ? 'La app se abre sin pedir nada' : 'Se pide al abrir la app'),
            ),
            if (tipo == Bloqueo.ninguno) ...[
              boton('Activar patrón', Icons.pattern, () => _poner(s, Bloqueo.patron)),
              boton('Activar contraseña', Icons.password, () => _poner(s, Bloqueo.clave)),
            ] else ...[
              if (tipo == Bloqueo.clave) ...[
                boton('Cambiar contraseña', Icons.edit, () => _poner(s, Bloqueo.clave)),
                boton('Cambiar a patrón', Icons.pattern, () => _poner(s, Bloqueo.patron)),
              ] else ...[
                boton('Cambiar patrón', Icons.edit, () => _poner(s, Bloqueo.patron)),
                boton('Cambiar a contraseña', Icons.password, () => _poner(s, Bloqueo.clave)),
              ],
              boton('Quitar el bloqueo', Icons.lock_open, () => _quitar(s), peligro: true),
            ],
            Divider(height: 1, color: p.borde),
            FutureBuilder<bool>(
              future: _huellaPosible,
              builder: (context, snap) {
                final hay = snap.data ?? false;
                final puede = s.tieneBloqueo && hay;
                return SwitchListTile(
                  secondary: Icon(Icons.fingerprint, color: p.acento),
                  title: const Text('Entrar con huella'),
                  subtitle: Text(!s.tieneBloqueo
                      ? 'Disponible al activar un patrón o una contraseña'
                      : hay
                          ? 'Si falla 3 veces, se pide el ${tipo == Bloqueo.patron ? 'patrón' : 'la contraseña'}'
                          : 'Este teléfono no tiene una huella registrada'),
                  value: s.huellaActiva,
                  onChanged: puede ? (v) => _huella(s, v) : null,
                );
              },
            ),
          ]),
        );
      },
    );
  }
}
