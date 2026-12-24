import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_state.dart';
import '../theme/tipografia.dart';
import '../utils/lima_time.dart';
import '../utils/mensajes_dia.dart';
import 'glass_card.dart';

const _claveUltimoMensaje = 'mensaje_dia_visto';

/// ¿Ya se mostró el mensaje de hoy? (se guarda la fecha del último día en que se mostró).
bool yaSeMostroHoy(SharedPreferences prefs, String hoy) => prefs.getString(_claveUltimoMensaje) == hoy;

Future<void> marcarMensajeVisto(SharedPreferences prefs, String hoy) => prefs.setString(_claveUltimoMensaje, hoy);

/// Ventana flotante con el mensaje del día. Se cierra con la X (o tocando fuera de ella).
class MensajeInicioDia extends StatelessWidget {
  const MensajeInicioDia({super.key, required this.nombre, required this.mensaje, required this.saludo});
  final String nombre;
  final MensajeDia mensaje;
  final String saludo;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: GlassCard(
              glow: true,
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(children: [
                    Expanded(
                      child: Text(mensaje.categoria.etiqueta.toUpperCase(),
                          style: TextStyle(
                              fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: 1.4, color: p.acento)),
                    ),
                    IconButton(
                      key: const Key('cerrar_mensaje_dia'),
                      tooltip: 'Cerrar',
                      icon: Icon(Icons.close, color: p.textoSuave),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ]),
                  Text(mensaje.emoji, style: const TextStyle(fontSize: 58)),
                  const SizedBox(height: 10),
                  Text('$saludo, $nombre',
                      textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 12),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Text(mensaje.texto,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontFamily: Tipografia.cuerpo, fontSize: 17, height: 1.4, color: p.texto)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Muestra el mensaje de hoy la primera vez que se abre la app en el día. Devuelve true si lo mostró.
Future<bool> mostrarMensajeDelDiaSiToca(BuildContext context, {required String nombre, SharedPreferences? prefs}) async {
  final sp = prefs ?? await SharedPreferences.getInstance();
  final hoy = LimaTime.hoy();
  if (yaSeMostroHoy(sp, hoy)) return false;
  await marcarMensajeVisto(sp, hoy); // se marca antes: aunque se cierre la app, no se repite en el día
  if (!context.mounted) return false;
  final hora = int.parse(LimaTime.hhmm(LimaTime.ahoraTexto()).split(':').first);
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar mensaje',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 350),
    transitionBuilder: (_, a, __, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: child),
    ),
    pageBuilder: (_, __, ___) =>
        MensajeInicioDia(nombre: nombre, mensaje: mensajeParaDia(hoy), saludo: saludoSegunHora(hora)),
  );
  return true;
}
