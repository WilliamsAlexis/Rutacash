import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../utils/lima_time.dart';

/// Cuenta con la que se inicia sesión (Google).
class CuentaNube {
  const CuentaNube({required this.uid, required this.correo, this.nombre});
  final String uid;
  final String correo;
  final String? nombre;
}

/// Inicio de sesión. En la app es Google + Firebase Auth; en pruebas se reemplaza por uno falso.
abstract class ServicioCuenta {
  CuentaNube? get actual;
  Future<CuentaNube?> iniciarSesion(); // null si el usuario cancela
  Future<void> cerrarSesion();

  /// Pide a Google que el usuario elija su cuenta y devuelve su correo verificado, SIN cambiar la sesión. null si cancela.
  Future<String?> verificarCorreo();
}

/// Tipo de conexión del teléfono.
enum TipoRed { ninguna, wifi, datos }

/// Con qué conexión se sincroniza sola la información.
enum PoliticaRed {
  todo('Wi-Fi y datos móviles'),
  wifi('Solo con Wi-Fi'),
  manual('Solo cuando yo toque Sincronizar');

  const PoliticaRed(this.etiqueta);
  final String etiqueta;
}

/// Estado de la conexión. En la app usa connectivity_plus; en pruebas se reemplaza por uno falso.
abstract class EstadoRed {
  Future<TipoRed> actual();
  Stream<TipoRed> get cambios;
}

/// Datos que acompañan a un respaldo en la nube.
class MetaRespaldo {
  const MetaRespaldo({
    required this.fecha,
    required this.hash,
    required this.partes,
    required this.carreras,
    required this.clientes,
    required this.gastos,
    required this.turnos,
    required this.version,
  });
  final DateTime fecha;
  final String hash; // SHA-256 del JSON original: comprueba que se restaura completo
  final int partes;
  final int carreras, clientes, gastos, turnos;
  final String version;

  Map<String, Object?> toMap() => {
        'fecha': fecha.millisecondsSinceEpoch,
        'hash': hash,
        'partes': partes,
        'carreras': carreras,
        'clientes': clientes,
        'gastos': gastos,
        'turnos': turnos,
        'version': version,
      };

  factory MetaRespaldo.fromMap(Map<String, Object?> m) => MetaRespaldo(
        fecha: DateTime.fromMillisecondsSinceEpoch((m['fecha'] as num).toInt()),
        hash: m['hash'] as String,
        partes: (m['partes'] as num).toInt(),
        carreras: (m['carreras'] as num?)?.toInt() ?? 0,
        clientes: (m['clientes'] as num?)?.toInt() ?? 0,
        gastos: (m['gastos'] as num?)?.toInt() ?? 0,
        turnos: (m['turnos'] as num?)?.toInt() ?? 0,
        version: (m['version'] as String?) ?? '',
      );
}

/// Dónde se guarda el respaldo (Firestore en la app; en pruebas, memoria).
abstract class AlmacenNube {
  /// Guarda las partes y por último los datos (así un respaldo a medias nunca se considera válido).
  Future<void> guardar(String uid, MetaRespaldo meta, List<String> partes);
  Future<MetaRespaldo?> leerMeta(String uid);
  Future<List<String>> leerPartes(String uid, int cuantas);
  Future<void> borrar(String uid);
}

/// Error con mensaje listo para mostrar.
class NubeError implements Exception {
  NubeError(this.mensaje);
  final String mensaje;
  @override
  String toString() => mensaje;
}

/// Comprime el respaldo (gzip) y lo parte en trozos de texto que caben en un documento de Firestore (< 1 MiB).
class CodecRespaldo {
  static const tamanoParte = 400000; // caracteres base64 (ASCII = 1 byte cada uno)

  static List<String> codificar(String json) {
    final b64 = base64.encode(gzip.encode(utf8.encode(json)));
    return [for (var i = 0; i < b64.length; i += tamanoParte) b64.substring(i, i + tamanoParte > b64.length ? b64.length : i + tamanoParte)];
  }

  static String decodificar(List<String> partes) => utf8.decode(gzip.decode(base64.decode(partes.join())));

  static String hashDe(String json) => sha256.convert(utf8.encode(json)).toString();
}

/// Respaldo en la nube: iniciar sesión, respaldar (manual o automático), restaurar y borrar.
/// La base SQLite del teléfono sigue siendo la principal; la nube es solo una copia de seguridad.
class RespaldoNube extends ChangeNotifier {
  RespaldoNube(this._prefs, this._cuenta, this._almacen,
      {DateTime Function()? reloj, this.versionApp = '', EstadoRed? red, this.espera = const Duration(seconds: 30), this.retardoCambio = const Duration(seconds: 3)})
      : _reloj = reloj ?? DateTime.now,
        _red = red;

  final SharedPreferences _prefs;
  final ServicioCuenta _cuenta;
  final AlmacenNube _almacen;
  final DateTime Function() _reloj;
  final String versionApp;
  final EstadoRed? _red;

  /// Datos fuera de SQLite que también se respaldan (tema, foto de perfil). Los pone la app.
  Future<Map<String, Object?>> Function()? extras;

  /// Aplica esos datos al restaurar.
  Future<void> Function(Map<String, dynamic>)? aplicarExtras;

  Future<String> _exportar(AppDatabase db) async => db.exportarJson(extras: await extras?.call());

  /// Mínimo entre dos subidas automáticas.
  final Duration espera;

  /// Tiempo que se espera tras un cambio antes de subirlo (junta varios cambios seguidos en una sola subida).
  final Duration retardoCambio;

  static const _kAuto = 'nube_auto';
  static const _kUltimo = 'nube_ultimo';
  static const _kHash = 'nube_hash';
  static const _kResuelto = 'nube_resuelto';
  static const _kUid = 'nube_uid';
  static const _kRed = 'nube_red';
  static const _kLocal = 'nube_local';
  static const _kPendiente = 'nube_pendiente';

  CuentaNube? get cuenta => _cuenta.actual;
  bool get conSesion => cuenta != null;
  /// Con qué conexión se sincroniza sola (Wi-Fi y datos, solo Wi-Fi, o solo a mano).
  PoliticaRed get politicaRed {
    if (!(_prefs.getBool(_kAuto) ?? true)) return PoliticaRed.manual; // ajuste de versiones anteriores
    final n = _prefs.getString(_kRed);
    return PoliticaRed.values.firstWhere((e) => e.name == n, orElse: () => PoliticaRed.todo);
  }

  Future<void> definirPolitica(PoliticaRed p) async {
    await _prefs.setString(_kRed, p.name);
    await _prefs.setBool(_kAuto, p != PoliticaRed.manual);
    notifyListeners();
    final db = _db;
    if (db != null && p != PoliticaRed.manual) unawaited(respaldoAutomatico(db));
  }

  /// "Modo local": el usuario eligió usar la app sin iniciar sesión (sin respaldo en la nube).
  bool get modoLocal => _prefs.getBool(_kLocal) ?? false;

  Future<void> entrarModoLocal() async {
    await _prefs.setBool(_kLocal, true);
    notifyListeners();
  }

  /// ¿Hay cambios en este teléfono que todavía no están en la nube?
  bool get pendiente => _prefs.getBool(_kPendiente) ?? false;

  Future<void> _fijarPendiente(bool v) async {
    if (pendiente == v) return;
    await _prefs.setBool(_kPendiente, v);
    notifyListeners();
  }

  /// Última conexión conocida (para avisar "sin conexión").
  TipoRed ultimaRed = TipoRed.wifi;
  DateTime? get ultimoRespaldo {
    final ms = _prefs.getInt(_kUltimo);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// ¿Ya se decidió qué hacer con el respaldo que pudiera existir en la nube (restaurarlo o sobrescribirlo)?
  /// Hasta entonces el respaldo automático no sube nada, para no pisar una copia buena con un teléfono nuevo.
  bool get resuelto => (_prefs.getBool(_kResuelto) ?? false) && _prefs.getString(_kUid) == cuenta?.uid;

  bool ocupado = false;
  String? ultimoError;

  Future<TipoRed> _redAhora() async {
    final r = _red;
    if (r == null) return TipoRed.wifi;
    try {
      return ultimaRed = await r.actual();
    } catch (_) {
      return ultimaRed;
    }
  }

  /// ¿La conexión de ahora permite subir solo, según el ajuste elegido?
  Future<bool> _redPermite() async {
    final t = await _redAhora();
    return switch (politicaRed) {
      PoliticaRed.manual => false,
      PoliticaRed.wifi => t == TipoRed.wifi,
      PoliticaRed.todo => t != TipoRed.ninguna,
    };
  }

  /// Inicia sesión con Google. Devuelve el respaldo que ya exista en la nube para esa cuenta (o null).
  Future<MetaRespaldo?> iniciarSesion() async {
    _ocupar();
    try {
      final c = await _cuenta.iniciarSesion();
      if (c == null) return null;
      return await _conTiempo(_almacen.leerMeta(c.uid));
    } on NubeError {
      rethrow;
    } catch (e) {
      throw NubeError(_explicar(e));
    } finally {
      _liberar();
    }
  }

  /// Recuperación de acceso: Google confirma que quien está en el teléfono es dueño de la cuenta [esperado].
  /// Devuelve true si es la misma cuenta, false si eligió otra, null si canceló.
  Future<bool?> verificarCuenta(String esperado) async {
    try {
      final c = await _cuenta.verificarCorreo();
      if (c == null) return null;
      return c.trim().toLowerCase() == esperado.trim().toLowerCase();
    } on NubeError {
      rethrow;
    } catch (e) {
      throw NubeError(_explicar(e));
    }
  }

  Future<void> cerrarSesion() async {
    await _cuenta.cerrarSesion();
    await _prefs.remove(_kResuelto);
    await _prefs.remove(_kUid);
    await _prefs.remove(_kLocal);
    await _prefs.remove(_kPendiente);
    notifyListeners();
  }

  /// Marca como resuelta la decisión sobre el respaldo existente (tras restaurar o elegir sobrescribir).
  Future<void> marcarResuelto() async {
    await _prefs.setBool(_kResuelto, true);
    await _prefs.setString(_kUid, cuenta?.uid ?? '');
    await _prefs.remove(_kLocal); // con sesión ya no se está en modo local
    notifyListeners();
  }

  Future<MetaRespaldo?> metaRemota() async {
    final c = _exigirCuenta();
    try {
      return await _conTiempo(_almacen.leerMeta(c.uid));
    } catch (e) {
      throw NubeError(_explicar(e));
    }
  }

  /// Sube una copia completa. Con [forzar] false no sube si nada cambió desde el último respaldo.
  /// Devuelve true si subió.
  Future<bool> respaldar(AppDatabase db, {bool forzar = true}) async {
    final c = _exigirCuenta();
    if (ocupado) return false;
    _ocupar();
    try {
      final json = await _exportar(db);
      final hash = CodecRespaldo.hashDe(_sinFecha(json));
      if (!forzar && hash == _prefs.getString(_kHash)) return false;
      final datos = jsonDecode(json) as Map<String, dynamic>;
      int n(String k) => (datos[k] as List?)?.length ?? 0;
      final partes = CodecRespaldo.codificar(json);
      final meta = MetaRespaldo(
        fecha: _reloj(),
        hash: CodecRespaldo.hashDe(json),
        partes: partes.length,
        carreras: n('carreras'),
        clientes: n('clientes'),
        gastos: n('gastos'),
        turnos: n('turnos'),
        version: versionApp,
      );
      await _conTiempo(_almacen.guardar(c.uid, meta, partes), const Duration(seconds: 60));
      await _prefs.setInt(_kUltimo, meta.fecha.millisecondsSinceEpoch);
      await _prefs.setString(_kHash, hash);
      await _prefs.setBool(_kPendiente, false);
      ultimoError = null;
      return true;
    } catch (e) {
      ultimoError = e is NubeError ? e.mensaje : _explicar(e);
      throw NubeError(ultimoError!);
    } finally {
      _liberar();
    }
  }

  // ── Sincronización automática ──

  AppDatabase? _db;
  StreamSubscription<TipoRed>? _subRed;
  Timer? _timerCambio;
  Timer? _timerReintento;
  Timer? _timerRevision;

  /// Empieza a vigilar la conexión y los cambios: sube sola la información cuando corresponde.
  Future<void> vigilar(AppDatabase db) async {
    _db = db;
    await _subRed?.cancel();
    _subRed = _red?.cambios.listen((t) {
      ultimaRed = t;
      notifyListeners();
      if (t != TipoRed.ninguna) unawaited(respaldoAutomatico(db)); // al detectar señal se sube lo pendiente
    });
    // Red de seguridad: si algún cambio no avisó, se revisa cada pocos minutos.
    _timerRevision?.cancel();
    _timerRevision = Timer.periodic(const Duration(minutes: 3), (_) => unawaited(respaldoAutomatico(db)));
    await _redAhora();
    await respaldoAutomatico(db);
  }

  void detener() {
    _timerCambio?.cancel();
    _timerReintento?.cancel();
    _timerRevision?.cancel();
    _subRed?.cancel();
    _db = null;
  }

  /// Aviso de que los datos pueden haber cambiado (alta, edición o borrado): se sube poco después.
  void alCambiarDatos() {
    final db = _db;
    if (db == null || !conSesion) return;
    _timerCambio?.cancel();
    _timerCambio = Timer(retardoCambio, () => unawaited(respaldoAutomatico(db)));
  }

  /// Revisa si hay cambios sin subir y, si el ajuste y la conexión lo permiten, los sube.
  /// Solo con sesión y ya resuelto. Nunca sube una base vacía (por ejemplo, justo después de "Borrar todos mis datos").
  Future<void> respaldoAutomatico(AppDatabase db) async {
    if (!conSesion || !resuelto || ocupado) return;
    if (await db.obtenerUsuario() == null) return;
    final hash = CodecRespaldo.hashDe(_sinFecha(await _exportar(db)));
    final hayCambios = hash != _prefs.getString(_kHash);
    await _fijarPendiente(hayCambios);
    if (!hayCambios) return;
    if (!await _redPermite()) return; // sin conexión o ajuste: queda pendiente y se avisa
    final ult = ultimoRespaldo;
    if (ult != null && _reloj().difference(ult) < espera) {
      _reintentarEn(db, espera - _reloj().difference(ult) + const Duration(seconds: 1));
      return;
    }
    try {
      await respaldar(db, forzar: false);
    } catch (_) {
      // Sin internet u otro problema: queda pendiente y se reintenta. El error queda en [ultimoError].
      _reintentarEn(db, const Duration(minutes: 2));
    }
  }

  void _reintentarEn(AppDatabase db, Duration d) {
    if (_db == null) return; // solo mientras se vigila (en la app); en pruebas no hay temporizadores
    _timerReintento?.cancel();
    _timerReintento = Timer(d, () => unawaited(respaldoAutomatico(db)));
  }

  /// Botón "Sincronizar": sube ahora lo pendiente, con la conexión que haya (aunque el ajuste sea solo Wi-Fi o manual).
  /// Devuelve true si subió algo, false si ya estaba todo al día.
  Future<bool> sincronizarAhora(AppDatabase db) async {
    _exigirCuenta();
    if (ocupado) throw NubeError('Ya se está sincronizando. Espera un momento.');
    if (await _redAhora() == TipoRed.ninguna) {
      throw NubeError('Sin conexión a internet. Tus cambios se subirán solos cuando haya señal.');
    }
    final subio = await respaldar(db, forzar: false);
    await _fijarPendiente(false);
    return subio;
  }

  /// Descarga el respaldo y reemplaza los datos de este teléfono. Valida el contenido antes de importarlo.
  Future<MetaRespaldo> restaurar(AppDatabase db) async {
    final c = _exigirCuenta();
    _ocupar();
    try {
      final meta = await _conTiempo(_almacen.leerMeta(c.uid));
      if (meta == null) throw NubeError('No hay ningún respaldo en tu cuenta de Google.');
      final partes = await _conTiempo(_almacen.leerPartes(c.uid, meta.partes), const Duration(seconds: 60));
      if (partes.length != meta.partes) throw NubeError('El respaldo en la nube está incompleto. Vuelve a respaldar desde el otro dispositivo.');
      final String json;
      try {
        json = CodecRespaldo.decodificar(partes);
      } catch (_) {
        throw NubeError('El respaldo en la nube está dañado.');
      }
      if (CodecRespaldo.hashDe(json) != meta.hash) throw NubeError('El respaldo en la nube no pasó la verificación de integridad.');
      await db.importarJson(json);
      final ex = (jsonDecode(json) as Map<String, dynamic>)['extras'];
      if (ex is Map<String, dynamic>) await aplicarExtras?.call(ex);
      await _prefs.setString(_kHash, CodecRespaldo.hashDe(_sinFecha(json)));
      await _prefs.setInt(_kUltimo, meta.fecha.millisecondsSinceEpoch);
      ultimoError = null;
      return meta;
    } on NubeError {
      rethrow;
    } catch (e) {
      throw NubeError(_explicar(e));
    } finally {
      _liberar();
    }
  }

  /// Borra el respaldo de la nube (no toca los datos del teléfono).
  Future<void> borrarNube() async {
    final c = _exigirCuenta();
    _ocupar();
    try {
      await _conTiempo(_almacen.borrar(c.uid));
      await _prefs.remove(_kUltimo);
      await _prefs.remove(_kHash);
    } catch (e) {
      throw NubeError(_explicar(e));
    } finally {
      _liberar();
    }
  }

  /// Borra los datos locales de la nube (al usar "Borrar todos mis datos"). No toca la nube.
  Future<void> borrarLocal() async {
    for (final k in [_kAuto, _kUltimo, _kHash, _kResuelto, _kUid, _kRed, _kLocal, _kPendiente]) {
      await _prefs.remove(k);
    }
    notifyListeners();
  }

  // ── utilidades ──

  /// El respaldo incluye la hora de exportación: se quita para comparar solo el contenido.
  String _sinFecha(String json) => json.replaceFirst(RegExp(r'"exportado":\s*"[^"]*",?'), '');

  CuentaNube _exigirCuenta() {
    final c = cuenta;
    if (c == null) throw NubeError('Primero inicia sesión con Google.');
    return c;
  }

  Future<T> _conTiempo<T>(Future<T> f, [Duration limite = const Duration(seconds: 25)]) =>
      f.timeout(limite, onTimeout: () => throw NubeError('No hay conexión a internet (o es muy lenta). Inténtalo de nuevo.'));

  void _ocupar() {
    ocupado = true;
    notifyListeners();
  }

  void _liberar() {
    ocupado = false;
    notifyListeners();
  }

  String _explicar(Object e) {
    final t = e.toString();
    if (t.contains('permission-denied') || t.contains('PERMISSION_DENIED')) {
      return 'Firestore rechazó la operación: faltan las reglas de seguridad. Pega las reglas de firestore.rules en Firebase > Firestore > Reglas y publícalas.';
    }
    if (t.contains('unavailable') || t.contains('network') || t.contains('SocketException')) {
      return 'No hay conexión a internet. Inténtalo de nuevo cuando tengas señal.';
    }
    return t.replaceFirst('Exception: ', '');
  }

  String describir(MetaRespaldo m) =>
      '${m.carreras} carreras · ${m.clientes} clientes · ${m.turnos} días  (${LimaTime.diaDe(m.fecha)})';
}
