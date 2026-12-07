import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rutacash/app_state.dart';
import 'package:rutacash/seguridad/seguridad.dart';
import 'package:rutacash/database/app_database.dart';
import 'package:rutacash/theme/theme_controller.dart';
import 'package:rutacash/widgets/profit_chart.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// El gráfico de ganancia de "Hoy" debe dibujarse sin errores cuando hay carreras.
void main() {
  sqfliteFfiInit();

  testWidgets('gráfico Hoy se dibuja con carreras', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    late AppState estado;
    await tester.runAsync(() async {
      final db = await AppDatabase.abrir(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      final t = await db.aperturarHoy();
      for (final m in [3.0, 4.0, 5.0]) {
        await db.agregarCarrera(t.id, m, 'Yape');
      }
      estado = AppState(db, ThemeController(prefs), Seguridad(prefs));
      await estado.refrescar();
    });
    await tester.pumpWidget(AppScope(
      state: estado,
      child: const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: GananciaChart()))),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(find.text('Ingresos acumulados por hora'), findsOneWidget);
    for (final periodo in ['Semana', 'Mes']) {
      await tester.tap(find.text(periodo));
      await tester.pump(); // dispara la consulta
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 400)));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull, reason: periodo);
    }
  });
}
