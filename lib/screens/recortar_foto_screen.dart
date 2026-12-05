import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../app_state.dart';
import '../widgets/glass_card.dart';

/// Recorte circular: se mueve con un dedo y se acerca/aleja pellizcando.
/// Devuelve un PNG cuadrado de 512 px con el círculo recortado (esquinas transparentes).
class RecortarFotoScreen extends StatefulWidget {
  const RecortarFotoScreen({super.key, required this.archivo});
  final File archivo;

  @override
  State<RecortarFotoScreen> createState() => _RecortarFotoScreenState();
}

class _RecortarFotoScreenState extends State<RecortarFotoScreen> {
  final _llave = GlobalKey();
  final _controlador = TransformationController();
  bool _guardando = false;

  @override
  void dispose() {
    _controlador.dispose();
    super.dispose();
  }

  /// Cambia el zoom desde los botones +/- (alrededor del centro del recuadro).
  void _zoom(double factor, double lado) {
    final m = _controlador.value.clone();
    final c = lado / 2;
    final actual = m.getMaxScaleOnAxis();
    final nuevo = (actual * factor).clamp(0.4, 8.0);
    final f = nuevo / actual;
    m
      ..translateByDouble(c, c, 0, 1)
      ..scaleByDouble(f, f, f, 1)
      ..translateByDouble(-c, -c, 0, 1);
    _controlador.value = m;
  }

  Future<void> _confirmar() async {
    setState(() => _guardando = true);
    try {
      final boundary = _llave.currentContext!.findRenderObject() as RenderRepaintBoundary;
      const salida = 512.0;
      final img = await boundary.toImage(pixelRatio: salida / boundary.size.width);
      // Se aplica la máscara circular.
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      canvas.clipPath(Path()..addOval(const Rect.fromLTWH(0, 0, salida, salida)));
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        const Rect.fromLTWH(0, 0, salida, salida),
        Paint()..filterQuality = FilterQuality.high,
      );
      final out = await rec.endRecording().toImage(salida.toInt(), salida.toInt());
      final bytes = (await out.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      if (mounted) Navigator.pop<Uint8List>(context, bytes);
    } catch (e) {
      if (mounted) {
        setState(() => _guardando = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo recortar la imagen')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    final ancho = MediaQuery.of(context).size.width;
    final lado = ancho - 32;
    return Scaffold(
      appBar: AppBar(title: const Text('Ajusta tu foto')),
      body: SafeArea(
        child: Column(
          children: [
            Text('Mueve y pellizca para acercar o alejar', style: TextStyle(color: p.textoSuave)),
            const SizedBox(height: 16),
            SizedBox(
              width: lado,
              height: lado,
              child: Stack(
                children: [
                  RepaintBoundary(
                    key: _llave,
                    child: ClipRect(
                      child: Container(
                        color: Colors.black,
                        child: InteractiveViewer(
                          transformationController: _controlador,
                          minScale: 0.4,
                          maxScale: 8,
                          boundaryMargin: const EdgeInsets.all(double.infinity),
                          child: SizedBox(
                            width: lado,
                            height: lado,
                            child: Image.file(widget.archivo, fit: BoxFit.contain),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Máscara con el círculo guía (no se incluye en la imagen final).
                  IgnorePointer(child: CustomPaint(size: Size(lado, lado), painter: _MascaraCirculo(p.acento))),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.filledTonal(iconSize: 30, onPressed: () => _zoom(1 / 1.25, lado), icon: const Icon(Icons.remove)),
                const SizedBox(width: 24),
                IconButton.filledTonal(iconSize: 30, onPressed: () => _zoom(1.25, lado), icon: const Icon(Icons.add)),
              ],
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(children: [
                Expanded(
                  child: NeonButton(
                    label: 'Cancelar',
                    outlined: true,
                    height: 56,
                    fontSize: 19,
                    onPressed: _guardando ? null : () => Navigator.pop(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: NeonButton(
                    label: _guardando ? 'Guardando…' : 'Usar foto',
                    icon: Icons.check,
                    height: 56,
                    fontSize: 19,
                    onPressed: _guardando ? null : _confirmar,
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _MascaraCirculo extends CustomPainter {
  _MascaraCirculo(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final centro = size.center(Offset.zero);
    final r = size.width / 2;
    final fondo = Path()
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: centro, radius: r))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(fondo, Paint()..color = Colors.black.withValues(alpha: 0.65));
    canvas.drawCircle(
      centro,
      r - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _MascaraCirculo old) => old.color != color;
}
