import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tipo de bloqueo de la app.
enum Bloqueo { ninguno, patron, clave }

/// Por dónde se envía el código.
enum CanalCodigo { sms, whatsapp, correo }

/// Resultado de comprobar un código recibido por SMS.
enum ResultadoCodigo { correcto, incorrecto, vencido, bloqueado, sinCodigo }

/// Envía un SMS desde el chip del teléfono. En pruebas se reemplaza por uno falso.
typedef EnviadorSms = Future<void> Function(String numero, String texto);

/// Abre la app de correo con el mensaje listo para enviar a [correo] (sin servidores ni contraseñas).
typedef EnviadorCorreo = Future<void> Function(String correo, String asunto, String texto);

/// Abre WhatsApp con el mensaje listo en el chat contigo mismo ([numero] = +51XXXXXXXXX): solo hay que tocar Enviar.
typedef EnviadorWhatsapp = Future<void> Function(String numero, String texto);

/// El SMS se entregó al sistema pero Android no confirmó el envío a tiempo: el mensaje puede llegar igual.
class SmsSinConfirmacion extends SeguridadError {
  SmsSinConfirmacion(super.mensaje);
}

/// Excepción con un mensaje listo para mostrar al usuario.
class SeguridadError implements Exception {
  SeguridadError(this.mensaje);
  final String mensaje;
  @override
  String toString() => mensaje;
}

/// Envío real de SMS con Android (SmsManager) mediante un canal propio. Pide el permiso al enviar.
Future<void> enviarSmsAndroid(String numero, String texto) async {
  const canal = MethodChannel('rutacash/sms');
  try {
    await canal.invokeMethod('enviar', {'numero': numero, 'texto': texto});
  } on PlatformException catch (e) {
    switch (e.code) {
      case 'permiso':
        throw SeguridadError('Rutacash necesita permiso para enviar el SMS con el código. '
            'Si no aparece la ventana de permiso: Ajustes > Aplicaciones > Rutacash > menú ⋮ > '
            '"Permitir ajustes restringidos", y luego Permisos > SMS > Permitir.');
      case 'tiempo':
        throw SmsSinConfirmacion('Android no confirmó el envío del mensaje, pero puede llegar en unos minutos. '
            'Si en 1 o 2 minutos no llega, tu línea probablemente no tiene saldo o plan de SMS: usa WhatsApp o el correo.');
      case 'sin_sim':
        throw SeguridadError('No se detectó un chip (SIM) para enviar el mensaje de texto.');
      default:
        throw SeguridadError('No se pudo enviar el mensaje de texto (${e.message ?? e.code}). '
            'Los SMS usan el saldo de mensajes de tu línea, no los datos. También puedes recibir el código por correo.');
    }
  }
}

/// Abre WhatsApp (o WhatsApp Business) con el código escrito para enviártelo a ti mismo. Usa tus datos, no el saldo de SMS.
Future<void> abrirWhatsappAndroid(String numero, String texto) async {
  const canal = MethodChannel('rutacash/sms');
  try {
    await canal.invokeMethod('whatsapp', {'numero': numero.replaceAll('+', ''), 'texto': texto});
  } on PlatformException {
    throw SeguridadError('No se encontró WhatsApp en este teléfono. Usa el SMS o el correo.');
  }
}

/// Abre la app de correo del teléfono con el código escrito: solo hay que tocar "Enviar".
Future<void> abrirCorreoAndroid(String correo, String asunto, String texto) async {
  const canal = MethodChannel('rutacash/sms');
  try {
    await canal.invokeMethod('correo', {'correo': correo, 'asunto': asunto, 'texto': texto});
  } on PlatformException {
    throw SeguridadError('No se encontró una app de correo en este teléfono. Instala o abre Gmail e inicia sesión.');
  }
}

/// Seguridad de la app: número de teléfono verificado por SMS, bloqueo (patrón / contraseña),
/// huella y recuperación. Todo se guarda solo en el teléfono (preferencias privadas de la app).
/// Las claves y los códigos se guardan como hash con sal, nunca en texto.
class Seguridad extends ChangeNotifier {
  Seguridad(this._p, {EnviadorSms? enviador, EnviadorCorreo? enviadorCorreo, EnviadorWhatsapp? enviadorWhatsapp, DateTime Function()? reloj, LocalAuthentication? auth})
      : _enviar = enviador ?? enviarSmsAndroid,
        _enviarCorreo = enviadorCorreo ?? abrirCorreoAndroid,
        _enviarWhatsapp = enviadorWhatsapp ?? abrirWhatsappAndroid,
        _reloj = reloj ?? DateTime.now,
        _auth = auth;

  final SharedPreferences _p;
  final EnviadorSms _enviar;
  final EnviadorCorreo _enviarCorreo;
  final EnviadorWhatsapp _enviarWhatsapp;
  final DateTime Function() _reloj;
  LocalAuthentication? _auth;
  LocalAuthentication get _local => _auth ??= LocalAuthentication();

  /// Duración del código por SMS.
  static const vigenciaCodigo = Duration(minutes: 15);

  /// Intentos permitidos por código y por contraseña/patrón antes de pedir recuperación.
  static const maxIntentosCodigo = 5;
  static const maxFallos = 3;
  static const esperaReenvio = Duration(seconds: 60);

  static const _kTel = 'sec_telefono';
  static const _kCorreo = 'sec_correo';
  static const _kTipo = 'sec_tipo';
  static const _kSal = 'sec_sal';
  static const _kHash = 'sec_hash';
  static const _kHuella = 'sec_huella';
  static const _kFallos = 'sec_fallos';
  static const _kInicial = 'sec_inicial';
  static const _kCodHash = 'sec_cod_hash';
  static const _kCodSal = 'sec_cod_sal';
  static const _kCodExp = 'sec_cod_exp';
  static const _kCodNum = 'sec_cod_num';
  static const _kCodInt = 'sec_cod_int';
  static const _kCodEnv = 'sec_cod_env';

  // ───────────── Teléfono ─────────────

  /// Número verificado (formato +51XXXXXXXXX) o null.
  String? get telefono => _p.getString(_kTel);
  bool get tieneTelefono => telefono != null;

  /// "+51 9•• ••• 123" para mostrar sin revelar todo el número.
  String get telefonoOculto {
    final t = telefono;
    if (t == null) return '';
    return '${t.substring(0, 3)} ••• ••• ${t.substring(t.length - 3)}';
  }

  /// Convierte lo que escribe el usuario a +51XXXXXXXXX (Perú). Devuelve null si no es válido.
  static String? normalizarTelefono(String entrada) {
    var d = entrada.replaceAll(RegExp(r'[^0-9+]'), '');
    if (d.startsWith('+')) {
      d = d.substring(1);
    } else if (d.startsWith('00')) {
      d = d.substring(2);
    } else if (d.length == 9) {
      d = '51$d';
    }
    if (d.startsWith('51') && d.length == 11 && d[2] == '9') return '+$d';
    // Otros países: se aceptan números internacionales completos de 8 a 15 dígitos.
    if (!d.startsWith('51') && d.length >= 8 && d.length <= 15 && !d.startsWith('0')) return '+$d';
    return null;
  }

  // ───────────── Correo (opcional) ─────────────

  String? get correo => _p.getString(_kCorreo);
  bool get tieneCorreo => correo != null;

  /// "ju•••@gmail.com" para mostrar sin revelar todo el correo.
  String get correoOculto {
    final c = correo;
    if (c == null) return '';
    final i = c.indexOf('@');
    return '${c.substring(0, i < 2 ? i : 2)}•••${c.substring(i)}';
  }

  static bool validarCorreo(String c) => RegExp(r'^[\w.+\-]+@[\w\-]+(\.[\w\-]+)+$').hasMatch(c.trim());

  /// Guarda (o quita, si es null o vacío) el correo de recuperación.
  Future<void> guardarCorreo(String? c) async {
    final t = c?.trim() ?? '';
    if (t.isEmpty) {
      await _p.remove(_kCorreo);
    } else {
      if (!validarCorreo(t)) throw SeguridadError('Escribe un correo válido.');
      await _p.setString(_kCorreo, t.toLowerCase());
    }
    notifyListeners();
  }

  // ───────────── Código por SMS o correo (15 minutos) ─────────────

  DateTime? get codigoVenceEn {
    final ms = _p.getInt(_kCodExp);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  bool get hayCodigoVigente => _p.getString(_kCodHash) != null && codigoVenceEn != null && _reloj().isBefore(codigoVenceEn!);

  /// Segundos que faltan para poder pedir otro código (0 = ya se puede).
  int get segundosParaReenviar {
    final ms = _p.getInt(_kCodEnv);
    if (ms == null) return 0;
    final falta = esperaReenvio - _reloj().difference(DateTime.fromMillisecondsSinceEpoch(ms));
    return falta.isNegative ? 0 : falta.inSeconds + 1;
  }

  String _codigoAleatorio() => (Random.secure().nextInt(900000) + 100000).toString();

  /// Genera un código de 6 dígitos, lo guarda (con hash) por 15 minutos y lo envía por SMS a [destino]
  /// (o por WhatsApp / correo según [canal]). Devuelve un aviso si el envío no se pudo confirmar pero el código sigue activo.
  Future<String?> enviarCodigo(String destino, {CanalCodigo canal = CanalCodigo.sms}) async {
    final porCorreo = canal == CanalCodigo.correo;
    final String d;
    if (porCorreo) {
      d = destino.trim().toLowerCase();
      if (!validarCorreo(d)) throw SeguridadError('Escribe un correo válido.');
    } else {
      final n = normalizarTelefono(destino);
      if (n == null) throw SeguridadError('Escribe un número de celular válido (9 dígitos).');
      d = n;
    }
    if (segundosParaReenviar > 0 && _p.getString(_kCodNum) == d) {
      throw SeguridadError('Espera ${segundosParaReenviar}s para pedir otro código.');
    }
    final codigo = _codigoAleatorio();
    final sal = _salNueva();
    final antes = {for (final k in [_kCodHash, _kCodSal, _kCodExp, _kCodNum, _kCodInt, _kCodEnv]) k: _p.get(k)};
    await _p.setString(_kCodHash, _hash(codigo, sal));
    await _p.setString(_kCodSal, sal);
    await _p.setInt(_kCodExp, _reloj().add(vigenciaCodigo).millisecondsSinceEpoch);
    await _p.setString(_kCodNum, d);
    await _p.setInt(_kCodInt, 0);
    await _p.setInt(_kCodEnv, _reloj().millisecondsSinceEpoch);
    try {
      if (canal == CanalCodigo.whatsapp) {
        await _enviarWhatsapp(d, 'Rutacash: tu código de verificación es $codigo. Vence en 15 minutos. No lo compartas.');
      } else if (porCorreo) {
        await _enviarCorreo(d, 'Rutacash: código de verificación',
            'Tu código de verificación de Rutacash es $codigo. Vence en 15 minutos. No lo compartas con nadie.');
      } else {
        await _enviar(d, 'Rutacash: tu código de verificación es $codigo. Vence en 15 minutos. No lo compartas.');
      }
      return null;
    } on SmsSinConfirmacion catch (e) {
      return e.mensaje; // el código sigue activo: el SMS puede llegar igual
    } catch (_) {
      // Si no se pudo enviar, se vuelve al código anterior (si había).
      for (final e in antes.entries) {
        final v = e.value;
        if (v == null) {
          await _p.remove(e.key);
        } else if (v is String) {
          await _p.setString(e.key, v);
        } else if (v is int) {
          await _p.setInt(e.key, v);
        }
      }
      rethrow;
    }
  }

  /// Comprueba el código escrito. Si es correcto, el código se invalida (sirve una sola vez).
  Future<ResultadoCodigo> verificarCodigo(String escrito) async {
    final h = _p.getString(_kCodHash);
    final sal = _p.getString(_kCodSal);
    final exp = codigoVenceEn;
    if (h == null || sal == null || exp == null) return ResultadoCodigo.sinCodigo;
    if (!_reloj().isBefore(exp)) {
      await _borrarCodigo();
      return ResultadoCodigo.vencido;
    }
    final intentos = _p.getInt(_kCodInt) ?? 0;
    if (intentos >= maxIntentosCodigo) {
      await _borrarCodigo();
      return ResultadoCodigo.bloqueado;
    }
    if (_hash(escrito.trim(), sal) == h) {
      await _borrarCodigo();
      return ResultadoCodigo.correcto;
    }
    await _p.setInt(_kCodInt, intentos + 1);
    if (intentos + 1 >= maxIntentosCodigo) {
      await _borrarCodigo();
      return ResultadoCodigo.bloqueado;
    }
    return ResultadoCodigo.incorrecto;
  }

  int get intentosRestantesCodigo => maxIntentosCodigo - (_p.getInt(_kCodInt) ?? 0);

  /// Número al que se envió el último código (para guardarlo al verificarlo).
  String? get numeroPendiente => _p.getString(_kCodNum);

  Future<void> _borrarCodigo() async {
    for (final k in [_kCodHash, _kCodSal, _kCodExp, _kCodInt]) {
      await _p.remove(k);
    }
  }

  /// Guarda el número como verificado (llamar solo tras [ResultadoCodigo.correcto]).
  Future<void> guardarTelefono(String numero, {String? correo}) async {
    await _p.setString(_kTel, numero);
    if (correo != null && correo.trim().isNotEmpty && validarCorreo(correo)) await _p.setString(_kCorreo, correo.trim().toLowerCase());
    await _p.remove(_kCodNum);
    await _p.remove(_kCodEnv);
    notifyListeners();
  }

  // ───────────── Bloqueo: patrón o contraseña ─────────────

  Bloqueo get bloqueo {
    switch (_p.getString(_kTipo)) {
      case 'patron':
        return Bloqueo.patron;
      case 'clave':
        return Bloqueo.clave;
      default:
        return Bloqueo.ninguno;
    }
  }

  bool get tieneBloqueo => bloqueo != Bloqueo.ninguno;

  /// ¿Ya se mostró la pantalla inicial para elegir la protección?
  bool get inicialHecho => _p.getBool(_kInicial) ?? false;
  Future<void> marcarInicialHecho() async {
    await _p.setBool(_kInicial, true);
    notifyListeners();
  }

  static String? validarClave(String c) {
    if (c.length < 4) return 'Usa al menos 4 caracteres';
    if (c.length > 32) return 'Máximo 32 caracteres';
    return null;
  }

  static const minPuntosPatron = 4;

  String _secretoPatron(List<int> p) => 'p:${p.join('-')}';
  String _secretoClave(String c) => 'c:$c';

  Future<void> _guardarSecreto(Bloqueo tipo, String secreto) async {
    final sal = _salNueva();
    await _p.setString(_kSal, sal);
    await _p.setString(_kHash, _hash(secreto, sal));
    await _p.setString(_kTipo, tipo == Bloqueo.patron ? 'patron' : 'clave');
    await _p.setInt(_kFallos, 0);
    notifyListeners();
  }

  /// Pone o cambia la contraseña. Requiere un número verificado (para poder recuperarla).
  Future<void> establecerClave(String clave) async {
    final e = validarClave(clave);
    if (e != null) throw SeguridadError(e);
    _exigirTelefono();
    await _guardarSecreto(Bloqueo.clave, _secretoClave(clave));
  }

  /// Pone o cambia el patrón (lista de puntos 0..8 en el orden dibujado).
  Future<void> establecerPatron(List<int> puntos) async {
    if (puntos.length < minPuntosPatron) throw SeguridadError('Une al menos $minPuntosPatron puntos');
    _exigirTelefono();
    await _guardarSecreto(Bloqueo.patron, _secretoPatron(puntos));
  }

  void _exigirTelefono() {
    if (!tieneTelefono) throw SeguridadError('Primero verifica tu número de celular para poder recuperar el acceso.');
  }

  /// Quita el bloqueo (y la huella, que depende de él).
  Future<void> quitarBloqueo() async {
    for (final k in [_kTipo, _kHash, _kSal, _kHuella, _kFallos]) {
      await _p.remove(k);
    }
    notifyListeners();
  }

  int get fallos => _p.getInt(_kFallos) ?? 0;

  /// ¿Ya falló [maxFallos] veces? Entonces se ofrece recuperar con el código por SMS.
  bool get pideRecuperar => fallos >= maxFallos;

  Future<bool> _comprobar(String secreto) async {
    final h = _p.getString(_kHash), sal = _p.getString(_kSal);
    if (h == null || sal == null) return false;
    final ok = _hash(secreto, sal) == h;
    await _p.setInt(_kFallos, ok ? 0 : fallos + 1);
    return ok;
  }

  Future<bool> verificarClave(String clave) => bloqueo == Bloqueo.clave ? _comprobar(_secretoClave(clave)) : Future.value(false);
  Future<bool> verificarPatron(List<int> puntos) => bloqueo == Bloqueo.patron ? _comprobar(_secretoPatron(puntos)) : Future.value(false);

  /// Tras recuperar con el código por SMS se reinician los intentos fallidos.
  Future<void> reiniciarFallos() => _p.setInt(_kFallos, 0);

  // ───────────── Huella ─────────────

  bool get huellaActiva => tieneBloqueo && (_p.getBool(_kHuella) ?? false);

  /// ¿Este teléfono tiene huella (u otra biometría) registrada?
  Future<bool> huellaDisponible() async {
    try {
      if (!await _local.isDeviceSupported()) return false;
      return (await _local.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Pide la huella. Devuelve false si falla o se cancela.
  Future<bool> pedirHuella(String motivo) async {
    try {
      return await _local.authenticate(localizedReason: motivo, biometricOnly: true, persistAcrossBackgrounding: true);
    } catch (_) {
      return false;
    }
  }

  /// Activa o desactiva la huella. Solo se puede con patrón o contraseña activos.
  Future<void> usarHuella(bool activar) async {
    if (activar && !tieneBloqueo) {
      throw SeguridadError('Primero activa un patrón o una contraseña.');
    }
    await _p.setBool(_kHuella, activar);
    notifyListeners();
  }

  // ───────────── Utilidades ─────────────

  /// Borra toda la seguridad (al usar "Borrar todos mis datos").
  Future<void> borrarTodo() async {
    for (final k in _p.getKeys().where((k) => k.startsWith('sec_')).toList()) {
      await _p.remove(k);
    }
    notifyListeners();
  }

  String _salNueva() {
    final r = Random.secure();
    return base64Url.encode(List<int>.generate(16, (_) => r.nextInt(256)));
  }

  /// SHA-256 repetido con sal (frena los intentos de fuerza bruta si alguien copiara el archivo).
  static String _hash(String secreto, String sal) {
    List<int> h = utf8.encode('$sal|$secreto');
    for (var i = 0; i < 5000; i++) {
      h = sha256.convert([...h, ...utf8.encode(sal)]).bytes;
    }
    return base64Url.encode(h);
  }
}
