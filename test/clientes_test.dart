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
    expect(r.carreras.every((x) => x.medioPago == medioAdelanto && x.pagada && x.clienteNombre == 'Juan Pérez'), true);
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
    expect(total, 13);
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

  test('corregir carrera de cuenta: marcarla pagada la suma a ingresos', () async {
    final id = await db.crearCliente('Lalo');
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 5, 'Efectivo', id, false);
    final carrera = (await db.movimientosCliente(id)).first;
    expect(carrera.pagada, false);
    await db.corregirCarreraCuenta(carrera.id, 8, pagada: true, medio: 'Efectivo');
    expect((await db.resumenTurno(t)).ingresos, 8);
    await db.corregirCarreraCuenta(carrera.id, 8, pagada: false);
    expect((await db.resumenTurno(t)).ingresos, 0);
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
}
