import 'package:flutter_test/flutter_test.dart';
import 'package:rutacash/seguridad/seguridad.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Seguridad sec;
  late DateTime ahora;
  late List<({String numero, String texto})> enviados;
  var fallarEnvio = false;
  var sinConfirmar = false;
  late List<({String correo, String texto})> correos;
  late List<({String numero, String texto})> whatsapps;

  Future<void> iniciar() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    ahora = DateTime(2025, 3, 14, 10, 0);
    enviados = [];
    fallarEnvio = false;
    sinConfirmar = false;
    correos = [];
    whatsapps = [];
    sec = Seguridad(prefs,
        reloj: () => ahora,
        enviador: (n, t) async {
          if (fallarEnvio) throw SeguridadError('sin señal');
          enviados.add((numero: n, texto: t));
          if (sinConfirmar) throw SmsSinConfirmacion('sin confirmación');
        },
        enviadorCorreo: (c, a, t) async => correos.add((correo: c, texto: t)),
        enviadorWhatsapp: (n, t) async => whatsapps.add((numero: n, texto: t)));
  }

  String codigoEnviado() => RegExp(r'\d{6}').firstMatch(enviados.last.texto)!.group(0)!;

  setUp(iniciar);

  test('normaliza números de celular', () {
    expect(Seguridad.normalizarTelefono('987 654 321'), '+51987654321');
    expect(Seguridad.normalizarTelefono('+51 987-654-321'), '+51987654321');
    expect(Seguridad.normalizarTelefono('51987654321'), '+51987654321');
    expect(Seguridad.normalizarTelefono('12345'), isNull);
    expect(Seguridad.normalizarTelefono('887654321'), isNull); // en Perú los celulares empiezan con 9
  });

  test('el código llega por SMS y sirve una sola vez', () async {
    await sec.enviarCodigo('987654321');
    expect(enviados.single.numero, '+51987654321');
    final c = codigoEnviado();
    expect(c.length, 6);
    expect(await sec.verificarCodigo('000000' == c ? '111111' : '000000'), ResultadoCodigo.incorrecto);
    expect(await sec.verificarCodigo(c), ResultadoCodigo.correcto);
    expect(await sec.verificarCodigo(c), ResultadoCodigo.sinCodigo);
  });

  test('el código dura 15 minutos', () async {
    await sec.enviarCodigo('987654321');
    final c = codigoEnviado();
    ahora = ahora.add(const Duration(minutes: 14, seconds: 59));
    expect(sec.hayCodigoVigente, true);
    ahora = ahora.add(const Duration(seconds: 2));
    expect(sec.hayCodigoVigente, false);
    expect(await sec.verificarCodigo(c), ResultadoCodigo.vencido);
  });

  test('tras 5 intentos fallidos el código se bloquea', () async {
    await sec.enviarCodigo('987654321');
    final c = codigoEnviado();
    final malo = c == '123456' ? '654321' : '123456';
    for (var i = 0; i < 4; i++) {
      expect(await sec.verificarCodigo(malo), ResultadoCodigo.incorrecto);
    }
    expect(await sec.verificarCodigo(malo), ResultadoCodigo.bloqueado);
    expect(await sec.verificarCodigo(c), ResultadoCodigo.sinCodigo);
  });

  test('reenvío: espera 60 s y el código nuevo reemplaza al anterior', () async {
    await sec.enviarCodigo('987654321');
    final viejo = codigoEnviado();
    await expectLater(() => sec.enviarCodigo('987654321'), throwsA(isA<SeguridadError>()));
    ahora = ahora.add(const Duration(seconds: 61));
    await sec.enviarCodigo('987654321');
    final nuevo = codigoEnviado();
    if (viejo != nuevo) expect(await sec.verificarCodigo(viejo), ResultadoCodigo.incorrecto);
    expect(await sec.verificarCodigo(nuevo), ResultadoCodigo.correcto);
  });

  test('por correo: el código llega al correo y también vale 15 minutos', () async {
    await sec.guardarCorreo('Juan.Perez@Gmail.com');
    expect(sec.correo, 'juan.perez@gmail.com');
    expect(sec.correoOculto, 'ju•••@gmail.com');
    await sec.enviarCodigo(sec.correo!, canal: CanalCodigo.correo);
    expect(correos.single.correo, 'juan.perez@gmail.com');
    expect(enviados, isEmpty);
    final c = RegExp(r'\d{6}').firstMatch(correos.single.texto)!.group(0)!;
    expect(await sec.verificarCodigo(c), ResultadoCodigo.correcto);
    await expectLater(() => sec.enviarCodigo('no-es-correo', canal: CanalCodigo.correo), throwsA(isA<SeguridadError>()));
    await expectLater(() => sec.guardarCorreo('mal@'), throwsA(isA<SeguridadError>()));
    await sec.guardarCorreo('');
    expect(sec.tieneCorreo, false);
  });

  test('por WhatsApp: el código se arma para el número y vale 15 minutos', () async {
    await sec.enviarCodigo('987654321', canal: CanalCodigo.whatsapp);
    expect(whatsapps.single.numero, '+51987654321');
    expect(enviados, isEmpty);
    final c = RegExp(r'\d{6}').firstMatch(whatsapps.single.texto)!.group(0)!;
    ahora = ahora.add(const Duration(minutes: 16));
    expect(await sec.verificarCodigo(c), ResultadoCodigo.vencido);
  });

  test('si Android no confirma el SMS, el código sigue activo y se puede usar', () async {
    sinConfirmar = true;
    final aviso = await sec.enviarCodigo('987654321');
    expect(aviso, isNotNull);
    expect(sec.hayCodigoVigente, true);
    expect(await sec.verificarCodigo(codigoEnviado()), ResultadoCodigo.correcto);
  });

  test('si el SMS falla se puede pedir el código por correo sin esperar', () async {
    sinConfirmar = true;
    await sec.enviarCodigo('987654321');
    await sec.enviarCodigo('yo@correo.com', canal: CanalCodigo.correo); // otro destino: sin espera de 60 s
    expect(correos, hasLength(1));
  });

  test('si el SMS no se puede enviar no queda ningún código', () async {
    fallarEnvio = true;
    await expectLater(() => sec.enviarCodigo('987654321'), throwsA(isA<SeguridadError>()));
    expect(sec.hayCodigoVigente, false);
    expect(sec.segundosParaReenviar, 0); // se puede reintentar de inmediato
  });

  test('contraseña: se guarda con hash, 3 fallos piden recuperar y el acierto reinicia', () async {
    await expectLater(() => sec.establecerClave('1234'), throwsA(isA<SeguridadError>())); // sin teléfono
    await sec.guardarTelefono('+51987654321');
    await sec.establecerClave('miClave');
    expect(sec.bloqueo, Bloqueo.clave);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().any((k) => prefs.get(k).toString().contains('miClave')), false);
    expect(await sec.verificarClave('mala'), false);
    expect(await sec.verificarClave('mala2'), false);
    expect(sec.pideRecuperar, false);
    expect(await sec.verificarClave('mala3'), false);
    expect(sec.pideRecuperar, true);
    expect(await sec.verificarClave('miClave'), true);
    expect(sec.fallos, 0);
  });

  test('patrón: cambiar de contraseña a patrón y viceversa', () async {
    await sec.guardarTelefono('+51987654321');
    await sec.establecerClave('abcd');
    await sec.establecerPatron([0, 1, 2, 5, 8]);
    expect(sec.bloqueo, Bloqueo.patron);
    expect(await sec.verificarClave('abcd'), false);
    expect(await sec.verificarPatron([0, 1, 2, 5]), false);
    expect(await sec.verificarPatron([0, 1, 2, 5, 8]), true);
    await expectLater(() => sec.establecerPatron([0, 1, 2]), throwsA(isA<SeguridadError>()));
    await sec.establecerClave('nueva');
    expect(sec.bloqueo, Bloqueo.clave);
    expect(await sec.verificarClave('nueva'), true);
  });

  test('la huella solo se activa con patrón o contraseña y se apaga al quitar el bloqueo', () async {
    await expectLater(() => sec.usarHuella(true), throwsA(isA<SeguridadError>()));
    await sec.guardarTelefono('+51987654321');
    await sec.establecerPatron([0, 3, 6, 7]);
    await sec.usarHuella(true);
    expect(sec.huellaActiva, true);
    await sec.quitarBloqueo();
    expect(sec.huellaActiva, false);
    expect(sec.bloqueo, Bloqueo.ninguno);
  });

  test('borrar todo elimina la seguridad', () async {
    await sec.guardarTelefono('+51987654321');
    await sec.establecerClave('abcd');
    await sec.borrarTodo();
    expect(sec.tieneTelefono, false);
    expect(sec.bloqueo, Bloqueo.ninguno);
  });
}
