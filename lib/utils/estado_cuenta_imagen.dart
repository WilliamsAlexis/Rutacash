import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../models/models.dart';
import '../theme/app_themes.dart';
import 'formatters.dart';
import 'lima_time.dart';
import '../theme/tipografia.dart';

/// Dibuja el estado de cuenta de un cliente como imagen PNG (para compartir por WhatsApp).
/// Se pinta directamente en un lienzo, sin necesidad de mostrar nada en pantalla.
Future<Uint8List> generarEstadoCuentaPng(
  ClienteResumen c,
  List<MovimientoCuenta> movimientos,
  RutaPalette p, {
  bool soloPendientes = false,
}) async {
  const ancho = 1080.0;
  const margen = 56.0;
  const filaAlto = 84.0;
  const gris = Color(0xFF5B6B80);
  const texto = Color(0xFF0E1A2B);
  const verde = Color(0xFF0E9F6E);
  const rojo = Color(0xFFE02450);

  // Colores de acento: se usan los del tema actual (versión oscurecida si es necesario).
  final acento = HSLColor.fromColor(p.acento).withLightness(0.38).toColor();
  final acento2 = HSLColor.fromColor(p.acento2).withLightness(0.38).toColor();

  final filas = soloPendientes ? movimientos.where((m) => !m.esPago && !m.pagada).toList() : movimientos;
  final saldo = c.saldo;

  TextPainter tp(String t, double size, Color color,
      {FontWeight w = FontWeight.w400, String? fam, double maxW = ancho - margen * 2, TextAlign al = TextAlign.left}) {
    return TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontFamily: fam ?? Tipografia.cuerpo, fontSize: size, color: color, fontWeight: w, height: 1.15)),
      textDirection: TextDirection.ltr,
      textAlign: al,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: maxW);
  }

  const encabezado = 290.0;
  const resumenAlto = 330.0;
  final alto = encabezado + resumenAlto + 130 + (filas.isEmpty ? 120 : filas.length * filaAlto) + 130;

  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, Rect.fromLTWH(0, 0, ancho, alto));

  // Fondo blanco
  canvas.drawRect(Rect.fromLTWH(0, 0, ancho, alto), Paint()..color = const Color(0xFFFFFFFF));

  // Banda superior con degradado del tema
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, ancho, encabezado),
    Paint()..shader = ui.Gradient.linear(const Offset(0, 0), const Offset(ancho, encabezado), [acento, acento2]),
  );
  tp('RUTACASH', 30, const Color(0xCCFFFFFF), w: FontWeight.w700, fam: Tipografia.titulo).paint(canvas, const Offset(margen, 44));
  tp('Estado de cuenta', 64, const Color(0xFFFFFFFF), w: FontWeight.w700, fam: Tipografia.titulo).paint(canvas, const Offset(margen, 82));
  tp(c.cliente.nombre, 44, const Color(0xFFFFFFFF), w: FontWeight.w600).paint(canvas, const Offset(margen, 160));
  final ahora = LimaTime.now();
  final sub = '${c.cliente.telefono != null ? '${c.cliente.telefono} · ' : ''}'
      '${fechaCorta(ahora)} ${LimaTime.hhmm(LimaTime.ahoraTexto())}';
  tp(sub, 28, const Color(0xE6FFFFFF)).paint(canvas, const Offset(margen, 224));

  // Recuadro de resumen
  var y = encabezado + 40;
  final caja = RRect.fromRectAndRadius(Rect.fromLTWH(margen, y, ancho - margen * 2, resumenAlto - 40), const Radius.circular(28));
  canvas.drawRRect(caja, Paint()..color = const Color(0xFFF2F6FA));
  canvas.drawRRect(caja, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = acento.withValues(alpha: 0.4));

  void linea(String a, String b, double yy, {Color col = texto}) {
    tp(a, 30, gris).paint(canvas, Offset(margen + 32, yy));
    final t = tp(b, 34, col, w: FontWeight.w700, fam: Tipografia.titulo, al: TextAlign.right);
    t.paint(canvas, Offset(ancho - margen - 32 - t.width, yy - 4));
  }

  linea('Adelantos recibidos', soles(c.pagado), y + 28, col: verde);
  linea('Carreras pagadas / con adelanto', soles(c.pagadas + c.usado), y + 82);
  linea('Carreras pendientes de pago', soles(c.pendiente), y + 136, col: rojo);
  canvas.drawLine(Offset(margen + 32, y + 196), Offset(ancho - margen - 32, y + 196), Paint()..color = const Color(0xFFD5DEE8)..strokeWidth = 2);
  final etiqueta = saldo > 0 ? 'Adelanto a favor' : (saldo < 0 ? 'Saldo por pagar' : 'Cuenta al día');
  final colSaldo = saldo > 0 ? verde : (saldo < 0 ? rojo : gris);
  tp(etiqueta, 32, texto, w: FontWeight.w700).paint(canvas, Offset(margen + 32, y + 218));
  final grande = tp(soles(saldo.abs()), 56, colSaldo, w: FontWeight.w700, fam: Tipografia.titulo, al: TextAlign.right);
  grande.paint(canvas, Offset(ancho - margen - 32 - grande.width, y + 200));

  // Tabla
  y = encabezado + resumenAlto + 20;
  tp(soloPendientes ? 'Carreras pendientes de pago' : 'Detalle de movimientos', 36, texto, w: FontWeight.w700, fam: Tipografia.titulo)
      .paint(canvas, Offset(margen, y));
  y += 66;
  if (filas.isEmpty) {
    tp('No hay movimientos para mostrar.', 30, gris).paint(canvas, Offset(margen, y + 20));
  }
  var i = 0;
  for (final m in filas) {
    if (i.isEven) {
      canvas.drawRect(Rect.fromLTWH(margen - 16, y, ancho - margen * 2 + 32, filaAlto), Paint()..color = const Color(0xFFF7F9FB));
    }
    final f = LimaTime.parse(m.fechaHora);
    tp('${fechaCorta(f).substring(0, 5)}  ${LimaTime.hhmm(m.fechaHora)}', 28, gris).paint(canvas, Offset(margen, y + 14));
    final String detalle;
    final Color colMonto;
    final String monto;
    if (m.esPago) {
      detalle = 'Adelanto / pago${m.medio != null ? ' · ${m.medio}' : ''}';
      colMonto = verde;
      monto = '+${soles(m.monto)}';
    } else if (m.pagada) {
      detalle = m.deAdelanto ? 'Carrera · con su adelanto (${m.medio})' : 'Carrera · pagada${m.medio != null ? ' (${m.medio})' : ''}';
      colMonto = gris;
      monto = soles(m.monto);
    } else {
      detalle = 'Carrera · pendiente de pago';
      colMonto = rojo;
      monto = soles(m.monto);
    }
    final extra = m.esPago ? null : m.detalles.resumen;
    tp(detalle, 30, texto, w: FontWeight.w600, maxW: 560).paint(canvas, Offset(margen + 230, y + (extra == null ? 12 : 4)));
    if (extra != null) tp(extra, 22, gris, maxW: 560).paint(canvas, Offset(margen + 230, y + 46));
    final tm = tp(monto, 36, colMonto, w: FontWeight.w700, fam: Tipografia.titulo, al: TextAlign.right, maxW: 240);
    tm.paint(canvas, Offset(ancho - margen - tm.width, y + 18));
    y += filaAlto;
    i++;
  }

  // Pie
  final pie = tp('Generado con Rutacash', 26, gris, al: TextAlign.center);
  pie.paint(canvas, Offset((ancho - pie.width) / 2, alto - 70));

  final img = await rec.endRecording().toImage(ancho.toInt(), alto.ceil());
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}
