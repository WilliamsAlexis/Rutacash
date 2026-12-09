import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rutacash/app_state.dart';
import 'package:rutacash/database/app_database.dart';
import 'package:rutacash/seguridad/seguridad.dart';
import 'package:rutacash/theme/theme_controller.dart';
import 'package:rutacash/widgets/aviso_carrera.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Aviso de carrera registrada: centrado, con colores del tema, dura 3 s y se cierra solo.
void main() {
  sqfliteFfiInit();

  Future<AppState> estado() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    late AppState e;
    await TestWidgetsFlutterBinding.instance.runAsync(() async {
      final db = await AppDatabase.abrir(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      e = AppState(db, ThemeController(prefs), Seguridad(prefs));
    });
    return e;
  }

  testWidgets('aparece al centro, usa el color del tema, dura 3 s y se desvanece', (tester) async {
    final e = await estado();
    var compartido = 0;
    await tester.pumpWidget(AppScope(
      state: e,
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => mostrarAvisoCarrera(ctx, mensaje: 'Carrera de S/5 registrada', onComprobante: () => compartido++),
              child: const Text('mostrar'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mostrar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Carrera de S/5 registrada'), findsOneWidget);

    // Centrado en la pantalla (horizontal y vertical).
    final centro = tester.getCenter(find.byIcon(Icons.check_circle));
    final pantalla = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect((centro.dx - pantalla.width / 2).abs(), lessThan(2));
    expect((centro.dy - pantalla.height / 2).abs(), lessThan(pantalla.height * 0.15));

    // Color del tema: degradado de acento → acento 2.
    final caja = tester.widget<Container>(find.ancestor(of: find.byIcon(Icons.check_circle), matching: find.byType(Container)).first);
    final grad = (caja.decoration as BoxDecoration).gradient as LinearGradient;
    expect(grad.colors, [e.theme.paleta.acento, e.theme.paleta.acento2]);

    // A los ~3 s sigue visible; poco después empieza a cerrarse y desaparece.
    await tester.pump(const Duration(milliseconds: 2400));
    expect(find.text('Carrera de S/5 registrada'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Carrera de S/5 registrada'), findsNothing);
    expect(compartido, 0);
  });

  testWidgets('al tocar "Compartir comprobante" se llama y el aviso se cierra', (tester) async {
    final e = await estado();
    var compartido = 0;
    await tester.pumpWidget(AppScope(
      state: e,
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => mostrarAvisoCarrera(ctx, mensaje: 'Hola', onComprobante: () => compartido++),
              child: const Text('mostrar'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mostrar'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Compartir comprobante'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(compartido, 1);
    expect(find.text('Hola'), findsNothing);
  });
}
