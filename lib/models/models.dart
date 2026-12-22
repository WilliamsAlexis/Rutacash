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

/// Carrera de un cliente que aún no pagó (pendiente de cobro: no suma a los ingresos).
const medioCuenta = 'A cuenta';

/// Medios que se pueden graficar (las carreras pendientes no cuentan).
/// Una carrera cubierta con el adelanto de un cliente toma el medio con que ese cliente adelantó (Efectivo, Yape...).
const todosLosMedios = mediosPago;

/// Detalles adicionales de una carrera: para quién es (si no es el cliente), lugar de partida y destino.
class DetallesCarrera {
  final String? pasajero;
  final String? origen;
  final String? destino;
  const DetallesCarrera({String? pasajero, String? origen, String? destino})
      : pasajero = pasajero == null || pasajero == '' ? null : pasajero,
        origen = origen == null || origen == '' ? null : origen,
        destino = destino == null || destino == '' ? null : destino;

  static const vacio = DetallesCarrera();

  /// Limpia espacios; los campos vacíos quedan en null.
  factory DetallesCarrera.de({String? pasajero, String? origen, String? destino}) =>
      DetallesCarrera(pasajero: pasajero?.trim(), origen: origen?.trim(), destino: destino?.trim());

  bool get esVacio => pasajero == null && origen == null && destino == null;

  /// "Para: Luis · Plaza → Mercado" o null si no hay detalles.
  String? get resumen {
    if (esVacio) return null;
    final partes = <String>[
      if (pasajero != null) 'Para: $pasajero',
      if (origen != null || destino != null) '${origen ?? '?'} → ${destino ?? '?'}',
    ];
    return partes.join(' · ');
  }
}

class Carrera {
  final int id;
  final int turnoId;
  final double monto;
  final String fechaHora;
  final String medioPago;
  final int? clienteId;
  final String? clienteNombre;
  final bool pagada; // false: carrera de cliente pendiente de cobro (no suma a ingresos)
  final DetallesCarrera detalles;
  final bool deAdelanto; // se descontó del adelanto del cliente
  final bool parte; // parte ya cobrada de una carrera pagada por partes (no cuenta como carrera aparte)

  const Carrera({
    required this.id,
    required this.turnoId,
    required this.monto,
    required this.fechaHora,
    this.medioPago = 'Efectivo',
    this.clienteId,
    this.clienteNombre,
    this.pagada = true,
    this.detalles = DetallesCarrera.vacio,
    this.deAdelanto = false,
    this.parte = false,
  });

  factory Carrera.fromMap(Map<String, Object?> m) => Carrera(
        id: m['id'] as int,
        turnoId: m['turno_id'] as int,
        monto: (m['monto'] as num).toDouble(),
        fechaHora: m['fecha_hora'] as String,
        medioPago: (m['medio_pago'] as String?) ?? 'Efectivo',
        clienteId: m['cliente_id'] as int?,
        clienteNombre: m['cliente_nombre'] as String?,
        pagada: ((m['pagada'] as int?) ?? 1) == 1,
        deAdelanto: ((m['de_adelanto'] as int?) ?? 0) == 1,
        parte: ((m['parte'] as int?) ?? 0) == 1,
        detalles: DetallesCarrera(
            pasajero: m['pasajero'] as String?, origen: m['origen'] as String?, destino: m['destino'] as String?),
      );
}

const categoriasGasto = [
  'Combustible',
  'Cambio de aceite',
  'Lavado',
  'Reparación',
  'Repuestos',
  'Comida',
  'Otros',
];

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
  final String? cliente; // nombre del cliente (si la carrera es a su cuenta)
  final bool pendiente; // carrera de cliente sin cobrar
  final String? detalle; // "Para: Luis · Plaza → Mercado"
  final bool deAdelanto;
  const Movimiento({
    required this.esIngreso,
    required this.id,
    required this.monto,
    required this.fechaHora,
    required this.titulo,
    this.nota,
    this.medio,
    this.cliente,
    this.pendiente = false,
    this.detalle,
    this.deAdelanto = false,
  });
}

/// Resumen calculado de un turno.
class ResumenTurno {
  final Turno turno;
  final List<Carrera> carreras;
  final List<Gasto> gastos;

  const ResumenTurno(this.turno, this.carreras, this.gastos);

  /// Carreras que ya suman a los ingresos (las pendientes de cobro no).
  List<Carrera> get cobradas => carreras.where((c) => c.pagada).toList();
  List<Carrera> get pendientes => carreras.where((c) => !c.pagada).toList();
  double get porCobrar => pendientes.fold(0.0, (s, c) => s + c.monto);

  double get ingresos => cobradas.fold(0.0, (s, c) => s + c.monto);
  double get egresos => gastos.fold(0.0, (s, g) => s + g.monto);
  double get neto => ingresos - egresos;
  int get numCarreras => cobradas.where((c) => !c.parte).length;
  double get promedio => numCarreras == 0 ? 0 : ingresos / numCarreras;

  /// Agrupa carreras por monto: {3.0: 8, 4.0: 5}. Ordenado por monto.
  Map<double, int> get porMonto {
    final m = <double, int>{};
    for (final c in cobradas) {
      m[c.monto] = (m[c.monto] ?? 0) + 1;
    }
    final keys = m.keys.toList()..sort();
    return {for (final k in keys) k: m[k]!};
  }

  /// Carreras y monto por medio de pago: {Yape: (3, 12.0)}.
  Map<String, ({int carreras, double total})> get porMedio {
    final m = <String, ({int carreras, double total})>{};
    for (final c in cobradas) {
      final a = m[c.medioPago];
      m[c.medioPago] = (carreras: (a?.carreras ?? 0) + (c.parte ? 0 : 1), total: (a?.total ?? 0) + c.monto);
    }
    return m;
  }

  /// Movimientos mezclados, más recientes primero.
  List<Movimiento> get movimientos {
    final l = <Movimiento>[
      for (final c in carreras)
        Movimiento(
            esIngreso: true, id: c.id, monto: c.monto, fechaHora: c.fechaHora, titulo: c.parte ? 'Cobro parcial de carrera' : 'Carrera', medio: c.medioPago, cliente: c.clienteNombre, pendiente: !c.pagada, detalle: c.detalles.resumen, deAdelanto: c.deAdelanto),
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

/// Cliente o pasajero frecuente con cuenta (adelantos y carreras a su nombre).
class Cliente {
  final int id;
  final String nombre;
  final String? telefono;
  final String? nota;
  const Cliente({required this.id, required this.nombre, this.telefono, this.nota});

  factory Cliente.fromMap(Map<String, Object?> m) => Cliente(
        id: m['id'] as int,
        nombre: m['nombre'] as String,
        telefono: m['telefono'] as String?,
        nota: m['nota'] as String?,
      );
}

/// Cliente con los totales de su cuenta.
/// saldo > 0: tiene adelanto a favor · saldo < 0: te debe · 0: al día.
class ClienteResumen {
  final Cliente cliente;
  final double pagado; // adelantos y pagos recibidos
  final double consumido; // carreras descontadas del adelanto + carreras pendientes de cobro
  final int carreras;
  final String? ultimaActividad;
  final double pagadas; // carreras que pagó al momento (no afectan el saldo)
  final double pendiente; // carreras que aún no paga ni cubre su adelanto (no suman a ingresos)
  const ClienteResumen(this.cliente, this.pagado, this.consumido, this.carreras, this.ultimaActividad,
      {this.pagadas = 0, this.pendiente = 0});

  /// Carreras descontadas de su adelanto.
  double get usado => ((consumido - pendiente) * 100).round() / 100;

  /// Adelanto que todavía no se ha usado.
  double get disponible => ((pagado - usado) * 100).round() / 100;

  double get saldo => ((pagado - consumido) * 100).round() / 100;
}

/// Resultado de cobrarle carreras pendientes a un cliente (para el comprobante de pago).
class CobroRealizado {
  final int clienteId;
  final String medio;
  final double total; // lo que pagó ahora
  final List<int> carreraIds; // carreras (o partes de carrera) que quedaron pagadas con este cobro
  final double pendiente; // lo que aún debe después de este pago
  final String fechaHora;
  const CobroRealizado({
    required this.clienteId,
    required this.medio,
    required this.total,
    required this.carreraIds,
    required this.pendiente,
    required this.fechaHora,
  });
}

/// Línea del estado de cuenta de un cliente (carrera o pago).
class MovimientoCuenta {
  final bool esPago;
  final int id;
  final double monto;
  final String fechaHora;
  final String? medio;
  final String? nota;
  final bool pagada; // carreras: ¿la pagó en el momento?
  final DetallesCarrera detalles;
  final bool deAdelanto; // carreras: se descontó de su adelanto
  final bool parte; // carreras: parte cobrada de una carrera pagada por partes
  const MovimientoCuenta({
    required this.esPago,
    required this.id,
    required this.monto,
    required this.fechaHora,
    this.medio,
    this.nota,
    this.pagada = false,
    this.detalles = DetallesCarrera.vacio,
    this.deAdelanto = false,
    this.parte = false,
  });
}
