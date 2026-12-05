import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'database/app_database.dart';
import 'utils/actualizador.dart';
import 'screens/main_shell.dart';
import 'screens/registro_screen.dart';
import 'theme/app_themes.dart';
import 'theme/theme_controller.dart';
import 'widgets/glass_card.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es');
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // Todo es local: base SQLite + preferencias del teléfono. Sin internet.
  final prefs = await SharedPreferences.getInstance();
  final db = await AppDatabase.abrir();
  final state = AppState(db, ThemeController(prefs));
  Actualizador.limpiarDescargas(); // borra instaladores viejos, sin esperar
  await state.iniciar();
  runApp(RutacashApp(state: state));
}

class RutacashApp extends StatelessWidget {
  const RutacashApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      // Se reconstruye al cambiar tema o usuario.
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          final p = state.theme.paleta;
          SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: p.claro ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: p.claro ? Brightness.dark : Brightness.light,
          ));
          return MaterialApp(
            title: 'Rutacash',
            debugShowCheckedModeBanner: false,
            theme: construirTema(p),
            locale: const Locale('es', 'PE'),
            supportedLocales: const [Locale('es', 'PE'), Locale('es')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            // El fondo neón envuelve todas las pantallas.
            builder: (context, child) => FondoNeon(child: child!),
            home: state.usuario == null ? const RegistroScreen() : const MainShell(),
          );
        },
      ),
    );
  }
}
