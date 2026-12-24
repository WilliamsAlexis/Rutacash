import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rutacash/app_state.dart';
import 'package:rutacash/database/app_database.dart';
import 'package:rutacash/models/models.dart';
import 'package:rutacash/screens/perfil_screen.dart';
import 'package:rutacash/seguridad/seguridad.dart';
import 'package:rutacash/theme/app_themes.dart';
import 'package:rutacash/theme/theme_controller.dart';
import 'package:rutacash/theme/tipografia.dart';
import 'package:rutacash/utils/icono_app.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('tipos de letra: todos tienen su archivo declarado en pubspec', () {
    expect(fuentes.length, greaterThanOrEqualTo(14));
    expect(fuentes.map((f) => f.id).toSet().length, fuentes.length);
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final f in fuentes) {
      for (final fam in {f.titulo, f.cuerpo}) {
        expect(pubspec.contains('family: $fam'), true, reason: 'falta la familia $fam');
      }
    }
    for (final m in RegExp(r'asset: (assets/fonts/[^\s]+)').allMatches(pubspec)) {
      expect(File(m.group(1)!).existsSync(), true, reason: m.group(1));
    }
  });

  test('íconos: cada uno tiene su alias de Android, su vista previa y está en el código nativo', () {
    expect(iconosApp.length, greaterThanOrEqualTo(24));
    expect(iconosApp.map((i) => i.id).toSet().length, iconosApp.length);
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final kt = File('android/app/src/main/kotlin/com/rutacash/app/MainActivity.kt').readAsStringSync();
    final listaKt = RegExp(r'ICONOS = listOf\(([^)]*)\)').firstMatch(kt)!.group(1)!;
    for (final i in iconosApp) {
      expect(manifest.contains('android:name=".Icono_${i.id}"'), true, reason: 'alias ${i.id}');
      expect(listaKt.contains('"${i.id}"'), true, reason: 'MainActivity ${i.id}');
      expect(File(i.asset).existsSync(), true, reason: i.asset);
      for (final d in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
        expect(File('android/app/src/main/res/mipmap-$d/ic_launcher_${i.id}.png').existsSync(), true, reason: '${i.id} $d');
      }
      expect(File('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher_${i.id}.xml').existsSync(), true, reason: i.id);
    }
    expect(RegExp('"').allMatches(listaKt).length ~/ 2, iconosApp.length);
    // Solo el primero arranca habilitado.
    expect(RegExp(r'android:enabled="true"').allMatches(manifest).length, greaterThanOrEqualTo(1));
  });

  testWidgets('Perfil: Apariencia, Tipo de letra e Ícono abren una ventana flotante que se cierra con la X', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    late AppState estado;
    await tester.runAsync(() async {
      final db = await AppDatabase.abrir(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      estado = AppState(db, ThemeController(prefs), Seguridad(prefs));
      estado.usuario = Usuario(nombres: 'Williams', apellidos: 'López', sexo: Sexo.masculino, fechaNacimiento: DateTime(1990, 5, 1));
    });
    await tester.pumpWidget(AppScope(
      state: estado,
      child: ListenableBuilder(
        listenable: estado,
        builder: (_, __) => MaterialApp(theme: construirTema(estado.theme.paleta), home: const Scaffold(body: PerfilScreen())),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));

    // La pantalla ya no muestra las listas largas: solo los tres botones.
    expect(find.text('Personalizar'), findsOneWidget);
    expect(find.text('Apariencia'), findsOneWidget);
    expect(find.text('Tipo de letra'), findsOneWidget);
    expect(find.text('Ícono de la app'), findsOneWidget);
    expect(find.text('Rosa Neón'), findsNothing);
    expect(find.text('Divertida'), findsNothing);

    // Apariencia: elegir un tema cambia el color al instante.
    await tester.ensureVisible(find.text('Apariencia'));
    await tester.tap(find.text('Apariencia'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cerrar_ventana')), findsOneWidget);
    expect(find.text('Claro'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Grafito'), 300, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Grafito'));
    await tester.pumpAndSettle();
    expect(estado.theme.idColor, 'grafito');
    await tester.tap(find.byKey(const Key('cerrar_ventana')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cerrar_ventana')), findsNothing);

    // Tipo de letra.
    await tester.ensureVisible(find.text('Tipo de letra'));
    await tester.tap(find.text('Tipo de letra'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Compacta'), 300, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Compacta'));
    await tester.pumpAndSettle();
    expect(estado.theme.idFuente, 'oswald');
    expect(Tipografia.titulo, 'Oswald');
    await tester.tap(find.byKey(const Key('cerrar_ventana')));
    await tester.pumpAndSettle();

    // Ícono de la app (se cierra tocando fuera de la ventana).
    await tester.ensureVisible(find.text('Ícono de la app'));
    await tester.tap(find.text('Ícono de la app'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cerrar_ventana')), findsOneWidget);
    expect(find.text('Rayo neón'), findsWidgets);
    await tester.tapAt(const Offset(3, 3));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cerrar_ventana')), findsNothing);
    expect(tester.takeException(), isNull);
    Tipografia.actual = fuentes.first;
  });
}
