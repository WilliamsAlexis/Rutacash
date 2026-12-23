import 'dart:async';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme/app_themes.dart';
import '../theme/tipografia.dart';

OverlayEntry? _actual;

/// Aviso flotante al centro de la pantalla (horizontal y vertical), con los colores del tema elegido.
/// Aparece con un suave zoom, dura unos [duracion] segundos y se desvanece solo.
/// Si se toca "Comprobante", se cierra enseguida y se llama [onComprobante].
void mostrarAvisoCarrera(
  BuildContext context, {
  required String mensaje,
  required VoidCallback onComprobante,
  Duration duracion = const Duration(seconds: 3),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _actual?.remove(); // solo un aviso a la vez
  late final OverlayEntry entrada;
  entrada = OverlayEntry(
    builder: (_) => _AvisoCarrera(
      mensaje: mensaje,
      duracion: duracion,
      paleta: paletaDe(context),
      onComprobante: onComprobante,
      onCerrado: () {
        if (entrada.mounted) entrada.remove();
        if (_actual == entrada) _actual = null;
      },
    ),
  );
  _actual = entrada;
  overlay.insert(entrada);
}

class _AvisoCarrera extends StatefulWidget {
  const _AvisoCarrera({
    required this.mensaje,
    required this.duracion,
    required this.paleta,
    required this.onComprobante,
    required this.onCerrado,
  });
  final String mensaje;
  final Duration duracion;
  final RutaPalette paleta;
  final VoidCallback onComprobante;
  final VoidCallback onCerrado;

  @override
  State<_AvisoCarrera> createState() => _AvisoCarreraState();
}

class _AvisoCarreraState extends State<_AvisoCarrera> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    reverseDuration: const Duration(milliseconds: 450),
  );
  Timer? _espera;
  bool _cerrando = false;

  @override
  void initState() {
    super.initState();
    _c.forward();
    _espera = Timer(widget.duracion, _cerrar);
  }

  /// Se desvanece y se encoge un poco antes de quitarse.
  Future<void> _cerrar() async {
    if (_cerrando || !mounted) return;
    _cerrando = true;
    _espera?.cancel();
    await _c.reverse();
    widget.onCerrado();
  }

  @override
  void dispose() {
    _espera?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.paleta;
    final texto = p.claro ? Colors.white : const Color(0xFF031018);
    final curva = CurvedAnimation(parent: _c, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic);
    return Positioned.fill(
      // Solo el aviso recibe toques; el resto de la pantalla sigue funcionando.
      child: Center(
        child: FadeTransition(
          opacity: CurvedAnimation(parent: _c, curve: Curves.easeOut),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.85, end: 1).animate(curva),
            child: Material(
              color: Colors.transparent,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 320),
                margin: const EdgeInsets.symmetric(horizontal: 28),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                decoration: BoxDecoration(
                  gradient: p.gradienteAcento,
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [BoxShadow(color: p.acento.withValues(alpha: 0.45), blurRadius: 30, spreadRadius: 1)],
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.check_circle, size: 40, color: texto),
                  const SizedBox(height: 8),
                  Text(
                    widget.mensaje,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: texto, fontSize: 16, fontWeight: FontWeight.w700, height: 1.25),
                  ),
                  const SizedBox(height: 14),
                  Material(
                    color: texto.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        _cerrar();
                        widget.onComprobante();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.share, size: 20, color: texto),
                          const SizedBox(width: 8),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Compartir comprobante',
                                  style: TextStyle(color: texto, fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 18)),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
