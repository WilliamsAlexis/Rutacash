import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/models.dart';
import '../utils/lima_time.dart';

/// Fila ligera para la lista del historial.
class TurnoLite {
  final Turno turno;
  final double ingresos;
  final double egresos;
  final int carreras;
  const TurnoLite(this.turno, this.ingresos, this.egresos, this.carreras);
  double get neto => ingresos - egresos;
}

/// Capa de acceso a datos (SQLite local). Todo se guarda en el teléfono.
///
/// Tablas: usuario, turnos, carreras, gastos, ajustes.
class AppDatabase {
  AppDatabase._(this._db);
  final Database _db;

  static const _version = 2;
  static const formatoRespaldo = 'rutacash-backup-v1';

  /// Abre la base. En pruebas se puede pasar [factory] y [path] (inMemoryDatabasePath).
  static Future<AppDatabase> abrir({String? path, DatabaseFactory? factory}) async {
    final f = factory ?? databaseFactory;
    final ruta = path ?? p.join(await f.getDatabasesPath(), 'rutacash.db');
    final db = await f.openDatabase(
      ruta,
      options: OpenDatabaseOptions(
        version: _version,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        // v2: medio de pago en las carreras (las anteriores quedan como Efectivo).
        onUpgrade: (db, viejo, nuevo) async {
          if (viejo < 2) {
            await db.execute("ALTER TABLE carreras ADD COLUMN medio_pago TEXT NOT NULL DEFAULT 'Efectivo'");
          }
        },
        onCreate: (db, v) async {
          await db.execute('''
            CREATE TABLE usuario(
              id INTEGER PRIMARY KEY CHECK (id = 1),
              nombres TEXT NOT NULL,
              apellidos TEXT NOT NULL,
              sexo TEXT NOT NULL,
              fecha_nacimiento TEXT NOT NULL
            )''');
          // UNIQUE(fecha) garantiza a nivel de base de datos: un solo turno por día.
          await db.execute('''
            CREATE TABLE turnos(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              fecha TEXT NOT NULL UNIQUE,
              hora_apertura TEXT NOT NULL,
              hora_cierre TEXT
            )''');
          await db.execute('''
            CREATE TABLE carreras(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              turno_id INTEGER NOT NULL REFERENCES turnos(id) ON DELETE CASCADE,
              monto REAL NOT NULL CHECK (monto > 0),
              fecha_hora TEXT NOT NULL,
              medio_pago TEXT NOT NULL DEFAULT 'Efectivo'
            )''');
          await db.execute('''
            CREATE TABLE gastos(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              turno_id INTEGER NOT NULL REFERENCES turnos(id) ON DELETE CASCADE,
              monto REAL NOT NULL CHECK (monto > 0),
              categoria TEXT NOT NULL,
              nota TEXT,
              fecha_hora TEXT NOT NULL
            )''');
          await db.execute('''
            CREATE TABLE ajustes(
              clave TEXT PRIMARY KEY,
              valor TEXT NOT NULL
            )''');
          await db.execute('CREATE INDEX idx_carreras_turno ON carreras(turno_id)');
          await db.execute('CREATE INDEX idx_gastos_turno ON gastos(turno_id)');
        },
      ),
    );
    final app = AppDatabase._(db);
    await app.cerrarTurnosVencidos();
    return app;
  }

  Future<void> cerrar() => _db.close();

  // ───────────────────────── Usuario ─────────────────────────

  Future<Usuario?> obtenerUsuario() async {
    final r = await _db.query('usuario', where: 'id = 1');
    return r.isEmpty ? null : Usuario.fromMap(r.first);
  }

  Future<void> guardarUsuario(Usuario u) =>
      _db.insert('usuario', u.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);

  // ───────────────────────── Ajustes ─────────────────────────

  Future<String?> ajuste(String clave) async {
    final r = await _db.query('ajustes', where: 'clave = ?', whereArgs: [clave]);
    return r.isEmpty ? null : r.first['valor'] as String;
  }

  Future<void> guardarAjuste(String clave, String valor) =>
      _db.insert('ajustes', {'clave': clave, 'valor': valor}, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> borrarAjuste(String clave) => _db.delete('ajustes', where: 'clave = ?', whereArgs: [clave]);

  // ───────────────────────── Turnos ─────────────────────────

  /// Cierra automáticamente (a las 23:59:59 de su día) los turnos de días pasados
  /// que quedaron abiertos, para que el cambio de fecha deje todo en orden.
  Future<void> cerrarTurnosVencidos() async {
    final hoy = LimaTime.hoy();
    final r = await _db.query('turnos', where: 'hora_cierre IS NULL AND fecha < ?', whereArgs: [hoy]);
    for (final t in r) {
      await _db.update('turnos', {'hora_cierre': '${t['fecha']} 23:59:59'}, where: 'id = ?', whereArgs: [t['id']]);
    }
  }

  Future<Turno?> turnoDeHoy() async {
    await cerrarTurnosVencidos();
    final r = await _db.query('turnos', where: 'fecha = ?', whereArgs: [LimaTime.hoy()]);
    return r.isEmpty ? null : Turno.fromMap(r.first);
  }

  /// Aperturar el turno de hoy. Lanza [StateError] si ya existe uno para hoy.
  Future<Turno> aperturarHoy() async {
    return _db.transaction((txn) async {
      final hoy = LimaTime.hoy();
      final ya = await txn.query('turnos', where: 'fecha = ?', whereArgs: [hoy]);
      if (ya.isNotEmpty) throw StateError('Turno de hoy ya aperturado');
      final id = await txn.insert('turnos', {'fecha': hoy, 'hora_apertura': LimaTime.ahoraTexto()});
      final r = await txn.query('turnos', where: 'id = ?', whereArgs: [id]);
      return Turno.fromMap(r.first);
    });
  }

  Future<void> cerrarTurno(int turnoId) => _db.update(
        'turnos',
        {'hora_cierre': LimaTime.ahoraTexto()},
        where: 'id = ? AND hora_cierre IS NULL',
        whereArgs: [turnoId],
      );

  /// Reabre el turno de HOY que ya fue cerrado (es el mismo turno: no se crea otro).
  /// Los turnos de días anteriores no se pueden reabrir.
  Future<void> reabrirTurno(int turnoId) async {
    final n = await _db.update(
      'turnos',
      {'hora_cierre': null},
      where: 'id = ? AND fecha = ? AND hora_cierre IS NOT NULL',
      whereArgs: [turnoId, LimaTime.hoy()],
    );
    if (n == 0) throw StateError('Solo se puede reabrir el turno de hoy.');
  }

  /// Verifica que el turno exista, sea de hoy y siga abierto (sin turno abierto no se registra nada).
  Future<void> _exigirTurnoAbierto(DatabaseExecutor ex, int turnoId) async {
    final r = await ex.query('turnos', where: 'id = ?', whereArgs: [turnoId]);
    if (r.isEmpty) throw StateError('El turno no existe');
    final t = Turno.fromMap(r.first);
    if (!t.abierto || t.fecha != LimaTime.hoy()) {
      throw StateError('No hay un turno abierto. Apertura tu día para registrar movimientos.');
    }
  }

  // ───────────────────────── Carreras ─────────────────────────

  Future<void> agregarCarrera(int turnoId, double monto, [String medio = 'Efectivo']) async {
    if (monto <= 0) throw ArgumentError('Monto inválido');
    await _db.transaction((txn) async {
      await _exigirTurnoAbierto(txn, turnoId);
      await txn.insert('carreras', {
        'turno_id': turnoId,
        'monto': monto,
        'fecha_hora': LimaTime.ahoraTexto(),
        'medio_pago': mediosPago.contains(medio) ? medio : 'Otro',
      });
    });
  }

  Future<void> corregirCarrera(int id, double monto, [String medio = 'Efectivo']) async {
    if (monto <= 0) throw ArgumentError('Monto inválido');
    await _db.update('carreras', {'monto': monto, 'medio_pago': mediosPago.contains(medio) ? medio : 'Otro'}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> eliminarCarrera(int id) => _db.delete('carreras', where: 'id = ?', whereArgs: [id]);

  // ───────────────────────── Gastos ─────────────────────────

  Future<void> agregarGasto(int turnoId, double monto, String categoria, String? nota) async {
    if (monto <= 0) throw ArgumentError('Monto inválido');
    await _db.transaction((txn) async {
      await _exigirTurnoAbierto(txn, turnoId);
      await txn.insert('gastos', {
        'turno_id': turnoId,
        'monto': monto,
        'categoria': categoria,
        'nota': (nota == null || nota.trim().isEmpty) ? null : nota.trim(),
        'fecha_hora': LimaTime.ahoraTexto(),
      });
    });
  }

  Future<void> corregirGasto(int id, double monto, String categoria, String? nota) => _db.update(
        'gastos',
        {'monto': monto, 'categoria': categoria, 'nota': (nota == null || nota.trim().isEmpty) ? null : nota.trim()},
        where: 'id = ?',
        whereArgs: [id],
      );

  Future<void> eliminarGasto(int id) => _db.delete('gastos', where: 'id = ?', whereArgs: [id]);

  // ───────────────────────── Consultas ─────────────────────────

  Future<ResumenTurno> resumenTurno(Turno t) async {
    final c = await _db.query('carreras', where: 'turno_id = ?', whereArgs: [t.id], orderBy: 'fecha_hora');
    final g = await _db.query('gastos', where: 'turno_id = ?', whereArgs: [t.id], orderBy: 'fecha_hora');
    return ResumenTurno(t, c.map(Carrera.fromMap).toList(), g.map(Gasto.fromMap).toList());
  }

  Future<List<TurnoLite>> historial() async {
    await cerrarTurnosVencidos(); // un turno que quedó abierto se cierra a las 23:59 de su día
    final r = await _db.rawQuery('''
      SELECT t.*,
        COALESCE((SELECT SUM(monto) FROM carreras WHERE turno_id = t.id), 0) AS ingresos,
        COALESCE((SELECT SUM(monto) FROM gastos WHERE turno_id = t.id), 0) AS egresos,
        (SELECT COUNT(*) FROM carreras WHERE turno_id = t.id) AS n
      FROM turnos t ORDER BY t.fecha DESC''');
    return r
        .map((m) => TurnoLite(Turno.fromMap(m), (m['ingresos'] as num).toDouble(), (m['egresos'] as num).toDouble(),
            m['n'] as int))
        .toList();
  }

  /// Carreras y total por medio de pago entre dos fechas (yyyy-MM-dd, inclusive).
  Future<Map<String, ({int carreras, double total})>> mediosPagoEntre(String desde, String hasta) async {
    final r = await _db.rawQuery('''
      SELECT c.medio_pago AS medio, COUNT(*) AS n, SUM(c.monto) AS total
      FROM carreras c JOIN turnos t ON t.id = c.turno_id
      WHERE t.fecha >= ? AND t.fecha <= ?
      GROUP BY c.medio_pago''', [desde, hasta]);
    return {for (final m in r) m['medio'] as String: (carreras: m['n'] as int, total: (m['total'] as num).toDouble())};
  }

  /// Ganancia por día de los últimos [dias] días (incluye hoy). Días sin turno = 0.
  Future<List<GananciaDia>> gananciaPorDia(int dias) async {
    final hoy = LimaTime.now();
    final inicio = DateTime(hoy.year, hoy.month, hoy.day).subtract(Duration(days: dias - 1));
    final r = await _db.rawQuery('''
      SELECT t.fecha,
        COALESCE((SELECT SUM(monto) FROM carreras WHERE turno_id = t.id), 0) AS ingresos,
        COALESCE((SELECT SUM(monto) FROM gastos WHERE turno_id = t.id), 0) AS egresos
      FROM turnos t WHERE t.fecha >= ?''', [LimaTime.diaDe(inicio)]);
    final porFecha = {for (final m in r) m['fecha'] as String: m};
    return [
      for (var i = 0; i < dias; i++)
        () {
          final d = DateTime(inicio.year, inicio.month, inicio.day + i);
          final m = porFecha[LimaTime.diaDe(d)];
          return GananciaDia(d, (m?['ingresos'] as num?)?.toDouble() ?? 0, (m?['egresos'] as num?)?.toDouble() ?? 0);
        }(),
    ];
  }

  // ───────────────────────── Respaldo ─────────────────────────

  /// Exporta todo a un JSON (texto) para guardarlo en un archivo.
  Future<String> exportarJson() async {
    final data = {
      'formato': formatoRespaldo,
      'exportado': LimaTime.ahoraTexto(),
      'usuario': await _db.query('usuario'),
      'turnos': await _db.query('turnos'),
      'carreras': await _db.query('carreras'),
      'gastos': await _db.query('gastos'),
      'ajustes': await _db.query('ajustes'),
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  /// Restaura desde un JSON de respaldo, reemplazando todos los datos actuales.
  /// Valida el formato antes de borrar nada; si algo falla, la transacción se revierte.
  Future<void> importarJson(String texto) async {
    final Map<String, dynamic> d;
    try {
      d = jsonDecode(texto) as Map<String, dynamic>;
    } catch (_) {
      throw const FormatException('El archivo no es un respaldo válido de Rutacash.');
    }
    if (d['formato'] != formatoRespaldo) {
      throw const FormatException('El archivo no es un respaldo válido de Rutacash.');
    }
    List<Map<String, Object?>> lista(String k) =>
        (d[k] as List).map((e) => Map<String, Object?>.from(e as Map)).toList();
    final usuario = lista('usuario'), turnos = lista('turnos'), carreras = lista('carreras');
    final gastos = lista('gastos'), ajustes = lista('ajustes');
    // Se valida el usuario creando el modelo (lanza error si faltan campos).
    for (final u in usuario) {
      Usuario.fromMap(u);
    }
    await _db.transaction((txn) async {
      for (final t in ['gastos', 'carreras', 'turnos', 'usuario', 'ajustes']) {
        await txn.delete(t);
      }
      for (final r in usuario) {
        await txn.insert('usuario', r);
      }
      for (final r in turnos) {
        await txn.insert('turnos', r);
      }
      for (final r in carreras) {
        await txn.insert('carreras', r);
      }
      for (final r in gastos) {
        await txn.insert('gastos', r);
      }
      for (final r in ajustes) {
        await txn.insert('ajustes', r);
      }
    });
  }

  /// Borra turnos, carreras y gastos, pero conserva el perfil y los ajustes.
  Future<void> borrarHistorial() async {
    await _db.transaction((txn) async {
      for (final t in ['gastos', 'carreras', 'turnos']) {
        await txn.delete(t);
      }
    });
  }

  /// Borra absolutamente todo (datos del usuario, turnos, carreras, gastos y ajustes).
  Future<void> borrarTodo() async {
    await _db.transaction((txn) async {
      for (final t in ['gastos', 'carreras', 'turnos', 'usuario', 'ajustes']) {
        await txn.delete(t);
      }
    });
  }
}
