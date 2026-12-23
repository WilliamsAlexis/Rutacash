import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../database/app_database.dart';
import '../models/models.dart';
import '../theme/app_themes.dart';
import 'formatters.dart';
import 'lima_time.dart';
import '../theme/tipografia.dart';

/// Fila de un reporte: texto a la izquierda, valor a la derecha.
typedef FilaReporte = ({String izq, String der, Color? color});

class SeccionReporte {
  final String titulo;
  final List<FilaReporte> filas;
  const SeccionReporte(this.titulo, this.filas);
}

const _verde = Color(0xFF0E9F6E);
const _rojo = Color(0xFFE02450);

FilaReporte fila(String izq, String der, {Color? color}) => (izq: izq, der: der, color: color);

/// Dibuja un reporte (encabezado con el color del tema, recuadro de resumen y secciones) como PNG.
Future<Uint8List> generarReportePng({
  required String titulo,
  required String subtitulo,
  required List<FilaReporte> resumen,
  required FilaReporte total,
  required List<SeccionReporte> secciones,
  required RutaPalette p,
}) async {
  const ancho = 1080.0;
  const margen = 56.0;
  const filaAlto = 64.0;
  const gris = Color(0xFF5B6B80);
  const texto = Color(0xFF0E1A2B);
  const encabezado = 250.0;

  final acento = HSLColor.fromColor(p.acento).withLightness(0.38).toColor();
  final acento2 = HSLColor.fromColor(p.acento2).withLightness(0.38).toColor();

  TextPainter tp(String t, double size, Color color,
      {FontWeight w = FontWeight.w400, String? fam, double maxW = ancho - margen * 2, TextAlign al = TextAlign.left}) {
    return TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontFamily: fam ?? Tipografia.cuerpo, fontSize: size, color: color, fontWeight: w, height: 1.15)),
      textDirection: TextDirection.ltr,
      textAlign: al,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxW);
  }

  final resumenAlto = 40.0 + resumen.length * 56 + 110;
  var alto = encabezado + 40 + resumenAlto + 40;
  for (final s in secciones) {
    alto += 80 + (s.filas.isEmpty ? filaAlto : s.filas.length * filaAlto) + 20;
  }
  alto += 110;

  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, Rect.fromLTWH(0, 0, ancho, alto));
  canvas.drawRect(Rect.fromLTWH(0, 0, ancho, alto), Paint()..color = const Color(0xFFFFFFFF));
  canvas.drawRect(
    Rect.fromLTWH(0, 0, ancho, encabezado),
    Paint()..shader = ui.Gradient.linear(const Offset(0, 0), Offset(ancho, encabezado), [acento, acento2]),
  );
  tp('RUTACASH', 30, const Color(0xCCFFFFFF), w: FontWeight.w700, fam: Tipografia.titulo).paint(canvas, const Offset(margen, 44));
  tp(titulo, 64, const Color(0xFFFFFFFF), w: FontWeight.w700, fam: Tipografia.titulo).paint(canvas, const Offset(margen, 84));
  tp(subtitulo, 34, const Color(0xE6FFFFFF)).paint(canvas, const Offset(margen, 170));

  // Resumen
  var y = encabezado + 40;
  final caja = RRect.fromRectAndRadius(Rect.fromLTWH(margen, y, ancho - margen * 2, resumenAlto), const Radius.circular(28));
  canvas.drawRRect(caja, Paint()..color = const Color(0xFFF2F6FA));
  canvas.drawRRect(caja, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = acento.withValues(alpha: 0.4));
  void linea(String a, String b, double yy, Color col, {double size = 34, bool negrita = true}) {
    tp(a, 30, gris, maxW: 560).paint(canvas, Offset(margen + 32, yy));
    final t = tp(b, size, col, w: negrita ? FontWeight.w700 : FontWeight.w400, fam: Tipografia.titulo, al: TextAlign.right, maxW: 420);
    t.paint(canvas, Offset(ancho - margen - 32 - t.width, yy - 4));
  }
  var yy = y + 28;
  for (final f in resumen) {
    linea(f.izq, f.der, yy, f.color ?? texto);
    yy += 56;
  }
  canvas.drawLine(Offset(margen + 32, yy + 6), Offset(ancho - margen - 32, yy + 6), Paint()..color = const Color(0xFFD5DEE8)..strokeWidth = 2);
  tp(total.izq, 34, texto, w: FontWeight.w700).paint(canvas, Offset(margen + 32, yy + 40));
  final g = tp(total.der, 56, total.color ?? texto, w: FontWeight.w700, fam: Tipografia.titulo, al: TextAlign.right, maxW: 460);
  g.paint(canvas, Offset(ancho - margen - 32 - g.width, yy + 22));
  y += resumenAlto + 40;

  // Secciones
  for (final s in secciones) {
    tp(s.titulo, 38, texto, w: FontWeight.w700, fam: Tipografia.titulo).paint(canvas, Offset(margen, y));
    y += 70;
    if (s.filas.isEmpty) {
      tp('Sin datos.', 28, gris).paint(canvas, Offset(margen, y + 10));
      y += filaAlto;
    }
    var i = 0;
    for (final f in s.filas) {
      if (i.isEven) {
        canvas.drawRect(Rect.fromLTWH(margen - 16, y, ancho - margen * 2 + 32, filaAlto), Paint()..color = const Color(0xFFF7F9FB));
      }
      tp(f.izq, 30, texto, w: FontWeight.w600, maxW: 640).paint(canvas, Offset(margen, y + 14));
      final t = tp(f.der, 34, f.color ?? texto, w: FontWeight.w700, fam: Tipografia.titulo, al: TextAlign.right, maxW: 340);
      t.paint(canvas, Offset(ancho - margen - t.width, y + 12));
      y += filaAlto;
      i++;
    }
    y += 20;
  }

  final pie = tp('Generado con Rutacash · ${fechaCorta(LimaTime.now())} ${LimaTime.hhmm(LimaTime.ahoraTexto())}', 26, gris, al: TextAlign.center);
  pie.paint(canvas, Offset((ancho - pie.width) / 2, alto - 70));

  final img = await rec.endRecording().toImage(ancho.toInt(), alto.ceil());
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

List<FilaReporte> _filasMedios(Map<String, ({int carreras, double total})> datos) {
  final total = datos.values.fold<int>(0, (s, e) => s + e.carreras);
  final orden = datos.keys.toList()..sort((a, b) => datos[b]!.carreras.compareTo(datos[a]!.carreras));
  return [
    for (final m in orden)
      fila('$m · ${datos[m]!.carreras} ${datos[m]!.carreras == 1 ? 'carrera' : 'carreras'}',
          '${(datos[m]!.carreras * 100 / total).round()}%  ${soles(datos[m]!.total)}'),
  ];
}

/// Reporte de un día: ingresos, gastos, ganancia, medios de pago, montos y gastos.
Future<Uint8List> reporteDiaPng(ResumenTurno r, RutaPalette p) {
  final t = r.turno;
  return generarReportePng(
    titulo: 'Reporte del día',
    subtitulo: '${capitalizar(fechaLarga(LimaTime.parseDia(t.fecha)))}  ·  '
        '${LimaTime.hhmm(t.horaApertura)}${t.horaCierre != null ? ' - ${LimaTime.hhmm(t.horaCierre!)}' : ' (en curso)'}',
    resumen: [
      fila('Carreras', '${r.numCarreras}'),
      fila('Ingresos', soles(r.ingresos), color: _verde),
      fila('Gastos', soles(r.egresos), color: _rojo),
      fila('Promedio por carrera', soles(r.promedio)),
      if (r.porCobrar > 0) fila('Pendiente de cobro (no incluido)', soles(r.porCobrar), color: const Color(0xFFE8590C)),
    ],
    total: fila('Ganancia neta', soles(r.neto), color: r.neto >= 0 ? _verde : _rojo),
    secciones: [
      SeccionReporte('Carreras por monto', [for (final e in r.porMonto.entries) fila('${e.value} × ${soles(e.key)}', soles(e.key * e.value))]),
      SeccionReporte('Medios de pago', _filasMedios(r.porMedio)),
      SeccionReporte('Gastos', [
        for (final g in r.gastos) fila('${g.categoria}${g.nota != null ? ' · ${g.nota}' : ''}', '-${soles(g.monto)}', color: _rojo),
      ]),
    ],
    p: p,
  );
}

/// Reporte del mes: totales, ganancia por día y medios de pago.
Future<Uint8List> reporteMesPng({
  required String nombreMes,
  required List<TurnoLite> dias,
  required Map<String, ({int carreras, double total})> medios,
  required RutaPalette p,
}) {
  final orden = [...dias]..sort((a, b) => a.turno.fecha.compareTo(b.turno.fecha));
  final ingresos = orden.fold(0.0, (s, t) => s + t.ingresos);
  final gastos = orden.fold(0.0, (s, t) => s + t.egresos);
  final carreras = orden.fold(0, (s, t) => s + t.carreras);
  final neto = ingresos - gastos;
  return generarReportePng(
    titulo: 'Reporte del mes',
    subtitulo: nombreMes,
    resumen: [
      fila('Días trabajados', '${orden.length}'),
      fila('Carreras', '$carreras'),
      fila('Ingresos', soles(ingresos), color: _verde),
      fila('Gastos', soles(gastos), color: _rojo),
      fila('Promedio por día', soles(orden.isEmpty ? 0 : neto / orden.length)),
    ],
    total: fila('Ganancia neta', soles(neto), color: neto >= 0 ? _verde : _rojo),
    secciones: [
      SeccionReporte('Ganancia por día', [
        for (final t in orden)
          fila('${fechaCorta(LimaTime.parseDia(t.turno.fecha)).substring(0, 5)} · ${t.carreras} carreras', soles(t.neto),
              color: t.neto >= 0 ? null : _rojo),
      ]),
      SeccionReporte('Medios de pago', _filasMedios(medios)),
    ],
    p: p,
  );
}

/// Abre el menú de compartir de Android (WhatsApp, etc.) con la imagen y borra el archivo temporal.
Future<void> compartirPng(Uint8List png, String nombre, {String? texto}) async {
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/$nombre.png');
  await f.writeAsBytes(png, flush: true);
  try {
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], text: texto));
  } finally {
    if (await f.exists()) await f.delete();
  }
}

/// Comprobante de pago de un cliente: cuántas carreras pagó, el detalle y cuánto sigue debiendo.
Future<Uint8List> comprobanteCobroPng(CobroRealizado cobro, List<Carrera> carreras,
    {required String cliente, String? conductor, required RutaPalette p}) {
  final f = LimaTime.parse(cobro.fechaHora);
  final completas = carreras.where((c) => !c.parte).length;
  final parciales = carreras.where((c) => c.parte).length;
  final cantidad = [
    if (completas > 0) '$completas ${completas == 1 ? 'carrera' : 'carreras'}',
    if (parciales > 0) '$parciales ${parciales == 1 ? 'pago parcial' : 'pagos parciales'}',
  ].join(' + ');
  const naranja = Color(0xFFE8590C);
  return generarReportePng(
    titulo: 'Comprobante de pago',
    subtitulo: cliente,
    resumen: [
      fila('Fecha de pago', fechaCorta(f)),
      fila('Hora', LimaTime.hhmm(cobro.fechaHora)),
      fila('Medio de pago', cobro.medio),
      fila('Pagó', cantidad),
      if (conductor != null && conductor.trim().isNotEmpty) fila('Conductor', conductor),
    ],
    total: fila('Total pagado', soles(cobro.total), color: _verde),
    secciones: [
      SeccionReporte('Carreras pagadas', [
        for (final c in carreras)
          fila(
            '${fechaCorta(LimaTime.parse(c.fechaHora))} ${LimaTime.hhmm(c.fechaHora)}${c.parte ? ' (parcial)' : ''}',
            soles(c.monto),
          ),
      ]),
      SeccionReporte('Estado de su cuenta', [
        cobro.pendiente > 0.001
            ? fila('Aún debe', soles(cobro.pendiente), color: naranja)
            : fila('Sin deuda de carreras', 'Al día', color: _verde),
      ]),
    ],
    p: p,
  );
}

/// Comprobante de una carrera (para compartir con el pasajero o cliente).
Future<Uint8List> comprobanteCarreraPng(Carrera c, {String? conductor, required RutaPalette p}) {
  final f = LimaTime.parse(c.fechaHora);
  final String estado;
  Color? colorTotal = _verde;
  if (!c.pagada) {
    estado = 'Pendiente de pago';
    colorTotal = const Color(0xFFE8590C);
  } else if (c.deAdelanto) {
    estado = 'Pagado con su adelanto · ${c.medioPago}';
  } else {
    estado = 'Pagado · ${c.medioPago}';
  }
  final d = c.detalles;
  return generarReportePng(
    titulo: 'Comprobante de carrera',
    subtitulo: 'N° ${c.id.toString().padLeft(6, '0')}',
    resumen: [
      fila('Fecha', fechaCorta(f)),
      fila('Hora', LimaTime.hhmm(c.fechaHora)),
      if (c.clienteNombre != null) fila('Cliente', c.clienteNombre!),
      fila('Estado', estado, color: c.pagada ? null : colorTotal),
      if (conductor != null && conductor.trim().isNotEmpty) fila('Conductor', conductor),
    ],
    total: fila('Total', soles(c.monto), color: colorTotal),
    secciones: [
      if (!d.esVacio)
        SeccionReporte('Detalles del viaje', [
          if (d.pasajero != null) fila('Pasajero: ${d.pasajero}', ''),
          if (d.origen != null) fila('Partida: ${d.origen}', ''),
          if (d.destino != null) fila('Destino: ${d.destino}', ''),
        ]),
    ],
    p: p,
  );
}
