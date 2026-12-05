import 'package:flutter_test/flutter_test.dart';
import 'package:rutacash/database/app_database.dart';
import 'package:rutacash/utils/lima_time.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Pruebas de la regla "un solo turno por día" y del cambio de fecha (zona America/Lima).
/// Requieren la librería nativa de SQLite en el PC (ver README).
void main() {
  sqfliteFfiInit();
  late AppDatabase db;

  // Reloj simulado en UTC. Lima = UTC-5, así que 05:00 UTC = 00:00 en Lima.
  var ahoraUtc = DateTime.utc(2025, 3, 14, 15, 0); // 10:00 en Lima

  setUp(() async {
    ahoraUtc = DateTime.utc(2025, 3, 14, 15, 0);
    LimaTime.setClockForTesting(() => ahoraUtc);
    db = await AppDatabase.abrir(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
  });

  tearDown(() async {
    await db.cerrar();
    LimaTime.resetClock();
  });

  test('solo se puede aperturar un turno por día', () async {
    final t = await db.aperturarHoy();
    expect(t.fecha, '2025-03-14');
    await expectLater(() => db.aperturarHoy(), throwsStateError);
    expect((await db.turnoDeHoy())!.id, t.id);
  });

  test('después de cerrar el turno tampoco se puede reaperturar el mismo día', () async {
    final t = await db.aperturarHoy();
    await db.cerrarTurno(t.id);
    await expectLater(() => db.aperturarHoy(), throwsStateError);
    await expectLater(() => db.agregarCarrera(t.id, 3), throwsStateError); // cerrado: no registra
  });

  test('al cambiar la fecha (medianoche de Lima) se habilita un turno nuevo en cero', () async {
    final t1 = await db.aperturarHoy();
    await db.agregarCarrera(t1.id, 3);
    await db.agregarCarrera(t1.id, 5);

    // 23:59 en Lima: todavía es el mismo día.
    ahoraUtc = DateTime.utc(2025, 3, 15, 4, 59);
    expect(LimaTime.hoy(), '2025-03-14');
    await expectLater(() => db.aperturarHoy(), throwsStateError);

    // 00:00 en Lima: nuevo día.
    ahoraUtc = DateTime.utc(2025, 3, 15, 5, 0);
    expect(LimaTime.hoy(), '2025-03-15');
    expect(await db.turnoDeHoy(), isNull); // sin turno todavía
    final t2 = await db.aperturarHoy();
    expect(t2.id, isNot(t1.id));

    final r2 = await db.resumenTurno(t2);
    expect(r2.numCarreras, 0);
    expect(r2.ingresos, 0);

    // El turno anterior quedó cerrado automáticamente y conserva sus datos.
    final r1 = await db.resumenTurno((await db.historial()).last.turno);
    expect(r1.turno.abierto, false);
    expect(r1.ingresos, 8);
    await expectLater(() => db.agregarCarrera(t1.id, 4), throwsStateError);
  });

  test('se puede reabrir el turno de hoy, pero no el de días anteriores', () async {
    final t1 = await db.aperturarHoy();
    await db.cerrarTurno(t1.id);
    await db.reabrirTurno(t1.id);
    await db.agregarCarrera(t1.id, 4); // ahora sí registra
    expect((await db.turnoDeHoy())!.abierto, true);
    await expectLater(() => db.aperturarHoy(), throwsStateError); // sigue siendo un solo turno por día

    await db.cerrarTurno(t1.id);
    ahoraUtc = DateTime.utc(2025, 3, 15, 5, 0); // día siguiente
    await expectLater(() => db.reabrirTurno(t1.id), throwsStateError);
  });

  test('resumen agrupa carreras por monto y calcula ganancia neta', () async {
    final t = await db.aperturarHoy();
    for (final m in [3.0, 3.0, 4.0, 5.0]) {
      await db.agregarCarrera(t.id, m);
    }
    await db.agregarGasto(t.id, 4, 'Combustible', null);
    final r = await db.resumenTurno(t);
    expect(r.porMonto, {3.0: 2, 4.0: 1, 5.0: 1});
    expect(r.ingresos, 15);
    expect(r.neto, 11);
    expect(r.promedio, 3.75);
  });

  test('medios de pago: se agrupan por Yape, Plin, Efectivo y Otro', () async {
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 3, 'Yape');
    await db.agregarCarrera(t.id, 4, 'Yape');
    await db.agregarCarrera(t.id, 5, 'Efectivo');
    await db.agregarCarrera(t.id, 6, 'Plin');
    final r = await db.resumenTurno(t);
    expect(r.porMedio['Yape'], (carreras: 2, total: 7.0));
    final mes = await db.mediosPagoEntre('2025-03-01', '2025-03-31');
    expect(mes['Efectivo']!.carreras, 1);
    expect(mes['Plin']!.total, 6);
  });

  test('respaldo: exportar y restaurar conserva los datos', () async {
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 6);
    final json = await db.exportarJson();
    await db.borrarTodo();
    expect(await db.turnoDeHoy(), isNull);
    await db.importarJson(json);
    expect((await db.resumenTurno((await db.turnoDeHoy())!)).ingresos, 6);
    await expectLater(() => db.importarJson('no es json'), throwsFormatException);
  });

  test('cumpleaños: compara solo día y mes', () {
    expect(LimaTime.esCumpleanios(DateTime(1990, 3, 14)), true);
    expect(LimaTime.esCumpleanios(DateTime(1990, 3, 15)), false);
  });
}
