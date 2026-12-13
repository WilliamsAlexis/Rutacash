import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rutacash/database/app_database.dart';
import 'package:rutacash/models/models.dart';
import 'package:rutacash/nube/respaldo_nube.dart';
import 'package:rutacash/utils/lima_time.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _CuentaFalsa implements ServicioCuenta {
  CuentaNube? c;
  @override
  CuentaNube? get actual => c;
  @override
  Future<CuentaNube?> iniciarSesion() async => c = const CuentaNube(uid: 'u1', correo: 'yo@gmail.com', nombre: 'Yo');
  @override
  Future<void> cerrarSesion() async => c = null;
  String? correoElegido = 'yo@gmail.com';
  @override
  Future<String?> verificarCorreo() async => correoElegido;
}

class _RedFalsa implements EstadoRed {
  TipoRed tipo = TipoRed.wifi;
  @override
  Future<TipoRed> actual() async => tipo;
  @override
  Stream<TipoRed> get cambios => const Stream.empty();
}

class _AlmacenFalso implements AlmacenNube {
  final Map<String, MetaRespaldo> metas = {};
  final Map<String, List<String>> partes = {};
  int guardados = 0;
  @override
  Future<void> guardar(String uid, MetaRespaldo meta, List<String> p) async {
    partes[uid] = p;
    metas[uid] = meta;
    guardados++;
  }

  @override
  Future<MetaRespaldo?> leerMeta(String uid) async => metas[uid];
  @override
  Future<List<String>> leerPartes(String uid, int cuantas) async => (partes[uid] ?? []).take(cuantas).toList();
  @override
  Future<void> borrar(String uid) async {
    metas.remove(uid);
    partes.remove(uid);
  }
}

void main() {
  sqfliteFfiInit();
  late AppDatabase db;
  late RespaldoNube nube;
  late _AlmacenFalso almacen;
  late _CuentaFalsa cuenta;
  late DateTime ahora;

  // Cada base en su propio archivo: las bases en memoria con la misma ruta se comparten.
  final carpetas = <Directory>[];
  Future<AppDatabase> nuevaDb() async {
    final d = await Directory.systemTemp.createTemp('rutacash_nube');
    carpetas.add(d);
    return AppDatabase.abrir(factory: databaseFactoryFfi, path: '${d.path}/r.db');
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    ahora = DateTime(2025, 3, 14, 10, 0);
    LimaTime.setClockForTesting(() => DateTime.utc(2025, 3, 14, 15, 0));
    carpetas.clear();
    db = await nuevaDb();
    await db.guardarUsuario(Usuario(nombres: 'Will', apellidos: 'López', sexo: Sexo.masculino, fechaNacimiento: DateTime(1990, 1, 1)));
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 5, 'Yape');
    await db.agregarCarrera(t.id, 4, 'Efectivo');
    await db.crearCliente('Ñandú Pérez');
    almacen = _AlmacenFalso();
    cuenta = _CuentaFalsa();
    nube = RespaldoNube(prefs, cuenta, almacen, reloj: () => ahora, versionApp: '1.0', espera: const Duration(minutes: 5));
  });
  tearDown(() async {
    await db.cerrar();
    LimaTime.resetClock();
    for (final d in carpetas) {
      try {
        await d.delete(recursive: true);
      } catch (_) {}
    }
    carpetas.clear();
  });

  test('el códec comprime, parte en trozos y recupera el texto exacto (con tildes)', () {
    final texto = List.generate(60000, (i) => '{"n":$i,"nombre":"Ñandú Pérez ó","v":${i * 7919 % 10007}}').join(',');
    final partes = CodecRespaldo.codificar(texto);
    expect(partes.every((p) => p.length <= CodecRespaldo.tamanoParte), true);
    expect(CodecRespaldo.decodificar(partes), texto);
  });

  test('respaldar y restaurar en otro teléfono devuelve los mismos datos', () async {
    await nube.iniciarSesion();
    expect(await nube.respaldar(db), true);
    final meta = almacen.metas['u1']!;
    expect(meta.carreras, 2);
    expect(meta.clientes, 1);

    final otro = await nuevaDb();
    final m = await nube.restaurar(otro);
    expect(m.carreras, 2);
    expect((await otro.obtenerUsuario())!.nombres, 'Will');
    expect((await otro.clientes()).single.cliente.nombre, 'Ñandú Pérez');
    expect((await otro.resumenTurno((await otro.turnoDeHoy())!)).ingresos, 9);
    await otro.cerrar();
  });

  test('un respaldo dañado o incompleto no se importa', () async {
    await nube.iniciarSesion();
    await nube.respaldar(db);
    final partes = almacen.partes['u1']!;
    partes[0] = partes[0].replaceRange(10, 14, 'XXXX');
    final otro = await nuevaDb();
    await expectLater(() => nube.restaurar(otro), throwsA(isA<NubeError>()));
    expect(await otro.obtenerUsuario(), isNull); // no se tocó nada
    await otro.cerrar();
  });

  test('sin sesión no se puede respaldar ni restaurar', () async {
    await expectLater(() => nube.respaldar(db), throwsA(isA<NubeError>()));
    await expectLater(() => nube.restaurar(db), throwsA(isA<NubeError>()));
  });

  test('el respaldo automático espera a que se decida qué hacer con la nube y no sube bases vacías', () async {
    await nube.iniciarSesion();
    await nube.respaldoAutomatico(db);
    expect(almacen.guardados, 0); // aún sin resolver: no pisa un posible respaldo existente
    await nube.marcarResuelto();
    final vacia = await nuevaDb();
    await nube.respaldoAutomatico(vacia); // sin usuario registrado = base vacía
    expect(almacen.guardados, 0);
    await vacia.cerrar();
    await nube.respaldoAutomatico(db);
    expect(almacen.guardados, 1);
  });

  test('automático: no repite si nada cambió ni antes de 5 minutos, y sube cuando hay cambios', () async {
    await nube.iniciarSesion();
    await nube.marcarResuelto();
    await nube.respaldoAutomatico(db);
    expect(almacen.guardados, 1);
    ahora = ahora.add(const Duration(minutes: 10));
    await nube.respaldoAutomatico(db); // nada cambió
    expect(almacen.guardados, 1);
    await db.crearCliente('Nuevo');
    await nube.respaldoAutomatico(db); // cambió pero... ya pasaron 10 min
    expect(almacen.guardados, 2);
    await db.crearCliente('Otro');
    ahora = ahora.add(const Duration(minutes: 1));
    await nube.respaldoAutomatico(db); // cambió pero hace solo 1 min
    expect(almacen.guardados, 2);
    await nube.definirPolitica(PoliticaRed.manual);
    ahora = ahora.add(const Duration(hours: 1));
    await nube.respaldoAutomatico(db); // desactivado
    expect(almacen.guardados, 2);
  });

  test('borrar de la nube y cerrar sesión', () async {
    await nube.iniciarSesion();
    await nube.respaldar(db);
    await nube.borrarNube();
    expect(almacen.metas, isEmpty);
    await nube.marcarResuelto();
    await nube.cerrarSesion();
    expect(nube.conSesion, false);
    expect(nube.resuelto, false);
  });

  test('recuperación: Google confirma si la cuenta elegida es la registrada', () async {
    expect(await nube.verificarCuenta('Yo@Gmail.com'), true);
    cuenta.correoElegido = 'otra@gmail.com';
    expect(await nube.verificarCuenta('yo@gmail.com'), false);
    cuenta.correoElegido = null; // canceló
    expect(await nube.verificarCuenta('yo@gmail.com'), isNull);
  });

  group('sincronización', () {
    late _RedFalsa red;
    late RespaldoNube n;
    setUp(() async {
      red = _RedFalsa();
      n = RespaldoNube(await SharedPreferences.getInstance(), cuenta, almacen, reloj: () => ahora, red: red, espera: const Duration(seconds: 30));
      await n.iniciarSesion();
      await n.marcarResuelto();
    });

    test('sin conexión queda pendiente y al volver la señal se sube lo que faltaba', () async {
      await n.respaldoAutomatico(db);
      expect(almacen.guardados, 1);
      expect(n.pendiente, false);
      red.tipo = TipoRed.ninguna;
      await db.crearCliente('Trabajé sin internet');
      ahora = ahora.add(const Duration(minutes: 1));
      await n.respaldoAutomatico(db);
      expect(almacen.guardados, 1); // no se subió
      expect(n.pendiente, true); // y se avisa
      await expectLater(() => n.sincronizarAhora(db), throwsA(isA<NubeError>())); // el botón también avisa que no hay conexión
      red.tipo = TipoRed.wifi;
      await n.respaldoAutomatico(db);
      expect(almacen.guardados, 2);
      expect(n.pendiente, false);
    });

    test('solo Wi-Fi: con datos móviles queda pendiente, pero el botón Sincronizar sí sube', () async {
      await n.definirPolitica(PoliticaRed.wifi);
      await n.respaldoAutomatico(db);
      expect(almacen.guardados, 1);
      red.tipo = TipoRed.datos;
      await db.crearCliente('Con datos móviles');
      ahora = ahora.add(const Duration(minutes: 1));
      await n.respaldoAutomatico(db);
      expect(almacen.guardados, 1);
      expect(n.pendiente, true);
      expect(await n.sincronizarAhora(db), true); // manual: se permite con datos
      expect(almacen.guardados, 2);
      expect(n.pendiente, false);
      expect(await n.sincronizarAhora(db), false); // ya estaba todo al día
    });

    test('solo manual: nunca sube solo, y wifi/datos permiten ambos según el ajuste', () async {
      await n.definirPolitica(PoliticaRed.manual);
      expect(n.politicaRed, PoliticaRed.manual);
      await n.respaldoAutomatico(db);
      expect(almacen.guardados, 0);
      expect(n.pendiente, true);
      await n.definirPolitica(PoliticaRed.todo);
      red.tipo = TipoRed.datos;
      await n.respaldoAutomatico(db);
      expect(almacen.guardados, 1);
    });

    test('editar y borrar también se sincronizan', () async {
      await n.respaldoAutomatico(db);
      final antes = almacen.metas['u1']!;
      final c = (await db.clientes()).first.cliente;
      await db.eliminarCliente(c.id);
      ahora = ahora.add(const Duration(minutes: 1));
      await n.respaldoAutomatico(db);
      expect(almacen.guardados, 2);
      expect(almacen.metas['u1']!.clientes, antes.clientes - 1);
    });

    test('modo local: se puede elegir y se quita al iniciar sesión', () async {
      await n.cerrarSesion();
      await n.entrarModoLocal();
      expect(n.modoLocal, true);
      await n.iniciarSesion();
      await n.marcarResuelto();
      expect(n.modoLocal, false);
    });
  });

  test('el tema y la foto viajan en el respaldo y se aplican al restaurar; cambiarlos también cuenta como cambio', () async {
    var tema = 'cian';
    nube.extras = () async => {'tema': tema, 'modo_claro': true, 'foto': 'QUJD'};
    Map<String, dynamic>? aplicado;
    nube.aplicarExtras = (m) async => aplicado = m;
    await nube.iniciarSesion();
    await nube.marcarResuelto();
    await nube.respaldoAutomatico(db);
    expect(almacen.guardados, 1);
    tema = 'rojo'; // solo cambió el tema
    ahora = ahora.add(const Duration(minutes: 10));
    await nube.respaldoAutomatico(db);
    expect(almacen.guardados, 2);
    final otra = await nuevaDb();
    await nube.restaurar(otra);
    expect(aplicado, {'tema': 'rojo', 'modo_claro': true, 'foto': 'QUJD'});
    await otra.cerrar();
  });

}
