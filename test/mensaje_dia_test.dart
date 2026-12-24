import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rutacash/app_state.dart';
import 'package:rutacash/database/app_database.dart';
import 'package:rutacash/screens/home_screen.dart';
import 'package:rutacash/seguridad/seguridad.dart';
import 'package:rutacash/theme/theme_controller.dart';
import 'package:rutacash/utils/lima_time.dart';
import 'package:rutacash/utils/mensajes_dia.dart';
import 'package:rutacash/widgets/mensaje_inicio_dia.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('hay muchos mensajes, sin repetir, de las cuatro categorías', () {
    expect(mensajesDelDia.length, greaterThanOrEqualTo(110));
    expect(mensajesDelDia.map((m) => m.texto).toSet().length, mensajesDelDia.length);
    for (final c in CategoriaMensaje.values) {
      expect(mensajesDelDia.where((m) => m.categoria == c).length, greaterThanOrEqualTo(19), reason: c.name);
    }
    expect(mensajesDelDia.every((m) => m.emoji.isNotEmpty && m.texto.length > 20), true);
    // Dios y bendición están bien representados.
    expect(mensajesDelDia.where((m) => m.texto.contains('Dios') || m.texto.contains('Señor') || m.texto.contains('Jehová')).length,
        greaterThan(60));
  });

  test('el mensaje es el mismo todo el día y cambia al día siguiente', () {
    final hoy = mensajeParaDia('2025-03-14');
    expect(mensajeParaDia('2025-03-14'), same(hoy));
    var distintos = <String>{};
    var cat = <CategoriaMensaje>[];
    for (var d = 1; d <= 30; d++) {
      final m = mensajeParaDia('2025-04-${d.toString().padLeft(2, '0')}');
      distintos.add(m.texto);
      cat.add(m.categoria);
    }
    expect(distintos.length, 30); // 30 días seguidos sin repetir
    for (var i = 1; i < cat.length; i++) {
      expect(cat[i] == cat[i - 1], false); // no repite la categoría dos días seguidos
    }
    final todas = mensajesDelDia;
    for (var i = 0; i < todas.length; i++) {
      expect(todas[i].categoria == todas[(i + 1) % todas.length].categoria, false, reason: 'posición $i');
    }
    expect(saludoSegunHora(7), 'Buenos días');
    expect(saludoSegunHora(15), 'Buenas tardes');
    expect(saludoSegunHora(21), 'Buenas noches');
  });

  testWidgets('el mensaje sale solo la primera vez del día y se cierra con la X', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var ahora = DateTime.utc(2025, 3, 14, 13, 0);
    LimaTime.setClockForTesting(() => ahora);
    addTearDown(LimaTime.resetClock);
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const Scaffold();
    })));
    // Sin AppScope la paleta falla: se envuelve con un estado real.
    late AppState estado;
    await tester.runAsync(() async {
      final db = await AppDatabase.abrir(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      estado = AppState(db, ThemeController(prefs), Seguridad(prefs));
    });
    await tester.pumpWidget(AppScope(
      state: estado,
      child: MaterialApp(home: Builder(builder: (c) {
        ctx = c;
        return const Scaffold();
      })),
    ));

    var mostro = false;
    final f = mostrarMensajeDelDiaSiToca(ctx, nombre: 'Williams', prefs: prefs).then((v) => mostro = v);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cerrar_mensaje_dia')), findsOneWidget);
    expect(find.textContaining('Williams'), findsOneWidget);
    expect(find.text(mensajeParaDia('2025-03-14').texto), findsOneWidget);
    await tester.tap(find.byKey(const Key('cerrar_mensaje_dia')));
    await tester.pumpAndSettle();
    await f;
    expect(mostro, true);
    expect(find.byKey(const Key('cerrar_mensaje_dia')), findsNothing);

    // Segunda apertura del mismo día: no vuelve a salir.
    final otra = await mostrarMensajeDelDiaSiToca(ctx, nombre: 'Williams', prefs: prefs);
    expect(otra, false);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cerrar_mensaje_dia')), findsNothing);

    // Al día siguiente vuelve a salir, con otro mensaje.
    ahora = DateTime.utc(2025, 3, 15, 13, 0);
    final f2 = mostrarMensajeDelDiaSiToca(ctx, nombre: 'Williams', prefs: prefs);
    await tester.pumpAndSettle();
    expect(find.text(mensajeParaDia('2025-03-15').texto), findsOneWidget);
    expect(mensajeParaDia('2025-03-15').texto == mensajeParaDia('2025-03-14').texto, false);
    // También se cierra tocando fuera de la ventana.
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    await f2;
    expect(find.byKey(const Key('cerrar_mensaje_dia')), findsNothing);
  });

  testWidgets('el resumen del día tiene botón para compartir en imagen y funciona', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    late AppState estado;
    await tester.runAsync(() async {
      final db = await AppDatabase.abrir(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      final t = await db.aperturarHoy();
      await db.agregarCarrera(t.id, 40, 'Efectivo');
      await db.agregarGasto(t.id, 5, 'Combustible', null);
      estado = AppState(db, ThemeController(prefs), Seguridad(prefs));
      await estado.refrescar();
    });
    await tester.pumpWidget(AppScope(
      state: estado,
      child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ResumenDelDia(r: estado.resumenHoy, nombre: 'Williams López')))),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Resumen de hoy'), findsOneWidget);
    expect(find.text('Ganancia neta'), findsOneWidget);
    expect(find.byIcon(Icons.share), findsOneWidget);
    await tester.tap(find.byIcon(Icons.share));
    await tester.pump();
    expect(find.byIcon(Icons.share), findsNothing); // mientras captura, el botón se oculta
    expect(find.text('Resumen de hoy · Williams López'), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1800)));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
}
