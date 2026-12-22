import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rutacash/database/app_database.dart';
import 'package:rutacash/models/models.dart';
import 'package:rutacash/theme/app_themes.dart';
import 'package:rutacash/utils/lima_time.dart';
import 'package:rutacash/utils/reporte_imagen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Detalles adicionales de la carrera (para quién es, partida, destino) y comprobante.
void main() {
  sqfliteFfiInit();
  late AppDatabase db;

  setUp(() async {
    LimaTime.setClockForTesting(() => DateTime.utc(2025, 3, 14, 15, 0));
    db = await AppDatabase.abrir(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
  });
  tearDown(() async {
    await db.cerrar();
    LimaTime.resetClock();
  });

  test('los detalles se guardan, se muestran en el resumen y se pueden corregir', () async {
    final cliente = await db.crearCliente('Rosa');
    await db.agregarPagoCliente(cliente, 50, 'Yape', null);
    final t = await db.aperturarHoy();
    const d = DetallesCarrera(pasajero: 'Luis (su hijo)', origen: 'Colegio', destino: 'Casa');
    final id = await db.agregarCarrera(t.id, 5, 'Efectivo', cliente, false, d);
    var c = (await db.carreraPorId(id))!;
    expect(c.clienteNombre, 'Rosa');
    expect(c.detalles.pasajero, 'Luis (su hijo)');
    expect(c.detalles.resumen, 'Para: Luis (su hijo) · Colegio → Casa');
    expect((await db.resumenTurno(t)).movimientos.single.detalle, 'Para: Luis (su hijo) · Colegio → Casa');
    expect((await db.movimientosCliente(cliente)).first.detalles.destino, 'Casa');
    await db.corregirCarrera(id, 6, 'Efectivo', const DetallesCarrera(destino: 'Plaza'));
    c = (await db.carreraPorId(id))!;
    expect(c.monto, 6);
    expect(c.detalles.pasajero, isNull);
    expect(c.detalles.resumen, '? → Plaza');
  });

  test('una carrera sin detalles no muestra nada y los campos vacíos se ignoran', () async {
    final t = await db.aperturarHoy();
    final id = await db.agregarCarrera(t.id, 4, 'Yape', null, true, DetallesCarrera.de(pasajero: '  ', origen: '', destino: ' '));
    final c = (await db.carreraPorId(id))!;
    expect(c.detalles.esVacio, true);
    expect(c.detalles.resumen, isNull);
  });

  testWidgets('el comprobante de la carrera genera una imagen PNG', (tester) async {
    await tester.runAsync(() async {
      await initializeDateFormatting('es');
      final t = await db.aperturarHoy();
      final id = await db.agregarCarrera(t.id, 7, 'Plin', null, true, const DetallesCarrera(origen: 'Mercado', destino: 'Terminal'));
      final c = (await db.carreraPorId(id))!;
      final png = await comprobanteCarreraPng(c, conductor: 'Williams López', p: temas.first);
      expect(png.length, greaterThan(1000));
      expect(png.sublist(1, 4), [80, 78, 71]);
    });
  });

  testWidgets('comprobante de pago de varias carreras con pago parcial', (tester) async {
      await tester.runAsync(() async {
        await initializeDateFormatting('es');
        final t = await db.aperturarHoy();
        final cl = await db.crearCliente('Wendy');
        for (final m in [3.0, 4.0, 5.0]) {
          await db.agregarCarrera(t.id, m, 'Efectivo', cl, false, const DetallesCarrera(origen: 'Mercado', destino: 'Terminal'));
        }
        final cobro = await db.cobrarPendientes(cl, 'Yape', monto: 9);
        expect(cobro.total, 9);
        expect(cobro.pendiente, 3);
        final carreras = await db.carrerasPorIds(cobro.carreraIds);
        expect(carreras.length, 3);
        final png = await comprobanteCobroPng(cobro, carreras, cliente: 'Wendy', conductor: 'Williams López', p: temas.first);
        expect(png.sublist(1, 4), [80, 78, 71]);
        await File(r'C:/Users/w_ale/AppData/Local/Temp/claude/s/302345571607/scratchpad/comprobante_pago.png').writeAsBytes(png);
      });
  });

  test('un respaldo sin detalles (versión anterior) se restaura sin errores', () async {
    final t = await db.aperturarHoy();
    await db.agregarCarrera(t.id, 3, 'Efectivo');
    final json = await db.exportarJson();
    final d = jsonDecode(json) as Map<String, dynamic>;
    for (final c in d['carreras'] as List) {
      (c as Map).removeWhere((k, _) => k == 'pasajero' || k == 'origen' || k == 'destino');
    }
    await db.importarJson(jsonEncode(d));
    expect((await db.resumenTurno((await db.turnoDeHoy())!)).carreras.length, 1);
  });
}
