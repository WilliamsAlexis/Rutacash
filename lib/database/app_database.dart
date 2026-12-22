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

  static const _version = 8;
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
          if (viejo < 3) {
            await _crearTablasClientes(db);
            await db.execute('ALTER TABLE carreras ADD COLUMN cliente_id INTEGER REFERENCES clientes(id) ON DELETE SET NULL');
            await db.execute('CREATE INDEX idx_carreras_cliente ON carreras(cliente_id)');
          }
          if (viejo < 4) await _crearCarrerasCliente(db);
          if (viejo < 6) {
            // v6: detalles adicionales de la carrera (para quién es, partida y destino).
            await db.execute('ALTER TABLE carreras ADD COLUMN pasajero TEXT');
            await db.execute('ALTER TABLE carreras ADD COLUMN origen TEXT');
            await db.execute('ALTER TABLE carreras ADD COLUMN destino TEXT');
          }
          if (viejo < 5) {
            // v5: las carreras de clientes viven en los turnos (pagada/pendiente) y se pueden ocultar de la cuenta.
            await db.execute('ALTER TABLE carreras ADD COLUMN pagada INTEGER NOT NULL DEFAULT 1');
            await db.execute('ALTER TABLE carreras ADD COLUMN en_cuenta INTEGER NOT NULL DEFAULT 1');
            await db.execute('ALTER TABLE carreras ADD COLUMN cliente_txt TEXT');
            await db.execute("UPDATE carreras SET pagada = 0 WHERE cliente_id IS NOT NULL AND medio_pago = 'A cuenta'");
            await db.execute('UPDATE carreras SET cliente_txt = (SELECT nombre FROM clientes WHERE id = carreras.cliente_id) WHERE cliente_id IS NOT NULL');
            await db.execute('DROP TABLE IF EXISTS carreras_cliente');
          }
          if (viejo < 7) {
            // v7: las carreras cubiertas con adelanto toman el medio con que el cliente adelantó (antes: "Adelanto").
            await db.execute('ALTER TABLE carreras ADD COLUMN de_adelanto INTEGER NOT NULL DEFAULT 0');
            final filas = await db.query('carreras', where: "medio_pago = 'Adelanto' AND cliente_id IS NOT NULL", orderBy: 'fecha_hora, id');
            for (final f in filas) {
              final medio = await _medioSiguienteAdelanto(db, f['cliente_id'] as int);
              await db.update('carreras', {'de_adelanto': 1, 'medio_pago': medio}, where: 'id = ?', whereArgs: [f['id']]);
            }
            await db.execute("UPDATE carreras SET medio_pago = 'Efectivo' WHERE medio_pago = 'Adelanto'");
          }
          if (viejo < 8) {
            // v8: cobros parciales. La parte cobrada de una carrera queda como fila aparte (parte = 1, no cuenta como
            // carrera nueva) y la original conserva lo que falta por cobrar.
            await db.execute('ALTER TABLE carreras ADD COLUMN parte INTEGER NOT NULL DEFAULT 0');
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
          await _crearTablasClientes(db);
          await db.execute('''
            CREATE TABLE carreras(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              turno_id INTEGER NOT NULL REFERENCES turnos(id) ON DELETE CASCADE,
              monto REAL NOT NULL CHECK (monto > 0),
              fecha_hora TEXT NOT NULL,
              medio_pago TEXT NOT NULL DEFAULT 'Efectivo',
              cliente_id INTEGER REFERENCES clientes(id) ON DELETE SET NULL,
              pagada INTEGER NOT NULL DEFAULT 1,
              en_cuenta INTEGER NOT NULL DEFAULT 1,
              cliente_txt TEXT,
              pasajero TEXT,
              origen TEXT,
              destino TEXT,
              de_adelanto INTEGER NOT NULL DEFAULT 0,
              parte INTEGER NOT NULL DEFAULT 0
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

  /// Carreras que se le anotan a un cliente directamente en su cuenta (v4), con o sin pago.
  static Future<void> _crearCarrerasCliente(Database db) async {
    await db.execute('''
      CREATE TABLE carreras_cliente(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cliente_id INTEGER NOT NULL REFERENCES clientes(id) ON DELETE CASCADE,
        monto REAL NOT NULL CHECK (monto > 0),
        fecha_hora TEXT NOT NULL,
        pagada INTEGER NOT NULL DEFAULT 0,
        medio TEXT
      )''');
    await db.execute('CREATE INDEX idx_carreras_cliente2 ON carreras_cliente(cliente_id)');
  }

  /// Clientes y sus pagos/adelantos (v3).
  static Future<void> _crearTablasClientes(Database db) async {
    await db.execute('''
      CREATE TABLE clientes(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        telefono TEXT,
        nota TEXT,
        creado TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE pagos_cliente(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cliente_id INTEGER NOT NULL REFERENCES clientes(id) ON DELETE CASCADE,
        monto REAL NOT NULL CHECK (monto > 0),
        medio TEXT NOT NULL DEFAULT 'Efectivo',
        nota TEXT,
        fecha_hora TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX idx_pagos_cliente ON pagos_cliente(cliente_id)');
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

  /// Registra una carrera.
  ///
  /// Si es de un cliente ([clienteId]):
  /// - [pagada] true: la pagó ahora con [medio] y suma a los ingresos.
  /// - [pagada] false: se descuenta de su adelanto si le alcanza (suma a los ingresos);
  ///   si no, queda PENDIENTE de cobro y no suma a los ingresos hasta que pague.
  Future<int> agregarCarrera(int turnoId, double monto,
      [String medio = 'Efectivo', int? clienteId, bool pagada = true, DetallesCarrera detalles = DetallesCarrera.vacio]) async {
    if (monto <= 0) throw ArgumentError('Monto inválido');
    return _db.transaction((txn) async {
      await _exigirTurnoAbierto(txn, turnoId);
      var medioFinal = mediosPago.contains(medio) ? medio : 'Otro';
      var cobrada = true;
      var deAdelanto = false;
      String? nombre;
      if (clienteId != null) {
        final n = await txn.query('clientes', columns: ['nombre'], where: 'id = ?', whereArgs: [clienteId]);
        if (n.isEmpty) throw StateError('El cliente ya no existe.');
        nombre = n.first['nombre'] as String;
        if (!pagada) {
          if (await _disponible(txn, clienteId) + 0.0001 >= monto) {
            medioFinal = await _medioSiguienteAdelanto(txn, clienteId);
            deAdelanto = true;
          } else {
            medioFinal = medioCuenta;
            cobrada = false;
          }
        }
      }
      return txn.insert('carreras', {
        'turno_id': turnoId,
        'monto': monto,
        'fecha_hora': LimaTime.ahoraTexto(),
        'medio_pago': medioFinal,
        'cliente_id': clienteId,
        'cliente_txt': nombre,
        'pagada': cobrada ? 1 : 0,
        'de_adelanto': deAdelanto ? 1 : 0,
        'en_cuenta': 1,
        'pasajero': detalles.pasajero,
        'origen': detalles.origen,
        'destino': detalles.destino,
      });
    });
  }

  /// No se puede limpiar/eliminar cuentas mientras haya carreras sin cobrar ([clienteId] null = todos los clientes).
  Future<void> _exigirSinPendientes(DatabaseExecutor db, int? clienteId) async {
    final r = await db.rawQuery(
        'SELECT COUNT(*) AS n FROM carreras WHERE cliente_id ${clienteId == null ? 'IS NOT NULL' : '= ?'} AND en_cuenta = 1 AND pagada = 0',
        [if (clienteId != null) clienteId]);
    if ((r.first['n'] as int) > 0) {
      throw StateError('Hay carreras pendientes de cobro. Cóbralas antes de limpiar.');
    }
  }

  /// Adelanto disponible del cliente: adelantos recibidos − carreras que se descontaron de ellos.
  Future<double> _disponible(DatabaseExecutor db, int clienteId) async {
    final r = await db.rawQuery('''
      SELECT COALESCE((SELECT SUM(monto) FROM pagos_cliente WHERE cliente_id = ?), 0)
           - COALESCE((SELECT SUM(monto) FROM carreras
                       WHERE cliente_id = ? AND en_cuenta IN (1, 2) AND pagada = 1 AND de_adelanto = 1), 0) AS d''',
        [clienteId, clienteId]);
    return (r.first['d'] as num).toDouble();
  }

  /// Medio del adelanto del que se descontará la próxima carrera: los adelantos se gastan del más antiguo al más nuevo
  /// (si adelantó S/20 en efectivo y S/30 por Yape, las primeras carreras salen como Efectivo y luego como Yape).
  static Future<String> _medioSiguienteAdelanto(DatabaseExecutor db, int clienteId) async {
    final r = await db.rawQuery(
        'SELECT COALESCE(SUM(monto), 0) AS u FROM carreras WHERE cliente_id = ? AND en_cuenta IN (1, 2) AND pagada = 1 AND de_adelanto = 1',
        [clienteId]);
    final usado = (r.first['u'] as num).toDouble();
    final pagos = await db.query('pagos_cliente', where: 'cliente_id = ?', whereArgs: [clienteId], orderBy: 'fecha_hora, id');
    var acum = 0.0;
    for (final p in pagos) {
      acum += (p['monto'] as num).toDouble();
      if (usado + 0.0001 < acum) return p['medio'] as String;
    }
    return pagos.isEmpty ? 'Efectivo' : pagos.last['medio'] as String;
  }

  /// Con un adelanto nuevo se cobran, de la más antigua a la más nueva, las carreras pendientes que alcancen.
  Future<void> _aplicarAdelanto(DatabaseExecutor db, int clienteId) async {
    var disp = await _disponible(db, clienteId);
    final pend = await db.query('carreras',
        where: 'cliente_id = ? AND en_cuenta = 1 AND pagada = 0', whereArgs: [clienteId], orderBy: 'fecha_hora, id');
    for (final c in pend) {
      final m = (c['monto'] as num).toDouble();
      if (disp + 0.0001 < m) break;
      final medio = await _medioSiguienteAdelanto(db, clienteId);
      await db.update('carreras', {'pagada': 1, 'de_adelanto': 1, 'medio_pago': medio}, where: 'id = ?', whereArgs: [c['id']]);
      disp -= m;
    }
  }

  /// Corrige monto (y medio, solo en carreras sin cliente: las de cliente se corrigen desde su cuenta).
  Future<void> corregirCarrera(int id, double monto, [String medio = 'Efectivo', DetallesCarrera? detalles]) async {
    if (monto <= 0) throw ArgumentError('Monto inválido');
    await _exigirCarreraDeHoy(id);
    await _db.rawUpdate(
      'UPDATE carreras SET monto = ?, medio_pago = CASE WHEN cliente_id IS NULL AND cliente_txt IS NULL THEN ? ELSE medio_pago END WHERE id = ?',
      [monto, mediosPago.contains(medio) ? medio : 'Otro', id],
    );
    if (detalles != null) await _guardarDetalles(id, detalles);
  }

  Future<void> _guardarDetalles(int id, DetallesCarrera d) => _db.update(
        'carreras', {'pasajero': d.pasajero, 'origen': d.origen, 'destino': d.destino},
        where: 'id = ?', whereArgs: [id]);

  /// Una carrera con el nombre de su cliente (para el comprobante).
  Future<Carrera?> carreraPorId(int id) async {
    final r = await _db.rawQuery(
        'SELECT c.*, COALESCE(cl.nombre, c.cliente_txt) AS cliente_nombre FROM carreras c LEFT JOIN clientes cl ON cl.id = c.cliente_id WHERE c.id = ?',
        [id]);
    return r.isEmpty ? null : Carrera.fromMap(r.first);
  }

  /// Corrige una carrera PENDIENTE de la cuenta de un cliente: monto y si ya pagó (con qué medio).
  /// Al marcarla pagada, suma a los ingresos del día al que pertenece. Las ya pagadas no se pueden corregir.
  Future<void> corregirCarreraCuenta(int id, double monto, {required bool pagada, String? medio, DetallesCarrera? detalles}) async {
    if (monto <= 0) throw ArgumentError('Monto inválido');
    await _exigirPendiente(id);
    final actual = await _db.query('carreras', columns: ['medio_pago', 'de_adelanto', 'pagada'], where: 'id = ?', whereArgs: [id]);
    final eraAdelanto = actual.isNotEmpty && actual.first['de_adelanto'] == 1 && actual.first['pagada'] == 1;
    final String m;
    var deAdelanto = false;
    if (!pagada) {
      m = medioCuenta;
    } else {
      m = mediosPago.contains(medio) ? medio! : (eraAdelanto ? actual.first['medio_pago'] as String : 'Efectivo');
      // Si sigue pagada con el mismo medio, conserva que se descontó del adelanto.
      deAdelanto = eraAdelanto && m == actual.first['medio_pago'];
    }
    await _db.update('carreras', {'monto': monto, 'pagada': pagada ? 1 : 0, 'medio_pago': m, 'de_adelanto': deAdelanto ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
    if (detalles != null) await _guardarDetalles(id, detalles);
  }

  /// El cliente paga carreras pendientes con [medio]. Devuelve el total cobrado.
  /// - [ids]: solo esas carreras (null = todas las pendientes del cliente).
  /// - [monto]: lo que realmente pagó (null = todo lo seleccionado). Si es menos, se cobran las carreras de la más antigua
  ///   a la más nueva y la última que no alcance se divide: la parte pagada pasa a ingresos de su día y el resto sigue
  ///   pendiente (por ejemplo, una carrera de S/4 con un pago de S/2 queda como S/2 cobrados y S/2 por cobrar).
  Future<CobroRealizado> cobrarPendientes(int clienteId, String medio, {List<int>? ids, double? monto}) async {
    double r2(double v) => (v * 100).round() / 100;
    final medioFinal = mediosPago.contains(medio) ? medio : 'Otro';
    final pagadas = <int>[];
    final cobro = await _db.transaction((txn) async {
      final todas = await txn.query('carreras',
          where: 'cliente_id = ? AND en_cuenta = 1 AND pagada = 0', whereArgs: [clienteId], orderBy: 'fecha_hora, id');
      final filas = ids == null ? todas : todas.where((f) => ids.contains(f['id'])).toList();
      if (filas.isEmpty) throw StateError('No hay carreras pendientes para cobrar.');
      final total = r2(filas.fold(0.0, (a, f) => a + (f['monto'] as num).toDouble()));
      final pago = r2(monto ?? total);
      if (pago <= 0) throw StateError('El monto debe ser mayor a cero.');
      if (pago > total + 0.001) throw StateError('El monto no puede ser mayor a lo pendiente (${total.toStringAsFixed(2)}).');
      var resto = pago;
      for (final f in filas) {
        if (resto <= 0.001) break;
        final m = (f['monto'] as num).toDouble();
        if (resto + 0.001 >= m) {
          await txn.update('carreras', {'pagada': 1, 'medio_pago': medioFinal}, where: 'id = ?', whereArgs: [f['id']]);
          pagadas.add(f['id'] as int);
          resto = r2(resto - m);
        } else {
          // Pago parcial: se separa lo cobrado y la carrera conserva lo que falta.
          final copia = Map<String, Object?>.of(f)
            ..remove('id')
            ..['monto'] = resto
            ..['pagada'] = 1
            ..['medio_pago'] = medioFinal
            ..['de_adelanto'] = 0
            ..['parte'] = 1;
          pagadas.add(await txn.insert('carreras', copia));
          await txn.update('carreras', {'monto': r2(m - resto)}, where: 'id = ?', whereArgs: [f['id']]);
          resto = 0;
        }
      }
      return pago;
    });
    final debe = await _db.rawQuery(
        'SELECT COALESCE(SUM(monto), 0) AS t FROM carreras WHERE cliente_id = ? AND en_cuenta = 1 AND pagada = 0', [clienteId]);
    return CobroRealizado(
      clienteId: clienteId,
      medio: medioFinal,
      total: cobro,
      carreraIds: pagadas,
      pendiente: (debe.first['t'] as num).toDouble(),
      fechaHora: LimaTime.ahoraTexto(),
    );
  }

  /// Carreras por id, con el nombre del cliente (para el comprobante de un cobro).
  Future<List<Carrera>> carrerasPorIds(List<int> ids) async {
    final l = <Carrera>[];
    for (final id in ids) {
      final c = await carreraPorId(id);
      if (c != null) l.add(c);
    }
    l.sort((a, b) => a.fechaHora.compareTo(b.fechaHora));
    return l;
  }

  /// Deshace un cobro hecho por error: la carrera de un cliente vuelve a pendiente y sale de los ingresos de su día
  /// (de cualquier día). No aplica a las cubiertas con adelanto: esas se corrigen quitando o cambiando el adelanto.
  Future<void> deshacerCobro(int id) async {
    await _db.transaction((txn) async {
      final r = await txn.query('carreras', where: 'id = ?', whereArgs: [id]);
      if (r.isEmpty) throw StateError('La carrera ya no existe.');
      final f = r.first;
      if (f['cliente_id'] == null || f['en_cuenta'] != 1) throw StateError('Esta carrera ya no está en la cuenta de un cliente.');
      if (f['pagada'] != 1) throw StateError('Esta carrera ya está pendiente de cobro.');
      if (f['de_adelanto'] == 1) {
        throw StateError('Esta carrera se pagó con el adelanto del cliente, no se puede deshacer. Elimina o cambia el adelanto.');
      }
      if (f['parte'] == 1) {
        // Era una parte cobrada de una carrera: vuelve a sumarse a lo que faltaba de esa carrera.
        final resto = await txn.query('carreras',
            where: 'cliente_id = ? AND turno_id = ? AND fecha_hora = ? AND pagada = 0 AND parte = 0 AND en_cuenta = 1',
            whereArgs: [f['cliente_id'], f['turno_id'], f['fecha_hora']]);
        if (resto.isNotEmpty) {
          final suma = ((resto.first['monto'] as num).toDouble() + (f['monto'] as num).toDouble()) * 100;
          await txn.update('carreras', {'monto': suma.round() / 100}, where: 'id = ?', whereArgs: [resto.first['id']]);
          await txn.delete('carreras', where: 'id = ?', whereArgs: [id]);
          return;
        }
      }
      await txn.update('carreras', {'pagada': 0, 'medio_pago': medioCuenta, 'de_adelanto': 0, 'parte': 0},
          where: 'id = ?', whereArgs: [id]);
    });
  }

  /// Elimina la carrera de los movimientos del día (y de los ingresos). Solo las de hoy: las de días anteriores no se tocan.
  Future<void> eliminarCarrera(int id) async {
    await _exigirCarreraDeHoy(id);
    await _db.delete('carreras', where: 'id = ?', whereArgs: [id]);
  }

  /// Elimina una carrera de la cuenta de un cliente que AÚN NO SE COBRÓ (de cualquier día): desaparece también de los
  /// movimientos del día. Como no era ingreso, los ingresos no cambian. Las pagadas no se pueden borrar una por una.
  Future<void> eliminarCarreraPendiente(int id) async {
    await _exigirPendiente(id);
    await _db.delete('carreras', where: 'id = ?', whereArgs: [id]);
  }

  /// Solo las carreras de cliente sin cobrar se pueden corregir o eliminar una por una.
  /// Las pagadas ya son ingresos registrados: solo se pueden quitar de la cuenta con "Limpiar cuenta".
  Future<void> _exigirPendiente(int id) async {
    final r = await _db.query('carreras', columns: ['pagada', 'cliente_id'], where: 'id = ?', whereArgs: [id]);
    if (r.isEmpty) throw StateError('La carrera ya no existe.');
    if (r.first['cliente_id'] == null || r.first['pagada'] == 1) {
      throw StateError('Esta carrera ya está pagada y no se puede modificar ni borrar una por una, porque ya es un ingreso registrado. '
          'Para reiniciar la cuenta usa "Limpiar cuenta": los ingresos no cambian.');
    }
  }

  /// Las carreras de días anteriores no se pueden corregir ni borrar, para no alterar los ingresos de ese día.
  Future<void> _exigirCarreraDeHoy(int id) async {
    final r = await _db.rawQuery('SELECT t.fecha FROM carreras c JOIN turnos t ON t.id = c.turno_id WHERE c.id = ?', [id]);
    if (r.isNotEmpty && r.first['fecha'] != LimaTime.hoy()) {
      throw StateError('Esta carrera es de un día anterior y ya no se puede modificar, para no alterar los ingresos.');
    }
  }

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
    final c = await _db.rawQuery('''
      SELECT c.*, COALESCE(cl.nombre, c.cliente_txt) AS cliente_nombre FROM carreras c
      LEFT JOIN clientes cl ON cl.id = c.cliente_id
      WHERE c.turno_id = ? ORDER BY c.fecha_hora''', [t.id]);
    final g = await _db.query('gastos', where: 'turno_id = ?', whereArgs: [t.id], orderBy: 'fecha_hora');
    return ResumenTurno(t, c.map(Carrera.fromMap).toList(), g.map(Gasto.fromMap).toList());
  }

  Future<List<TurnoLite>> historial() async {
    await cerrarTurnosVencidos(); // un turno que quedó abierto se cierra a las 23:59 de su día
    final r = await _db.rawQuery('''
      SELECT t.*,
        COALESCE((SELECT SUM(monto) FROM carreras WHERE turno_id = t.id AND pagada = 1), 0) AS ingresos,
        COALESCE((SELECT SUM(monto) FROM gastos WHERE turno_id = t.id), 0) AS egresos,
        (SELECT COUNT(*) FROM carreras WHERE turno_id = t.id AND pagada = 1 AND parte = 0) AS n
      FROM turnos t ORDER BY t.fecha DESC''');
    return r
        .map((m) => TurnoLite(Turno.fromMap(m), (m['ingresos'] as num).toDouble(), (m['egresos'] as num).toDouble(),
            m['n'] as int))
        .toList();
  }

  /// Carreras y total por medio de pago entre dos fechas (yyyy-MM-dd, inclusive).
  Future<Map<String, ({int carreras, double total})>> mediosPagoEntre(String desde, String hasta) async {
    final r = await _db.rawQuery('''
      SELECT c.medio_pago AS medio, SUM(CASE WHEN c.parte = 0 THEN 1 ELSE 0 END) AS n, SUM(c.monto) AS total
      FROM carreras c JOIN turnos t ON t.id = c.turno_id
      WHERE t.fecha >= ? AND t.fecha <= ? AND c.pagada = 1
      GROUP BY c.medio_pago''', [desde, hasta]);
    return {for (final m in r) m['medio'] as String: (carreras: m['n'] as int, total: (m['total'] as num).toDouble())};
  }

  /// Ganancia por día de los últimos [dias] días (incluye hoy). Días sin turno = 0.
  Future<List<GananciaDia>> gananciaPorDia(int dias) async {
    final hoy = LimaTime.now();
    final inicio = DateTime(hoy.year, hoy.month, hoy.day).subtract(Duration(days: dias - 1));
    final r = await _db.rawQuery('''
      SELECT t.fecha,
        COALESCE((SELECT SUM(monto) FROM carreras WHERE turno_id = t.id AND pagada = 1), 0) AS ingresos,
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
  /// [extras]: datos que no están en SQLite (tema, foto) y que también deben viajar en el respaldo.
  Future<String> exportarJson({Map<String, Object?>? extras}) async {
    final data = {
      'formato': formatoRespaldo,
      'exportado': LimaTime.ahoraTexto(),
      'usuario': await _db.query('usuario'),
      'turnos': await _db.query('turnos'),
      'clientes': await _db.query('clientes'),
      'pagos_cliente': await _db.query('pagos_cliente'),
      'carreras': await _db.query('carreras'),
      'gastos': await _db.query('gastos'),
      'ajustes': await _db.query('ajustes'),
      if (extras != null && extras.isNotEmpty) 'extras': extras,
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
        ((d[k] as List?) ?? const []).map((e) => Map<String, Object?>.from(e as Map)).toList();
    final usuario = lista('usuario'), turnos = lista('turnos'), carreras = lista('carreras');
    final gastos = lista('gastos'), ajustes = lista('ajustes');
    final clientes = lista('clientes'), pagosCliente = lista('pagos_cliente'); // respaldos viejos no los traen
    // Se valida el usuario creando el modelo (lanza error si faltan campos).
    for (final u in usuario) {
      Usuario.fromMap(u);
    }
    await _db.transaction((txn) async {
      for (final t in ['pagos_cliente', 'gastos', 'carreras', 'clientes', 'turnos', 'usuario', 'ajustes']) {
        await txn.delete(t);
      }
      for (final r in usuario) {
        await txn.insert('usuario', r);
      }
      for (final r in turnos) {
        await txn.insert('turnos', r);
      }
      for (final r in clientes) {
        await txn.insert('clientes', r);
      }
      for (final r in carreras) {
        // Respaldos viejos: las carreras "A cuenta" estaban sin cobrar.
        if (!r.containsKey('pagada') && r['medio_pago'] == medioCuenta) r['pagada'] = 0;
        // Respaldos de la 1.7 a la 1.10 marcaban las carreras con adelanto con el medio "Adelanto".
        if (r['medio_pago'] == 'Adelanto') {
          r['medio_pago'] = 'Efectivo';
          r['de_adelanto'] = 1;
        }
        await txn.insert('carreras', r);
      }
      for (final r in pagosCliente) {
        await txn.insert('pagos_cliente', r);
      }
      for (final r in gastos) {
        await txn.insert('gastos', r);
      }
      for (final r in ajustes) {
        await txn.insert('ajustes', r);
      }
    });
  }

  // ───────────────────────── Clientes ─────────────────────────

  Future<int> crearCliente(String nombre, {String? telefono, String? nota}) => _db.insert('clientes', {
        'nombre': nombre.trim(),
        'telefono': _vacioANull(telefono),
        'nota': _vacioANull(nota),
        'creado': LimaTime.ahoraTexto(),
      });

  Future<void> actualizarCliente(int id, String nombre, {String? telefono, String? nota}) => _db.update(
        'clientes',
        {'nombre': nombre.trim(), 'telefono': _vacioANull(telefono), 'nota': _vacioANull(nota)},
        where: 'id = ?',
        whereArgs: [id],
      );

  /// Elimina al cliente y sus adelantos. Sus carreras se conservan en los movimientos de cada día
  /// (y los ingresos no cambian); solo salen de la cuenta.
  Future<void> eliminarCliente(int id) async {
    await _db.transaction((txn) async {
      await _exigirSinPendientes(txn, id);
      await txn.update('carreras', {'en_cuenta': 0}, where: 'cliente_id = ?', whereArgs: [id]);
      await txn.delete('clientes', where: 'id = ?', whereArgs: [id]);
    });
  }

  static String? _vacioANull(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
  /// Clientes con su saldo, ordenados por nombre. [buscar] filtra por nombre o teléfono.
  ///
  /// Saldo = adelantos − carreras descontadas del adelanto − carreras pendientes de cobro.
  /// Las carreras pagadas al momento no afectan el saldo.
  Future<List<ClienteResumen>> clientes({String buscar = ''}) async {
    final r = await _db.rawQuery('''
      SELECT cl.*,
        COALESCE((SELECT SUM(monto) FROM pagos_cliente WHERE cliente_id = cl.id), 0) AS adelantos,
        COALESCE((SELECT SUM(monto) FROM carreras WHERE cliente_id = cl.id AND en_cuenta IN (1, 2)
                  AND pagada = 1 AND de_adelanto = 1), 0) AS usado,
        COALESCE((SELECT SUM(monto) FROM carreras WHERE cliente_id = cl.id AND en_cuenta = 1 AND pagada = 0), 0) AS pendientes,
        COALESCE((SELECT SUM(monto) FROM carreras WHERE cliente_id = cl.id AND en_cuenta = 1
                  AND pagada = 1 AND de_adelanto = 0), 0) AS pagadas,
        (SELECT COUNT(*) FROM carreras WHERE cliente_id = cl.id AND en_cuenta = 1 AND parte = 0) AS n,
        (SELECT MAX(f) FROM (
           SELECT MAX(fecha_hora) AS f FROM carreras WHERE cliente_id = cl.id AND en_cuenta = 1
           UNION ALL SELECT MAX(fecha_hora) FROM pagos_cliente WHERE cliente_id = cl.id)) AS ultima
      FROM clientes cl ORDER BY cl.nombre COLLATE NOCASE''');
    final q = buscar.trim().toLowerCase();
    return [
      for (final m in r)
        if (q.isEmpty ||
            (m['nombre'] as String).toLowerCase().contains(q) ||
            ((m['telefono'] as String?) ?? '').contains(q))
          ClienteResumen(
            Cliente.fromMap(m),
            (m['adelantos'] as num).toDouble(),
            (m['usado'] as num).toDouble() + (m['pendientes'] as num).toDouble(),
            m['n'] as int,
            m['ultima'] as String?,
            pagadas: (m['pagadas'] as num).toDouble(),
            pendiente: (m['pendientes'] as num).toDouble(),
          ),
    ];
  }

  Future<ClienteResumen?> clientePorId(int id) async => (await clientes()).where((c) => c.cliente.id == id).firstOrNull;

  /// Registra un adelanto del cliente (con fecha y hora actuales). Si tenía carreras pendientes,
  /// se cobran con este adelanto, de la más antigua a la más nueva, mientras alcance.
  Future<void> agregarPagoCliente(int clienteId, double monto, String medio, String? nota) async {
    if (monto <= 0) throw ArgumentError('Monto inválido');
    await _db.transaction((txn) async {
      await txn.insert('pagos_cliente', {
        'cliente_id': clienteId,
        'monto': monto,
        'medio': mediosPago.contains(medio) ? medio : 'Otro',
        'nota': _vacioANull(nota),
        'fecha_hora': LimaTime.ahoraTexto(),
      });
      await _aplicarAdelanto(txn, clienteId);
    });
  }

  Future<void> eliminarPagoCliente(int id) => _db.delete('pagos_cliente', where: 'id = ?', whereArgs: [id]);

  /// Estado de cuenta: carreras y adelantos del cliente, lo más reciente primero.
  Future<List<MovimientoCuenta>> movimientosCliente(int clienteId) async {
    final carreras = await _db.query('carreras', where: 'cliente_id = ? AND en_cuenta = 1', whereArgs: [clienteId]);
    final pagos = await _db.query('pagos_cliente', where: 'cliente_id = ?', whereArgs: [clienteId]);
    final l = <MovimientoCuenta>[
      for (final m in carreras)
        MovimientoCuenta(
          esPago: false,
          id: m['id'] as int,
          monto: (m['monto'] as num).toDouble(),
          fechaHora: m['fecha_hora'] as String,
          pagada: (m['pagada'] as int) == 1,
          parte: ((m['parte'] as int?) ?? 0) == 1,
          medio: (m['pagada'] as int) == 1 ? m['medio_pago'] as String? : null,
          deAdelanto: (m['pagada'] as int) == 1 && (m['de_adelanto'] as int) == 1,
          detalles: DetallesCarrera(
              pasajero: m['pasajero'] as String?, origen: m['origen'] as String?, destino: m['destino'] as String?),
        ),
      for (final m in pagos)
        MovimientoCuenta(
          esPago: true,
          id: m['id'] as int,
          monto: (m['monto'] as num).toDouble(),
          fechaHora: m['fecha_hora'] as String,
          medio: m['medio'] as String?,
          nota: m['nota'] as String?,
        ),
    ];
    l.sort((a, b) => b.fechaHora.compareTo(a.fechaHora));
    return l;
  }

  /// Deja la cuenta del cliente en cero: borra sus adelantos y la saca del estado de cuenta.
  /// Las carreras NO se borran de los movimientos del día, así los ingresos no cambian.
  Future<void> limpiarCuentaCliente(int clienteId) async {
    await _db.transaction((txn) async {
      await _exigirSinPendientes(txn, clienteId);
      await txn.delete('pagos_cliente', where: 'cliente_id = ?', whereArgs: [clienteId]);
      await txn.update('carreras', {'en_cuenta': 0}, where: 'cliente_id = ?', whereArgs: [clienteId]);
    });
  }

  /// Saca de la cuenta del cliente solo las carreras ya pagadas (las pendientes se quedan). Siguen en los movimientos del
  /// día, así que los ingresos no cambian. Las que se descontaron de un adelanto (en_cuenta = 2) se ocultan pero siguen
  /// restando del adelanto, para que el saldo no cambie. Devuelve cuántas se limpiaron.
  Future<int> limpiarPagadasCliente(int clienteId) => _db.update('carreras', {'en_cuenta': 2},
      where: 'cliente_id = ? AND en_cuenta = 1 AND pagada = 1', whereArgs: [clienteId]);

  /// Borra toda la lista de clientes. Sus carreras se conservan en los movimientos del día.
  Future<void> limpiarClientes() async {
    await _db.transaction((txn) async {
      await _exigirSinPendientes(txn, null);
      await txn.update('carreras', {'en_cuenta': 0}, where: 'cliente_id IS NOT NULL');
      await txn.delete('clientes');
    });
  }

  /// Borra turnos, carreras y gastos. Se conservan el perfil, los ajustes, los clientes y sus adelantos.
  Future<void> borrarHistorial() async {
    await _db.transaction((txn) async {
      for (final t in ['gastos', 'carreras', 'turnos']) {
        await txn.delete(t);
      }
    });
  }

  /// Borra absolutamente todo (datos del usuario, turnos, carreras, gastos, clientes y ajustes).
  Future<void> borrarTodo() async {
    await _db.transaction((txn) async {
      for (final t in ['pagos_cliente', 'gastos', 'carreras', 'clientes', 'turnos', 'usuario', 'ajustes']) {
        await txn.delete(t);
      }
    });
  }
}
