import 'package:intl/intl.dart';

/// Formatea soles peruanos: S/ 24 o S/ 24.50 (sin decimales si es entero).
String soles(num monto, {bool signo = false}) {
  final neg = monto < 0;
  final abs = monto.abs();
  final entero = (abs - abs.roundToDouble()).abs() < 0.005;
  final txt = entero
      ? NumberFormat('#,##0', 'es_PE').format(abs.round())
      : NumberFormat('#,##0.00', 'es_PE').format(abs);
  final prefijo = neg ? '-' : (signo && abs > 0 ? '+' : '');
  return '${prefijo}S/ $txt';
}

/// Monto corto para etiquetas de botones/listas: S/3
String solesCorto(num monto) => soles(monto).replaceFirst('S/ ', 'S/');

/// Fecha larga en español: "viernes 14 de marzo".
String fechaLarga(DateTime d) {
  final t = DateFormat("EEEE d 'de' MMMM", 'es').format(d);
  return t[0].toUpperCase() + t.substring(1);
}

String fechaCorta(DateTime d) => DateFormat('dd/MM/yyyy').format(d);

String capitalizar(String s) =>
    s.trim().split(RegExp(r'\s+')).map((p) => p.isEmpty ? p : p[0].toUpperCase() + p.substring(1).toLowerCase()).join(' ');

/// Interpreta un monto escrito por el usuario ("3", "3.5", "3,50"). Devuelve null si es inválido.
double? parseMonto(String texto) {
  final v = double.tryParse(texto.trim().replaceAll(',', '.'));
  if (v == null || v <= 0 || v > 99999) return null;
  return (v * 100).round() / 100;
}
