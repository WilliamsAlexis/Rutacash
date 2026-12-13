import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'database/app_database.dart';
import 'utils/actualizador.dart';
import 'screens/main_shell.dart';
import 'screens/registro_screen.dart';
import 'nube/firebase_nube.dart';
import 'nube/inicio_google.dart';
import 'nube/red_conectividad.dart';
import 'nube/respaldo_nube.dart';
import 'seguridad/pantallas.dart';
import 'seguridad/seguridad.dart';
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
  // Respaldo en la nube (opcional): si Firebase no arranca, la app funciona igual sin nube.
  RespaldoNube? nube;
  if (await iniciarFirebase()) {
    nube = RespaldoNube(prefs, CuentaGoogle(), AlmacenFirestore(),
        versionApp: (await PackageInfo.fromPlatform()).version, red: RedConectividad());
  }
  final state = AppState(db, ThemeController(prefs), Seguridad(prefs), nube: nube);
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
            home: const PuertaSeguridad(),
          );
        },
      ),
    );
  }
}

/// Decide qué pantalla mostrar: bloqueo → inicio de sesión con Google → registro → elegir protección → app.
class PuertaSeguridad extends StatefulWidget {
  const PuertaSeguridad({super.key});
  @override
  State<PuertaSeguridad> createState() => _PuertaState();
}

class _PuertaState extends State<PuertaSeguridad> with WidgetsBindingObserver {
  /// Se vuelve a pedir el bloqueo si la app estuvo fuera de pantalla más de este tiempo.
  static const _tiempoFuera = Duration(minutes: 2);
  bool _desbloqueado = false;
  DateTime? _pausa;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState e) {
    if (e == AppLifecycleState.paused) {
      _pausa ??= DateTime.now();
    } else if (e == AppLifecycleState.resumed) {
      final p = _pausa;
      _pausa = null;
      if (p != null && DateTime.now().difference(p) > _tiempoFuera && _desbloqueado) {
        setState(() => _desbloqueado = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final sec = s.seguridad;
    final nube = s.nube;
    return ListenableBuilder(
      listenable: Listenable.merge([sec, if (nube != null) nube]),
      builder: (context, _) {
        // Sin sesión de Google (ni modo local elegido) o con la decisión del respaldo pendiente no se entra a la app.
        // Si Firebase no pudo iniciarse en este teléfono, no hay forma de pedirla y se omite.
        final sinSesion = nube != null && !nube.modoLocal && !(nube.conSesion && nube.resuelto);
        if (s.usuario == null) {
          _desbloqueado = true; // recién registrado: no se le pide el bloqueo en esta sesión
          return sinSesion ? const InicioGoogleScreen() : const RegistroScreen();
        }
        // Sin bloqueo: se considera desbloqueado, así al activar un patrón o contraseña desde Perfil
        // la app no se bloquea de golpe y sigue en la pantalla donde estabas.
        if (!sec.tieneBloqueo) _desbloqueado = true;
        // Primero el bloqueo y después Google: así nadie puede vincular su propia cuenta a un teléfono bloqueado.
        if (sec.tieneBloqueo && !_desbloqueado) {
          return BloqueoScreen(seguridad: sec, onDesbloqueado: () => setState(() => _desbloqueado = true));
        }
        if (sinSesion) return const InicioGoogleScreen();
        final cuentaNube = nube?.cuenta;
        if (cuentaNube != null && !sec.tieneCuenta) {
          // Sesión iniciada en una versión anterior: se vincula la cuenta para poder recuperar el acceso.
          WidgetsBinding.instance.addPostFrameCallback((_) => sec.vincularCuenta(cuentaNube.correo).catchError((_) {}));
        }
        if (!sec.inicialHecho) return EleccionInicialScreen(seguridad: sec);
        return const MainShell();
      },
    );
  }
}
