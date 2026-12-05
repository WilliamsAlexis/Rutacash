import '../utils/lima_time.dart';

enum Sexo { masculino, femenino }

extension SexoX on Sexo {
  String get etiqueta => this == Sexo.masculino ? 'Masculino' : 'Femenino';
  String get codigo => name;
  static Sexo desde(String s) => s == 'femenino' ? Sexo.femenino : Sexo.masculino;
}

/// Datos del usuario (tabla `usuario`, una sola fila).
class Usuario {
  final String nombres;
  final String apellidos;
  final Sexo sexo;
  final DateTime fechaNacimiento;

  const Usuario({
    required this.nombres,
    required this.apellidos,
    required this.sexo,
    required this.fechaNacimiento,
  });

  String get nombreCompleto => '$nombres $apellidos';
  String get primerNombre => nombres.split(' ').first;

  Map<String, Object?> toMap() => {
        'id': 1,
        'nombres': nombres,
        'apellidos': apellidos,
        'sexo': sexo.codigo,
        'fecha_nacimiento': LimaTime.diaDe(fechaNacimiento),
      };

  factory Usuario.fromMap(Map<String, Object?> m) => Usuario(
        nombres: m['nombres'] as String,
        apellidos: m['apellidos'] as String,
        sexo: SexoX.desde(m['sexo'] as String),
        fechaNacimiento: LimaTime.parseDia(m['fecha_nacimiento'] as String),
      );
}

/// Turno diario (tabla `turnos`). Hay máximo uno por fecha (UNIQUE).
class Turno {
  final int id;
  final String fecha; // yyyy-MM-dd
  final String horaApertura; // yyyy-MM-dd HH:mm:ss
  final String? horaCierre;

  const Turno({required this.id, required this.fecha, required this.horaApertura, this.horaCierre});

  bool get abierto => horaCierre == null;

  factory Turno.fromMap(Map<String, Object?> m) => Turno(
        id: m['id'] as int,
        fecha: m['fecha'] as String,
        horaApertura: m['hora_apertura'] as String,
        horaCierre: m['hora_cierre'] as String?,
      );
}

/// Medios de pago de una carrera.
const mediosPago = ['Efectivo', 'Yape', 'Plin', 'Otro'];

class Carrera {
  final int id;
  final int turnoId;
  final double monto;
  final String fechaHora;
  final String medioPago;

  const Carrera({
    required this.id,
    required this.turnoId,
    required this.monto,
    required this.fechaHora,
    this.medioPago = 'Efectivo',
  });

  factory Carrera.fromMap(Map<String, Object?> m) => Carrera(
        id: m['id'] as int,
        turnoId: m['turno_id'] as int,
        monto: (m['monto'] as num).toDouble(),
        fechaHora: m['fecha_hora'] as String,
        medioPago: (m['medio_pago'] as String?) ?? 'Efectivo',
      );
}

const categoriasGasto = ['Combustible', 'Reparación', 'Repuestos', 'Comida', 'Otros'];

class Gasto {
  final int id;
  final int turnoId;
  final double monto;
  final String categoria;
  final String? nota;
  final String fechaHora;

  const Gasto({
    required this.id,
    required this.turnoId,
    required this.monto,
    required this.categoria,
    this.nota,
    required this.fechaHora,
  });

  factory Gasto.fromMap(Map<String, Object?> m) => Gasto(
        id: m['id'] as int,
        turnoId: m['turno_id'] as int,
        monto: (m['monto'] as num).toDouble(),
        categoria: m['categoria'] as String,
        nota: m['nota'] as String?,
        fechaHora: m['fecha_hora'] as String,
      );
}

/// Un movimiento de la lista del turno (ingreso o egreso) para mostrar mezclados por hora.
class Movimiento {
  final bool esIngreso;
  final int id;
  final double monto;
  final String fechaHora;
  final String titulo;
  final String? nota;
  final String? medio; // solo ingresos
  const Movimiento({
    required this.esIngreso,
    required this.id,
    required this.monto,
    required this.fechaHora,
    required this.titulo,
    this.nota,
    this.medio,
  });
}

/// Resumen calculado de un turno.
class ResumenTurno {
  final Turno turno;
  final List<Carrera> carreras;
  final List<Gasto> gastos;

  const ResumenTurno(this.turno, this.carreras, this.gastos);

  double get ingresos => carreras.fold(0.0, (s, c) => s + c.monto);
  double get egresos => gastos.fold(0.0, (s, g) => s + g.monto);
  double get neto => ingresos - egresos;
  int get numCarreras => carreras.length;
  double get promedio => carreras.isEmpty ? 0 : ingresos / carreras.length;

  /// Agrupa carreras por monto: {3.0: 8, 4.0: 5}. Ordenado por monto.
  Map<double, int> get porMonto {
    final m = <double, int>{};
    for (final c in carreras) {
      m[c.monto] = (m[c.monto] ?? 0) + 1;
    }
    final keys = m.keys.toList()..sort();
    return {for (final k in keys) k: m[k]!};
  }

  /// Carreras y monto por medio de pago: {Yape: (3, 12.0)}.
  Map<String, ({int carreras, double total})> get porMedio {
    final m = <String, ({int carreras, double total})>{};
    for (final c in carreras) {
      final a = m[c.medioPago];
      m[c.medioPago] = (carreras: (a?.carreras ?? 0) + 1, total: (a?.total ?? 0) + c.monto);
    }
    return m;
  }

  /// Movimientos mezclados, más recientes primero.
  List<Movimiento> get movimientos {
    final l = <Movimiento>[
      for (final c in carreras)
        Movimiento(
            esIngreso: true, id: c.id, monto: c.monto, fechaHora: c.fechaHora, titulo: 'Carrera', medio: c.medioPago),
      for (final g in gastos)
        Movimiento(esIngreso: false, id: g.id, monto: g.monto, fechaHora: g.fechaHora, titulo: g.categoria, nota: g.nota),
    ];
    l.sort((a, b) => b.fechaHora.compareTo(a.fechaHora));
    return l;
  }
}

/// Ganancia neta de un día (para gráficos de semana/mes).
class GananciaDia {
  final DateTime dia;
  final double ingresos;
  final double egresos;
  const GananciaDia(this.dia, this.ingresos, this.egresos);
  double get neto => ingresos - egresos;
}
