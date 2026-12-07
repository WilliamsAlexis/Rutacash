import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rutacash/database/app_database.dart';
import 'package:rutacash/theme/app_themes.dart';
import 'package:rutacash/utils/lima_time.dart';
import 'package:rutacash/utils/reporte_imagen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  testWidgets('los reportes del día y del mes generan un PNG', (tester) async {
    await tester.runAsync(() async {
      await initializeDateFormatting('es');
      LimaTime.setClockForTesting(() => DateTime.utc(2025, 3, 14, 15, 0));
      final db = await AppDatabase.abrir(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      final t = await db.aperturarHoy();
      await db.agregarCarrera(t.id, 5, 'Yape');
      await db.agregarCarrera(t.id, 4, 'Efectivo');
      await db.agregarGasto(t.id, 3, 'Combustible', null);
      final p = temas.first;
      final dia = await reporteDiaPng(await db.resumenTurno(t), p);
      expect(dia.length, greaterThan(1000));
      expect(dia.sublist(1, 4), [80, 78, 71]); // firma PNG
      final mes = await reporteMesPng(nombreMes: 'Marzo 2025', dias: await db.historial(), medios: await db.mediosPagoEntre('2025-03-01', '2025-03-31'), p: p);
      expect(mes.length, greaterThan(1000));
      await db.cerrar();
      LimaTime.resetClock();
    });
  });
}
