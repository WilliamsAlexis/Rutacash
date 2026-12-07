import 'package:flutter/material.dart';

import '../app_state.dart';

/// Tablero de patrón 3x3: se arrastra el dedo por los puntos (numerados 0..8, de izquierda a derecha y de arriba abajo).
class PatronPad extends StatefulWidget {
  const PatronPad({super.key, required this.onTerminado, this.error = false, this.lado = 280});

  /// Se llama al soltar el dedo con los puntos unidos en orden.
  final void Function(List<int> puntos) onTerminado;

  /// true: el patrón se pinta en rojo (patrón incorrecto).
  final bool error;
  final double lado;

  @override
  State<PatronPad> createState() => _PatronPadState();
}

class _PatronPadState extends State<PatronPad> {
  final List<int> _puntos = [];
  Offset? _dedo;

  Offset _centro(int i) {
    final celda = widget.lado / 3;
    return Offset((i % 3) * celda + celda / 2, (i ~/ 3) * celda + celda / 2);
  }

  void _tocar(Offset pos) {
    _dedo = pos;
    for (var i = 0; i < 9; i++) {
      if ((pos - _centro(i)).distance < widget.lado / 8 && !_puntos.contains(i)) {
        _puntos.add(i);
      }
    }
    setState(() {});
  }

  void _soltar() {
    final res = List<int>.from(_puntos);
    setState(() {
      _puntos.clear();
      _dedo = null;
    });
    if (res.isNotEmpty) widget.onTerminado(res);
  }

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    final color = widget.error ? p.egreso : p.acento;
    // Listener (no GestureDetector): recibe el dedo directo y no compite con el scroll de la pantalla.
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _tocar(e.localPosition),
      onPointerMove: (e) => _tocar(e.localPosition),
      onPointerUp: (_) => _soltar(),
      onPointerCancel: (_) => _soltar(),
      child: SizedBox(
        width: widget.lado,
        height: widget.lado,
        child: CustomPaint(
          painter: _PintorPatron(
            puntos: List.of(_puntos),
            dedo: _dedo,
            color: color,
            reposo: p.textoSuave.withValues(alpha: 0.5),
            centro: _centro,
          ),
        ),
      ),
    );
  }
}

class _PintorPatron extends CustomPainter {
  _PintorPatron({required this.puntos, required this.dedo, required this.color, required this.reposo, required this.centro});
  final List<int> puntos;
  final Offset? dedo;
  final Color color;
  final Color reposo;
  final Offset Function(int) centro;

  @override
  void paint(Canvas canvas, Size size) {
    final linea = Paint()
      ..color = color.withValues(alpha: 0.7)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (var i = 1; i < puntos.length; i++) {
      canvas.drawLine(centro(puntos[i - 1]), centro(puntos[i]), linea);
    }
    if (puntos.isNotEmpty && dedo != null) canvas.drawLine(centro(puntos.last), dedo!, linea);
    for (var i = 0; i < 9; i++) {
      final activo = puntos.contains(i);
      canvas.drawCircle(centro(i), activo ? 16 : 9, Paint()..color = activo ? color : reposo);
      if (activo) {
        canvas.drawCircle(centro(i), 28, Paint()..color = color.withValues(alpha: 0.2));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PintorPatron o) => true;
}
