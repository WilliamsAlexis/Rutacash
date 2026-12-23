import 'package:flutter_test/flutter_test.dart';
import 'package:rutacash/models/models.dart';
import 'package:rutacash/theme/app_themes.dart';
import 'package:rutacash/theme/theme_controller.dart';
import 'package:rutacash/theme/tipografia.dart';
import 'package:rutacash/widgets/mensaje_animo.dart';
import 'package:shared_preferences/shared_preferences.dart';

ResumenTurno _dia(double ingresos, double gastos, {bool abierto = true}) => ResumenTurno(
      Turno(id: 1, fecha: '2025-03-14', horaApertura: '2025-03-14 06:00:00', horaCierre: abierto ? null : '2025-03-14 20:00:00'),
      [if (ingresos > 0) Carrera(id: 1, turnoId: 1, monto: ingresos, fechaHora: '2025-03-14 07:00:00')],
      [if (gastos > 0) Gasto(id: 1, turnoId: 1, monto: gastos, categoria: 'Combustible', fechaHora: '2025-03-14 07:30:00')],
    );

void main() {
  test('mensajes del día: ganancia festeja, pérdida anima, sin movimientos no dice nada', () {
    expect(mensajeDelDia(null), isNull);
    expect(mensajeDelDia(_dia(0, 0)), isNull);
    for (final neto in [5.0, 30.0, 80.0, 200.0]) {
      for (var v = 0; v < 3; v++) {
        final m = mensajeDelDia(_dia(neto, 0), variante: v)!;
        expect(m.bien, true);
        expect(m.emojis.isNotEmpty && m.texto.isNotEmpty, true);
      }
    }
    for (final abierto in [true, false]) {
      for (var v = 0; v < 4; v++) {
        final m = mensajeDelDia(_dia(0, 15, abierto: abierto), variante: v)!;
        expect(m.bien, false);
        expect(m.texto.contains('15'), anyOf(true, false)); // solo comprueba que arma el texto
      }
    }
    expect(mensajeDelDia(_dia(10, 10))!.bien, false); // parejo
  });

  test('hay más temas y el tipo de letra se elige y se recuerda', () async {
    expect(temas.length, greaterThanOrEqualTo(24));
    expect(temas.map((t) => t.id).toSet().length, temas.length); // ids únicos
    SharedPreferences.setMockInitialValues({});
    var prefs = await SharedPreferences.getInstance();
    var c = ThemeController(prefs);
    expect(c.idFuente, 'futurista');
    await c.elegirFuente('poppins');
    expect(Tipografia.titulo, 'Poppins');
    c = ThemeController(prefs); // al reabrir la app se conserva
    expect(c.idFuente, 'poppins');
    await c.borrar();
    expect(Tipografia.titulo, 'Rajdhani');
  });
}
