import 'package:intl/intl.dart';

/// Utilidades de fecha/hora en la zona America/Lima (UTC-5, sin horario de verano).
/// Se calcula a partir de UTC para no depender de la zona horaria del teléfono.
class LimaTime {
  LimaTime._();

  /// Reloj inyectable para pruebas (por ejemplo, simular el cambio de día).
  static DateTime Function() _clock = () => DateTime.now().toUtc();

  static void setClockForTesting(DateTime Function() clock) => _clock = clock;
  static void resetClock() => _clock = () => DateTime.now().toUtc();

  /// Fecha/hora actual de Lima (objeto "local" sin zona, con valores de Lima).
  static DateTime now() {
    final l = _clock().subtract(const Duration(hours: 5));
    return DateTime(l.year, l.month, l.day, l.hour, l.minute, l.second);
  }

  static final _fDia = DateFormat('yyyy-MM-dd');
  static final _fFechaHora = DateFormat('yyyy-MM-dd HH:mm:ss');

  /// "2025-03-14"
  static String hoy() => _fDia.format(now());
  static String diaDe(DateTime d) => _fDia.format(d);

  /// "2025-03-14 18:45:10"
  static String ahoraTexto() => _fFechaHora.format(now());

  static DateTime parse(String s) => _fFechaHora.parse(s.length == 10 ? '$s 00:00:00' : s);
  static DateTime parseDia(String s) => _fDia.parse(s);

  /// "18:45"
  static String hhmm(String fechaHora) => DateFormat('HH:mm').format(parse(fechaHora));

  /// ¿Hoy es el cumpleaños? (compara solo día y mes)
  static bool esCumpleanios(DateTime nacimiento) {
    final h = now();
    if (nacimiento.month == 2 && nacimiento.day == 29) {
      // En años no bisiestos se celebra el 28 de febrero.
      final bisiesto = DateTime(h.year, 3, 0).day == 29;
      if (!bisiesto) return h.month == 2 && h.day == 28;
    }
    return h.month == nacimiento.month && h.day == nacimiento.day;
  }

  /// Edad en años cumplidos a la fecha de hoy (Lima).
  static int edad(DateTime nacimiento) {
    final h = now();
    var e = h.year - nacimiento.year;
    if (h.month < nacimiento.month || (h.month == nacimiento.month && h.day < nacimiento.day)) e--;
    return e;
  }
}
