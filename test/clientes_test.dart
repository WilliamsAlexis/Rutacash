import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rutacash/database/app_database.dart';
import 'package:rutacash/models/models.dart';
import 'package:rutacash/utils/lima_time.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Cuentas de clientes: adelantos, carreras a cuenta, deudas, respaldo y migración.
void main() {
  sqfliteFfiInit();
  late AppDatabase db;
  var ahoraUtc = DateTime.utc(2025, 3, 14, 15, 0);

  setUp(() async {
    ahoraUtc = DateTime.utc(2025, 3, 14, 15, 0);
    LimaTime.setClockForTesting(() => ahoraUtc);
    db = await AppDatabase.abrir(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
  });

  tearDown(() async {
    await db.cerrar();
    LimaTime.resetClock();
  });

  test('cobro parcial: carrera de S/4 con pago de S/2 deja S/2 cobrados y S/2 pendientes', () async {
    final id = await db.crearCliente('Ana');
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 4, 'Efectivo', id, false);
    final cobrado = await db.cobrarPendientes(id, 'Yape', monto: 2);
    expect(cobrado.total, 2);
    expect(cobrado.pendiente, 2);
    expect(cobrado.carreraIds.length, 1);
    var c = (await db.clientePorId(id))!;
    expect(c.pendiente, 2);
    expect(c.carreras, 1);
    var r = await db.resumenTurno(t);
    expect(r.ingresos, 2);
    expect(r.numCarreras, 0); // la parte cobrada no cuenta como carrera aparte; la carrera cuenta cuando se completa
    expect(r.porMedio['Yape']!.total, 2);
    // Paga lo que faltaba: queda una sola carrera de S/4 cobrada.
    await db.cobrarPendientes(id, 'Efectivo');
    c = (await db.clientePorId(id))!;
    expect(c.pendiente, 0);
    r = await db.resumenTurno(t);
    expect(r.ingresos, 4);
    expect(r.numCarreras, 1);
    expect(() => db.cobrarPendientes(id, 'Efectivo'), throwsA(isA<StateError>()));
  });

  test('limpiar carreras pagadas: salen de la cuenta, no de ingresos, y el saldo del adelanto no cambia', () async {
    final id = await db.crearCliente('Omar');
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 23, 'Efectivo', id, false); // pendiente
    await db.agregarPagoCliente(id, 100, 'Efectivo', null); // la cubre
    await db.agregarCarrera(t.id, 10, 'Efectivo', id, false); // sale del adelanto
    expect((await db.clientePorId(id))!.saldo, 67);
    expect(await db.limpiarPagadasCliente(id), 2);
    final c = (await db.clientePorId(id))!;
    expect(c.saldo, 67);
    expect(c.disponible, 67);
    expect((await db.movimientosCliente(id)).where((m) => !m.esPago), isEmpty);
    expect((await db.resumenTurno(t)).ingresos, 33);
    await db.agregarCarrera(t.id, 70, 'Efectivo', id, false); // pasa del adelanto: queda debiendo
    expect((await db.clientePorId(id))!.saldo, -3);
  });

  test('deshacer cobro: una carrera pagada por error de ayer vuelve a pendiente y sale de ingresos', () async {
    final id = await db.crearCliente('Wendy');
    ahoraUtc = DateTime.utc(2025, 3, 13, 15, 0);
    final ayer = await db.aperturarHoy();
    await db.agregarCarrera(ayer.id, 4, 'Efectivo', id, false);
    await db.cobrarPendientes(id, 'Efectivo');
    ahoraUtc = DateTime.utc(2025, 3, 14, 15, 0);
    expect((await db.resumenTurno(ayer)).ingresos, 4);
    final cid = (await db.resumenTurno(ayer)).carreras.single.id;
    await db.deshacerCobro(cid);
    expect((await db.resumenTurno(ayer)).ingresos, 0);
    expect((await db.clientePorId(id))!.pendiente, 4);
    // Cobro parcial y deshacer la parte: vuelve a ser una sola carrera de S/4 pendiente.
    await db.cobrarPendientes(id, 'Yape', monto: 1);
    final parte = (await db.resumenTurno(ayer)).carreras.firstWhere((x) => x.parte);
    await db.deshacerCobro(parte.id);
    final r = await db.resumenTurno(ayer);
    expect(r.carreras.length, 1);
    expect(r.carreras.single.monto, 4);
    expect(r.ingresos, 0);
  });

  test('cobrar solo las carreras elegidas', () async {
    final id = await db.crearCliente('Beto');
    final t = await db.aperturarHoy();
    final ids = <int>[];
    for (final m in [3.0, 4.0, 5.0]) {
      ids.add(await db.agregarCarrera(t.id, m, 'Efectivo', id, false));
    }
    await db.cobrarPendientes(id, 'Plin', ids: [ids[0], ids[2]]);
    final c = (await db.clientePorId(id))!;
    expect(c.pendiente, 4);
    final r = await db.resumenTurno(t);
    expect(r.ingresos, 8);
    expect(r.pendientes.single.id, ids[1]);
    expect(() => db.cobrarPendientes(id, 'Efectivo', ids: [ids[1]], monto: 9), throwsA(isA<StateError>()));
  });

  test('con adelanto: la carrera "aún no paga" se descuenta del adelanto y suma a ingresos', () async {
    final id = await db.crearCliente('Juan Pérez', telefono: '999');
    await db.agregarPagoCliente(id, 50, 'Yape', 'Adelanto');
    final t = await db.aperturarHoy();
    for (final m in [4.0, 4.0, 5.0]) {
      await db.agregarCarrera(t.id, m, 'Efectivo', id, false);
    }
    final c = (await db.clientePorId(id))!;
    expect(c.pagado, 50);
    expect(c.usado, 13);
    expect(c.pendiente, 0);
    expect(c.saldo, 37);
    expect(c.carreras, 3);
    final r = await db.resumenTurno(t);
    expect(r.carreras.every((x) => x.deAdelanto && x.medioPago == 'Yape' && x.pagada && x.clienteNombre == 'Juan Pérez'), true);
    expect(r.ingresos, 13);
  });

  test('sin adelanto: la carrera queda pendiente y NO suma a ingresos hasta que paga', () async {
    final id = await db.crearCliente('María');
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 6, 'Efectivo', id, false);
    await db.agregarCarrera(t.id, 7, 'Efectivo', id, false);
    var r = await db.resumenTurno(t);
    expect(r.ingresos, 0);
    expect(r.numCarreras, 0);
    expect(r.porCobrar, 13);
    expect(r.movimientos.where((m) => m.pendiente).length, 2);
    var c = (await db.clientePorId(id))!;
    expect(c.saldo, -13);
    expect(c.pendiente, 13);
    // Paga: pasan a ingresos del día al que pertenecen, con su medio de pago.
    final total = await db.cobrarPendientes(id, 'Yape');
    expect(total.total, 13);
    r = await db.resumenTurno(t);
    expect(r.ingresos, 13);
    expect(r.porMedio['Yape']!.total, 13);
    c = (await db.clientePorId(id))!;
    expect(c.saldo, 0);
    expect(c.pagadas, 13);
  });

  test('carrera pagada al momento: suma con su medio y no toca el adelanto', () async {
    final id = await db.crearCliente('Mario');
    await db.agregarPagoCliente(id, 50, 'Yape', null);
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 7, 'Plin', id, true);
    final c = (await db.clientePorId(id))!;
    expect(c.saldo, 50);
    expect(c.pagadas, 7);
    expect((await db.resumenTurno(t)).porMedio['Plin']!.total, 7);
  });

  test('un adelanto adicional cobra las pendientes más antiguas', () async {
    final id = await db.crearCliente('Rita');
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 5, 'Efectivo', id, false);
    ahoraUtc = ahoraUtc.add(const Duration(minutes: 5));
    await db.agregarCarrera(t.id, 6, 'Efectivo', id, false);
    await db.agregarPagoCliente(id, 8, 'Efectivo', null); // alcanza solo para la primera
    var r = await db.resumenTurno(t);
    expect(r.ingresos, 5);
    expect(r.porCobrar, 6);
    await db.agregarPagoCliente(id, 10, 'Yape', 'otro adelanto');
    r = await db.resumenTurno(t);
    expect(r.ingresos, 11);
    final c = (await db.clientePorId(id))!;
    expect(c.pagado, 18);
    expect(c.saldo, 7);
  });

  test('corregir carrera de cuenta: marcarla pagada la suma a ingresos; ya pagada no se puede modificar', () async {
    final id = await db.crearCliente('Lalo');
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 5, 'Efectivo', id, false);
    final carrera = (await db.movimientosCliente(id)).first;
    expect(carrera.pagada, false);
    await db.corregirCarreraCuenta(carrera.id, 6, pagada: false); // pendiente: se puede corregir
    expect((await db.resumenTurno(t)).ingresos, 0);
    await db.corregirCarreraCuenta(carrera.id, 8, pagada: true, medio: 'Efectivo');
    expect((await db.resumenTurno(t)).ingresos, 8);
    await expectLater(() => db.corregirCarreraCuenta(carrera.id, 8, pagada: false), throwsStateError); // ya es ingreso
    expect((await db.resumenTurno(t)).ingresos, 8);
  });

  test('búsqueda por nombre o teléfono', () async {
    await db.crearCliente('Carlos Ruiz', telefono: '987654321');
    await db.crearCliente('Ana');
    expect((await db.clientes(buscar: 'carl')).length, 1);
    expect((await db.clientes(buscar: '9876')).length, 1);
    expect((await db.clientes()).length, 2);
  });

  test('eliminar cliente conserva sus carreras en los movimientos del día', () async {
    final id = await db.crearCliente('Pedro');
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 5, 'Efectivo', id, true);
    await db.agregarPagoCliente(id, 10, 'Efectivo', null);
    await db.eliminarCliente(id);
    final r = await db.resumenTurno(t);
    expect(r.numCarreras, 1);
    expect(r.ingresos, 5);
    expect(r.carreras.first.clienteId, isNull);
    expect(r.carreras.first.clienteNombre, 'Pedro'); // el nombre queda en el movimiento
    expect(await db.clientes(), isEmpty);
  });

  test('borrar historial: conserva clientes y sus adelantos', () async {
    final id = await db.crearCliente('Lucía');
    await db.agregarPagoCliente(id, 20, 'Plin', null);
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 4, 'Efectivo', id, true);
    await db.borrarHistorial();
    final c = (await db.clientePorId(id))!;
    expect(c.pagado, 20);
    expect(c.carreras, 0);
  });

  test('limpiar cuenta: vacía el estado de cuenta pero NO baja los ingresos del día', () async {
    final a = await db.crearCliente('Ana');
    await db.agregarPagoCliente(a, 10, 'Yape', null);
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 4, 'Efectivo', a, true);
    final antes = (await db.resumenTurno(t)).ingresos;
    await db.limpiarCuentaCliente(a);
    final c = (await db.clientePorId(a))!;
    expect(c.saldo, 0);
    expect(c.carreras, 0);
    expect(await db.movimientosCliente(a), isEmpty);
    final r = await db.resumenTurno(t);
    expect(r.carreras.length, 1);
    expect(r.ingresos, antes);
  });

  test('con carreras pendientes no se puede limpiar cuenta, lista ni eliminar cliente', () async {
    final a = await db.crearCliente('Ana');
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 3, 'Efectivo', a, false);
    await expectLater(() => db.limpiarCuentaCliente(a), throwsStateError);
    await expectLater(() => db.limpiarClientes(), throwsStateError);
    await expectLater(() => db.eliminarCliente(a), throwsStateError);
    await db.cobrarPendientes(a, 'Efectivo');
    await db.limpiarCuentaCliente(a);
    expect((await db.resumenTurno(t)).ingresos, 3);
  });

  test('limpiar lista de clientes: no borra las carreras de los movimientos', () async {
    final a = await db.crearCliente('Ana');
    final b = await db.crearCliente('Beto');
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 3, 'Efectivo', a, true);
    await db.agregarCarrera(t.id, 6, 'Efectivo', b, true);
    await db.limpiarClientes();
    expect(await db.clientes(), isEmpty);
    final r = await db.resumenTurno(t);
    expect(r.ingresos, 9);
    expect(r.carreras.map((c) => c.clienteNombre).toSet(), {'Ana', 'Beto'});
  });

  test('adelanto en efectivo: las carreras que se descuentan quedan como Efectivo', () async {
    final id = await db.crearCliente('Efe');
    await db.agregarPagoCliente(id, 20, 'Efectivo', null);
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 5, 'Yape', id, false); // el medio elegido no importa: sale del adelanto
    await db.agregarCarrera(t.id, 5, 'Yape', id, false);
    final r = await db.resumenTurno(t);
    expect(r.carreras.every((c) => c.medioPago == 'Efectivo' && c.deAdelanto), true);
    expect(r.porMedio['Efectivo']!.total, 10);
    expect(r.porMedio.containsKey('Yape'), false);
  });

  test('adelanto por Yape: las carreras que se van añadiendo quedan como Yape', () async {
    final id = await db.crearCliente('Yapi');
    await db.agregarPagoCliente(id, 30, 'Yape', null);
    final t = await db.aperturarHoy();
    for (final m in [4.0, 6.0]) {
      await db.agregarCarrera(t.id, m, 'Efectivo', id, false);
    }
    final r = await db.resumenTurno(t);
    expect(r.porMedio['Yape']!.total, 10);
    expect(r.porMedio.containsKey('Efectivo'), false);
    expect((await db.clientePorId(id))!.saldo, 20);
  });

  test('dos adelantos (efectivo y Yape): se gastan del más antiguo al más nuevo', () async {
    final id = await db.crearCliente('Mixto');
    await db.agregarPagoCliente(id, 10, 'Efectivo', null);
    ahoraUtc = ahoraUtc.add(const Duration(minutes: 1));
    await db.agregarPagoCliente(id, 20, 'Yape', null);
    final t = await db.aperturarHoy();
    for (final m in [5.0, 5.0, 5.0]) {
      await db.agregarCarrera(t.id, m, 'Efectivo', id, false);
    }
    final medios = (await db.resumenTurno(t)).carreras.map((c) => c.medioPago).toList();
    expect(medios, ['Efectivo', 'Efectivo', 'Yape']);
  });

  test('carrera pendiente que se cubre con un adelanto nuevo toma el medio de ese adelanto', () async {
    final id = await db.crearCliente('Luego');
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 5, 'Efectivo', id, false); // sin adelanto: pendiente
    await db.agregarPagoCliente(id, 10, 'Yape', null);
    final c = (await db.resumenTurno(t)).carreras.single;
    expect(c.pagada, true);
    expect(c.medioPago, 'Yape');
    expect(c.deAdelanto, true);
  });

  test('una carrera descontada del adelanto ya está pagada: no se corrige', () async {
    final id = await db.crearCliente('Corr');
    await db.agregarPagoCliente(id, 20, 'Yape', null);
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 5, 'Efectivo', id, false);
    final m = (await db.movimientosCliente(id)).firstWhere((x) => !x.esPago);
    await expectLater(() => db.corregirCarreraCuenta(m.id, 6, pagada: true, medio: m.medio), throwsStateError);
    expect((await db.clientePorId(id))!.usado, 5);
  });

  test('una carrera sin cobrar se elimina de la cuenta y de los movimientos del inicio, sin tocar los ingresos', () async {
    final id = await db.crearCliente('Maria');
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 6, 'Efectivo', id, false);
    await db.agregarCarrera(t.id, 6, 'Efectivo', id, false); // repetida por error
    await db.agregarCarrera(t.id, 3, 'Yape'); // carrera normal del día
    final repetida = (await db.movimientosCliente(id)).first;
    expect((await db.resumenTurno(t)).carreras.length, 3);
    await db.eliminarCarreraPendiente(repetida.id);
    expect((await db.movimientosCliente(id)).length, 1);
    final r = await db.resumenTurno(t);
    expect(r.carreras.length, 2); // desapareció también de los movimientos principales
    expect(r.ingresos, 3); // los pendientes nunca fueron ingreso
    expect((await db.clientePorId(id))!.pendiente, 6);
  });

  test('una carrera sin cobrar de un día anterior también se puede eliminar', () async {
    final id = await db.crearCliente('Dias');
    final t = await db.aperturarHoy();
    final carrera = await db.agregarCarrera(t.id, 5, 'Efectivo', id, false);
    ahoraUtc = ahoraUtc.add(const Duration(days: 3));
    await db.eliminarCarreraPendiente(carrera);
    expect((await db.resumenTurno(t)).carreras, isEmpty);
  });

  test('las carreras pagadas no se borran una por una; "Limpiar cuenta" las saca de la cuenta sin tocar los ingresos', () async {
    final id = await db.crearCliente('Madel');
    await db.agregarPagoCliente(id, 5, 'Yape', null);
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 4, 'Plin', id, true); // pagada
    await db.agregarCarrera(t.id, 5, 'Efectivo', id, false); // del adelanto
    final antes = (await db.resumenTurno(t)).ingresos;
    for (final m in (await db.movimientosCliente(id)).where((x) => !x.esPago)) {
      await expectLater(() => db.eliminarCarreraPendiente(m.id), throwsStateError);
      await expectLater(() => db.corregirCarreraCuenta(m.id, 9, pagada: true, medio: 'Yape'), throwsStateError);
    }
    await db.limpiarCuentaCliente(id);
    expect(await db.movimientosCliente(id), isEmpty);
    final r = await db.resumenTurno(t);
    expect(r.carreras.length, 2);
    expect(r.ingresos, antes);
  });

  test('las carreras pagadas de días anteriores no se pueden corregir ni eliminar', () async {
    final id = await db.crearCliente('Ayer');
    final t = await db.aperturarHoy();
    final carrera = await db.agregarCarrera(t.id, 5, 'Efectivo', id, true);
    ahoraUtc = ahoraUtc.add(const Duration(days: 1)); // ya es otro día
    await expectLater(() => db.corregirCarrera(carrera, 9), throwsStateError);
    await expectLater(() => db.corregirCarreraCuenta(carrera, 9, pagada: true, medio: 'Yape'), throwsStateError);
    await expectLater(() => db.eliminarCarrera(carrera), throwsStateError);
    await expectLater(() => db.eliminarCarreraPendiente(carrera), throwsStateError);
    expect((await db.resumenTurno(t)).ingresos, 5);
  });

  test('respaldo incluye clientes y pagos', () async {
    final id = await db.crearCliente('Rosa');
    await db.agregarPagoCliente(id, 30, 'Yape', null);
    await db.guardarUsuario(Usuario(nombres: 'A', apellidos: 'B', sexo: Sexo.masculino, fechaNacimiento: DateTime(1990, 1, 1)));
    final json = await db.exportarJson();
    await db.borrarTodo();
    expect(await db.clientes(), isEmpty);
    await db.importarJson(json);
    expect((await db.clientePorId(id))!.pagado, 30);
  });

  test('migración desde la versión 2: conserva turnos y carreras', () async {
    final dir = await Directory.systemTemp.createTemp('rutacash_mig');
    final ruta = '${dir.path}/v2.db';
    // Base antigua (v2) sin tablas de clientes.
    final viejo = await databaseFactoryFfi.openDatabase(ruta,
        options: OpenDatabaseOptions(version: 2, onCreate: (d, v) async {
          await d.execute('CREATE TABLE usuario(id INTEGER PRIMARY KEY, nombres TEXT, apellidos TEXT, sexo TEXT, fecha_nacimiento TEXT)');
          await d.execute('CREATE TABLE turnos(id INTEGER PRIMARY KEY AUTOINCREMENT, fecha TEXT NOT NULL UNIQUE, hora_apertura TEXT NOT NULL, hora_cierre TEXT)');
          await d.execute("CREATE TABLE carreras(id INTEGER PRIMARY KEY AUTOINCREMENT, turno_id INTEGER NOT NULL, monto REAL NOT NULL, fecha_hora TEXT NOT NULL, medio_pago TEXT NOT NULL DEFAULT 'Efectivo')");
          await d.execute('CREATE TABLE gastos(id INTEGER PRIMARY KEY AUTOINCREMENT, turno_id INTEGER NOT NULL, monto REAL NOT NULL, categoria TEXT NOT NULL, nota TEXT, fecha_hora TEXT NOT NULL)');
          await d.execute('CREATE TABLE ajustes(clave TEXT PRIMARY KEY, valor TEXT NOT NULL)');
          await d.insert('turnos', {'fecha': '2025-03-14', 'hora_apertura': '2025-03-14 08:00:00'});
          await d.insert('carreras', {'turno_id': 1, 'monto': 5.0, 'fecha_hora': '2025-03-14 09:00:00', 'medio_pago': 'Yape'});
        }));
    await viejo.close();

    final nueva = await AppDatabase.abrir(factory: databaseFactoryFfi, path: ruta);
    final t = (await nueva.turnoDeHoy())!;
    final r = await nueva.resumenTurno(t);
    expect(r.carreras.single.monto, 5);
    expect(r.carreras.single.medioPago, 'Yape');
    expect(r.carreras.single.clienteId, isNull);
    final id = await nueva.crearCliente('Nuevo');
    await nueva.agregarCarrera(t.id, 3, 'Efectivo', id, false);
    expect((await nueva.clientePorId(id))!.saldo, -3);
    await nueva.cerrar();
    await dir.delete(recursive: true);
  });

  test('migración desde la versión 6: las carreras "Adelanto" toman el medio del adelanto', () async {
    final dir = await Directory.systemTemp.createTemp('rutacash_mig6');
    final ruta = '${dir.path}/v6.db';
    final viejo = await databaseFactoryFfi.openDatabase(ruta,
        options: OpenDatabaseOptions(version: 6, onCreate: (d, v) async {
          await d.execute('CREATE TABLE usuario(id INTEGER PRIMARY KEY, nombres TEXT, apellidos TEXT, sexo TEXT, fecha_nacimiento TEXT)');
          await d.execute('CREATE TABLE turnos(id INTEGER PRIMARY KEY AUTOINCREMENT, fecha TEXT NOT NULL UNIQUE, hora_apertura TEXT NOT NULL, hora_cierre TEXT)');
          await d.execute('CREATE TABLE clientes(id INTEGER PRIMARY KEY AUTOINCREMENT, nombre TEXT NOT NULL, telefono TEXT, nota TEXT, creado TEXT NOT NULL)');
          await d.execute("CREATE TABLE pagos_cliente(id INTEGER PRIMARY KEY AUTOINCREMENT, cliente_id INTEGER NOT NULL, monto REAL NOT NULL, medio TEXT NOT NULL DEFAULT 'Efectivo', nota TEXT, fecha_hora TEXT NOT NULL)");
          await d.execute("CREATE TABLE carreras(id INTEGER PRIMARY KEY AUTOINCREMENT, turno_id INTEGER NOT NULL, monto REAL NOT NULL, fecha_hora TEXT NOT NULL, medio_pago TEXT NOT NULL DEFAULT 'Efectivo', cliente_id INTEGER, pagada INTEGER NOT NULL DEFAULT 1, en_cuenta INTEGER NOT NULL DEFAULT 1, cliente_txt TEXT, pasajero TEXT, origen TEXT, destino TEXT)");
          await d.execute('CREATE TABLE gastos(id INTEGER PRIMARY KEY AUTOINCREMENT, turno_id INTEGER NOT NULL, monto REAL NOT NULL, categoria TEXT NOT NULL, nota TEXT, fecha_hora TEXT NOT NULL)');
          await d.execute('CREATE TABLE ajustes(clave TEXT PRIMARY KEY, valor TEXT NOT NULL)');
          await d.insert('turnos', {'fecha': '2025-03-14', 'hora_apertura': '2025-03-14 08:00:00'});
          await d.insert('clientes', {'nombre': 'Ana', 'creado': '2025-03-14 07:00:00'});
          await d.insert('pagos_cliente', {'cliente_id': 1, 'monto': 10.0, 'medio': 'Efectivo', 'fecha_hora': '2025-03-14 07:30:00'});
          await d.insert('pagos_cliente', {'cliente_id': 1, 'monto': 20.0, 'medio': 'Yape', 'fecha_hora': '2025-03-14 07:40:00'});
          for (var i = 0; i < 3; i++) {
            await d.insert('carreras', {'turno_id': 1, 'monto': 5.0, 'fecha_hora': '2025-03-14 09:0$i:00', 'medio_pago': 'Adelanto', 'cliente_id': 1, 'cliente_txt': 'Ana'});
          }
        }));
    await viejo.close();
    final nueva = await AppDatabase.abrir(factory: databaseFactoryFfi, path: ruta);
    final t = (await nueva.turnoDeHoy())!;
    final r = await nueva.resumenTurno(t);
    expect(r.carreras.map((c) => c.medioPago).toList(), ['Efectivo', 'Efectivo', 'Yape']);
    expect(r.carreras.every((c) => c.deAdelanto), true);
    expect((await nueva.clientePorId(1))!.saldo, 15);
    await nueva.cerrar();
    await dir.delete(recursive: true);
  });
}
