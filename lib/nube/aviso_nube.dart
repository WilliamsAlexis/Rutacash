import 'package:flutter/material.dart';

import '../app_state.dart';
import '../utils/formatters.dart';
import '../utils/lima_time.dart';
import 'inicio_google.dart';
import 'respaldo_nube.dart';

const _naranja = Color(0xFFFF9800);
const _verde = Color(0xFF2EA84F);

/// Franja fija arriba de la app que avisa de dos cosas:
///  - Modo local: los datos solo están en el teléfono y se pueden perder (siempre visible).
///  - Cambios sin sincronizar: con botón "Sincronizar" y el motivo (sin conexión, solo Wi-Fi o manual).
class AvisoNube extends StatefulWidget {
  const AvisoNube({super.key});
  @override
  State<AvisoNube> createState() => _AvisoNubeState();
}

class _AvisoNubeState extends State<AvisoNube> {
  String? _error;

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _iniciar(AppState s) async {
    try {
      final m = await iniciarSesionGoogle(context, s);
      if (m != null && mounted) _snack(m);
    } on NubeError catch (e) {
      if (mounted) _snack(e.mensaje);
    } catch (e) {
      if (mounted) _snack('No se pudo iniciar sesión: $e');
    }
  }

  Future<void> _sincronizar(AppState s) async {
    try {
      final subio = await s.nube!.sincronizarAhora(s.db);
      if (mounted) _snack(subio ? 'Sincronizado: tus datos están en la nube.' : 'Ya estaba todo sincronizado.');
      setState(() => _error = null);
    } on NubeError catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final nube = s.nube;
    if (nube == null) return const SizedBox.shrink();
    final p = paletaDe(context);
    return ListenableBuilder(
      listenable: nube,
      builder: (context, _) {
        Widget franja(IconData icono, String titulo, String detalle, Widget? accion, {Color color = _naranja}) => Container(
              margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: p.claro ? 0.16 : 0.18),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color.withValues(alpha: 0.7)),
              ),
              child: Row(children: [
                Icon(icono, color: color, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(titulo, style: TextStyle(fontWeight: FontWeight.w800, color: p.texto, fontSize: 13)),
                    Text(detalle, style: TextStyle(color: p.textoSuave, fontSize: 12)),
                  ]),
                ),
                if (accion != null) accion,
              ]),
            );
        if (nube.modoLocal) {
          return franja(Icons.warning_amber_rounded, 'Modo local: sin respaldo',
              'Tus datos solo están en este teléfono. Si lo pierdes o desinstalas la app, se pierden.',
              TextButton(onPressed: () => _iniciar(s), child: const Text('Iniciar sesión')));
        }
        if (nube.conSesion && nube.resuelto && nube.ocupado) {
          return franja(Icons.cloud_sync_outlined, 'Sincronizando datos…', 'Subiendo tus cambios a la nube.',
              const Padding(padding: EdgeInsets.all(10), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5))));
        }
        if (nube.conSesion && nube.resuelto && nube.pendiente) {
          final sinRed = nube.ultimaRed == TipoRed.ninguna;
          final motivo = _error ??
              (sinRed
                  ? 'Sin conexión: se subirán solos cuando haya señal.'
                  : switch (nube.politicaRed) {
                      PoliticaRed.manual => 'Toca Sincronizar para subirlos.',
                      PoliticaRed.wifi => nube.ultimaRed == TipoRed.wifi ? 'Subiendo en un momento…' : 'Se subirán al conectarte a Wi-Fi.',
                      PoliticaRed.todo => 'Subiendo en un momento…',
                    });
          return franja(
            sinRed ? Icons.cloud_off_outlined : Icons.cloud_sync_outlined,
            'Hay datos sin sincronizar',
            motivo,
            nube.ocupado
                ? const Padding(padding: EdgeInsets.all(10), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)))
                : TextButton(onPressed: () => _sincronizar(s), child: const Text('Sincronizar')),
          );
        }
        // Con sesión de Google y todo subido: franja verde.
        final ult = nube.ultimoRespaldo;
        if (nube.conSesion && nube.resuelto && ult != null) {
          final hora = '${ult.hour.toString().padLeft(2, '0')}:${ult.minute.toString().padLeft(2, '0')}';
          final cuando = LimaTime.diaDe(ult) == LimaTime.hoy() ? 'hoy a las $hora' : '${fechaCorta(ult)} $hora';
          return franja(Icons.cloud_done_outlined, 'Datos sincronizados', 'Tu información está al día en la nube · última vez $cuando', null, color: _verde);
        }
        return const SizedBox.shrink();
      },
    );
  }
}

/// Alerta que se muestra al abrir la app en modo local (además de la franja siempre visible).
Future<void> alertaModoLocal(BuildContext context, AppState s) async {
  final quiere = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.warning_amber_rounded, color: _naranja, size: 40),
      title: const Text('Estás en modo local'),
      content: const Text('Tus datos solo se guardan en este teléfono, sin respaldo.\n\n'
          'Si lo pierdes, te lo roban, lo formateas o desinstalas Rutacash, perderás toda tu información y no se podrá recuperar.\n\n'
          'Inicia sesión con Google para guardar una copia en la nube.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Seguir en local')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Iniciar sesión')),
      ],
    ),
  );
  if (quiere == true && context.mounted) {
    try {
      final m = await iniciarSesionGoogle(context, s);
      if (m != null && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is NubeError ? e.mensaje : '$e')));
    }
  }
}
