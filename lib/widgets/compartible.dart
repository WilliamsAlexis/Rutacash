import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../app_state.dart';
import '../utils/lima_time.dart';
import '../utils/reporte_imagen.dart';
import '../theme/tipografia.dart';

/// Envuelve un panel (gráfico, lista...) y le agrega un botón para compartirlo como imagen.
///
/// Mientras se captura ([capturando] = true) el panel debe mostrarse abierto y sin botones;
/// el [builder] recibe ese indicador y el [boton] de compartir ya construido.
class Compartible extends StatefulWidget {
  const Compartible({super.key, required this.nombre, required this.builder});

  /// Nombre base del archivo y texto del mensaje (sin extensión).
  final String nombre;
  final Widget Function(BuildContext context, bool capturando, Widget boton) builder;

  @override
  State<Compartible> createState() => _CompartibleState();
}

class _CompartibleState extends State<Compartible> {
  final _clave = GlobalKey();
  bool _capturando = false;

  Future<void> _compartir() async {
    if (_capturando) return;
    final p = paletaDe(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _capturando = true);
    try {
      // Espera a que el panel se abra y los gráficos terminen su animación.
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 900));
      final limite = _clave.currentContext!.findRenderObject() as RenderRepaintBoundary;
      const k = 3.0, margen = 24.0 * k, pie = 56.0 * k;
      final img = await limite.toImage(pixelRatio: k);
      final w = img.width + margen * 2, h = img.height + margen * 2 + pie;
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w, h),
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [p.fondoA, p.fondoB]),
      );
      canvas.drawImage(img, const Offset(margen, margen), Paint());
      final tp = TextPainter(
        text: TextSpan(
          text: 'Generado con Rutacash · ${LimaTime.hoy()} ${LimaTime.hhmm(LimaTime.ahoraTexto())}',
          style: TextStyle(fontFamily: Tipografia.cuerpo, fontSize: 13 * k, color: p.textoSuave),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: w);
      tp.paint(canvas, Offset((w - tp.width) / 2, h - pie + 14 * k));
      final salida = await rec.endRecording().toImage(w.ceil(), h.ceil());
      final bytes = (await salida.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      if (mounted) setState(() => _capturando = false);
      await compartirPng(bytes, widget.nombre, texto: 'Rutacash · ${widget.nombre.replaceAll('_', ' ')}');
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('No se pudo compartir: $e')));
    } finally {
      if (mounted && _capturando) setState(() => _capturando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final boton = _capturando
        ? const SizedBox.shrink()
        : IconButton(
            tooltip: 'Compartir imagen',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.share, size: 20),
            onPressed: _compartir,
          );
    return RepaintBoundary(key: _clave, child: widget.builder(context, _capturando, boton));
  }
}
