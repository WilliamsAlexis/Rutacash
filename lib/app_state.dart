import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:path_provider/path_provider.dart';

import 'database/app_database.dart';
import 'nube/respaldo_nube.dart';
import 'seguridad/seguridad.dart';
import 'models/models.dart';
import 'theme/app_themes.dart';
import 'theme/theme_controller.dart';
import 'utils/lima_time.dart';

/// Estado global de la app: usuario, turno de hoy y tema. Todo viene de SQLite.
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState(this.db, this.theme, this.seguridad, {this.nube}) {
    // Al cambiar el tema, se redibuja toda la app al instante.
    theme.addListener(notifyListeners);
    nube?.extras = _extrasNube;
    nube?.aplicarExtras = _aplicarExtras;
  }

  final AppDatabase db;
  final ThemeController theme;
  final Seguridad seguridad;

  /// Respaldo en la nube (Google + Firebase). Es null si Firebase no se pudo iniciar: la app sigue sin nube.
  final RespaldoNube? nube;

  Usuario? usuario;
  Turno? turnoHoy;
  ResumenTurno? resumenHoy;

  /// Se vuelve true al abrir la app si hoy es el cumpleaños (se muestra una vez por apertura).
  bool mostrarCumple = false;

  /// Foto de perfil (archivo PNG dentro de la carpeta privada de la app).
  File? fotoPerfil;

  static const _claveFoto = 'foto_perfil';

  Future<void> _cargarFoto() async {
    final nombre = await db.ajuste(_claveFoto);
    File? f;
    if (nombre != null) {
      final dir = await getApplicationDocumentsDirectory();
      final candidato = File('${dir.path}/$nombre');
      if (await candidato.exists()) f = candidato;
    }
    fotoPerfil = f;
  }

  Future<void> _borrarArchivoFoto() async {
    final f = fotoPerfil;
    if (f != null) {
      imageCache.evict(FileImage(f));
      if (await f.exists()) await f.delete();
    }
    fotoPerfil = null;
  }

  /// Guarda la foto ya recortada (PNG) en el almacenamiento privado de la app.
  Future<void> guardarFoto(Uint8List png) async {
    final dir = await getApplicationDocumentsDirectory();
    final nombre = 'foto_${DateTime.now().millisecondsSinceEpoch}.png';
    await File('${dir.path}/$nombre').writeAsBytes(png, flush: true);
    await _borrarArchivoFoto();
    await db.guardarAjuste(_claveFoto, nombre);
    await _cargarFoto();
    notifyListeners();
  }

  Future<void> quitarFoto() async {
    await _borrarArchivoFoto();
    await db.borrarAjuste(_claveFoto);
    notifyListeners();
  }

  String _diaCargado = LimaTime.hoy();
  Timer? _timer;

  Future<void> iniciar() async {
    usuario = await db.obtenerUsuario();
    if (usuario != null && !theme.tieneTema) await theme.elegir(temaSugerido(usuario!.sexo));
    await _cargarFoto();
    await refrescar();
    _evaluarCumple();
    nube?.vigilar(db); // sin esperar: sube lo pendiente cuando hay conexión y vigila los cambios
    // Detecta el cambio de fecha (medianoche) mientras la app está abierta.
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _revisarCambioDeDia());
  }

  @override
  void dispose() {
    theme.removeListener(notifyListeners);
    nube?.detener();
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Cada cambio en los datos (alta, edición o borrado) avisa a la nube para subirlo poco después.
  @override
  void notifyListeners() {
    super.notifyListeners();
    nube?.alCambiarDatos();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _revisarCambioDeDia();
    // Al salir de la app se sube una copia si algo cambió (solo con sesión y respaldo automático).
    if (state == AppLifecycleState.paused) nube?.respaldoAutomatico(db);
  }

  Future<void> _revisarCambioDeDia() async {
    if (LimaTime.hoy() != _diaCargado) await refrescar();
  }

  void _evaluarCumple() {
    final u = usuario;
    mostrarCumple = u != null && LimaTime.esCumpleanios(u.fechaNacimiento);
  }

  /// Recarga turno y resumen de hoy desde la base de datos.
  Future<void> refrescar() async {
    revision++;
    _diaCargado = LimaTime.hoy();
    turnoHoy = await db.turnoDeHoy();
    resumenHoy = turnoHoy == null ? null : await db.resumenTurno(turnoHoy!);
    notifyListeners();
  }

  /// ¿Se puede registrar ahora? (hay turno de hoy y sigue abierto)
  bool get puedeRegistrar => turnoHoy != null && turnoHoy!.abierto;

  // ── Usuario ──

  /// Registro de la primera apertura: guarda el usuario y aplica el tema según el sexo.
  Future<void> registrar(Usuario u) async {
    await db.guardarUsuario(u);
    usuario = u;
    await theme.elegir(temaSugerido(u.sexo));
    await refrescar();
    _evaluarCumple();
    notifyListeners();
  }

  /// Guarda cambios del perfil. Devuelve true si cambió el sexo (la UI pregunta por el tema).
  Future<bool> actualizarUsuario(Usuario u) async {
    final cambioSexo = usuario?.sexo != u.sexo;
    await db.guardarUsuario(u);
    usuario = u;
    _evaluarCumple(); // el cumpleaños siempre usa la fecha actualizada
    notifyListeners();
    return cambioSexo;
  }

  // ── Turno ──

  Future<void> aperturar() async {
    await db.aperturarHoy();
    await refrescar();
  }

  Future<void> cerrarTurno() async {
    if (turnoHoy == null) return;
    await db.cerrarTurno(turnoHoy!.id);
    await refrescar();
  }

  Future<void> reabrirTurno() async {
    if (turnoHoy == null) return;
    await db.reabrirTurno(turnoHoy!.id);
    await refrescar();
  }

  // ── Movimientos ──

  /// Sube cada vez que cambian datos de clientes/cuentas (las pantallas se recargan).
  int revision = 0;

  Future<void> cambioClientes() async {
    revision++;
    notifyListeners();
  }

  /// Último medio de pago usado (se recuerda mientras la app está abierta).
  String ultimoMedio = 'Efectivo';

  /// Registra la carrera y devuelve su id (para compartir el comprobante).
  Future<int> agregarCarrera(double monto, String medio,
      [int? clienteId, bool pagada = true, DetallesCarrera detalles = DetallesCarrera.vacio]) async {
    if (clienteId == null || pagada) ultimoMedio = medio;
    final id = await db.agregarCarrera(turnoHoy!.id, monto, medio, clienteId, pagada, detalles);
    revision++;
    await refrescar();
    return id;
  }

  Future<void> corregirCarrera(int id, double monto, String medio, [DetallesCarrera? detalles]) async {
    await db.corregirCarrera(id, monto, medio, detalles);
    await refrescar();
  }

  Future<void> eliminarCarrera(int id) async {
    await db.eliminarCarrera(id);
    revision++;
    await refrescar();
  }

  Future<void> agregarGasto(double monto, String cat, String? nota) async {
    await db.agregarGasto(turnoHoy!.id, monto, cat, nota);
    await refrescar();
  }

  Future<void> corregirGasto(int id, double monto, String cat, String? nota) async {
    await db.corregirGasto(id, monto, cat, nota);
    await refrescar();
  }

  Future<void> eliminarGasto(int id) async {
    await db.eliminarGasto(id);
    await refrescar();
  }

  // ── Respaldo ──

  Future<void> restaurar(String json) async {
    await db.importarJson(json);
    await recargarDatos();
  }

  /// Restaura desde la nube y recarga la app con esos datos.
  Future<MetaRespaldo> restaurarDeNube() async {
    final meta = await nube!.restaurar(db);
    await recargarDatos();
    return meta;
  }

  /// Vuelve a leer todo de la base (tras importar un respaldo).
  Future<void> recargarDatos() async {
    usuario = await db.obtenerUsuario();
    if (usuario != null && !theme.tieneTema) await theme.elegir(temaSugerido(usuario!.sexo));
    await _cargarFoto();
    await refrescar();
    _evaluarCumple();
    notifyListeners();
  }

  Future<void> borrarHistorial() async {
    await db.borrarHistorial();
    revision++;
    await refrescar();
  }

  /// Tema y foto de perfil: no están en SQLite pero también se respaldan y se sincronizan.
  Future<Map<String, Object?>> _extrasNube() async {
    final f = fotoPerfil;
    String? foto;
    try {
      if (f != null && await f.exists()) foto = base64.encode(await f.readAsBytes());
    } catch (_) {}
    return {
      if (theme.tieneTema) 'tema': theme.idColor,
      'modo_claro': theme.modoClaro,
      'fuente': theme.idFuente,
      if (foto != null) 'foto': foto,
    };
  }

  Future<void> _aplicarExtras(Map<String, dynamic> m) async {
    final t = m['tema'];
    if (t is String) await theme.elegir(t);
    final c = m['modo_claro'];
    if (c is bool) await theme.elegirModo(c);
    final fu = m['fuente'];
    if (fu is String) await theme.elegirFuente(fu);
    final f = m['foto'];
    if (f is String && f.isNotEmpty) {
      try {
        await guardarFoto(base64.decode(f));
      } catch (_) {}
    }
  }

  /// Borra todo de este teléfono. Con [borrarNube] también elimina la copia de la nube (si hay sesión);
  /// eso se hace primero: si falla (sin internet), no se borra nada y el error llega a quien llamó.
  Future<void> borrarTodo({bool borrarNube = false}) async {
    if (borrarNube && nube != null && nube!.conSesion) await nube!.borrarNube();
    await _borrarArchivoFoto();
    await db.borrarTodo();
    await theme.borrar();
    await seguridad.borrarTodo();
    try {
      await nube?.cerrarSesion(); // vuelve a la pantalla de inicio de sesión
    } catch (_) {}
    await nube?.borrarLocal();
    usuario = null;
    turnoHoy = null;
    resumenHoy = null;
    mostrarCumple = false;
    notifyListeners();
  }
}

/// Expone el [AppState] a todo el árbol de widgets.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// Paleta del tema activo (se redibuja al cambiar de tema).
RutaPalette paletaDe(BuildContext context) => AppScope.of(context).theme.paleta;
