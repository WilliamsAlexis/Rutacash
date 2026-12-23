import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../models/models.dart';
import '../utils/comprobante.dart';
import '../widgets/aviso_carrera.dart';
import '../utils/formatters.dart';
import '../utils/estado_cuenta_imagen.dart';
import '../utils/lima_time.dart';
import '../widgets/clientes_widgets.dart';
import '../widgets/dialogs.dart';
import '../widgets/glass_card.dart';
import '../theme/tipografia.dart';

/// Lista de clientes/pasajeros con su saldo (adelanto a favor o deuda).
class ClientesScreen extends StatefulWidget {
  const ClientesScreen({super.key});
  @override
  State<ClientesScreen> createState() => _ClientesScreenState();
}

class _ClientesScreenState extends State<ClientesScreen> {
  String _q = '';
  Future<List<ClienteResumen>>? _futuro;
  int _rev = -1;
  String _qCargado = '';

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = paletaDe(context);
    if (_futuro == null || _rev != s.revision || _qCargado != _q) {
      _rev = s.revision;
      _qCargado = _q;
      _futuro = s.db.clientes(buscar: _q);
    }
    return FutureBuilder<List<ClienteResumen>>(
      future: _futuro,
      builder: (context, snap) {
        final lista = snap.data ?? const <ClienteResumen>[];
        final porCobrar = lista.where((c) => c.saldo < 0).fold(0.0, (a, c) => a - c.saldo);
        final aFavor = lista.where((c) => c.saldo > 0).fold(0.0, (a, c) => a + c.saldo);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
          children: [
            Text('Clientes', style: Theme.of(context).textTheme.headlineMedium),
            Text('Pasajeros con cuenta: adelantos y carreras a su nombre', style: TextStyle(color: p.textoSuave)),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _Total('Por cobrar', porCobrar, p.egreso, Icons.arrow_circle_up)),
              const SizedBox(width: 10),
              Expanded(child: _Total('Adelantos vigentes', aFavor, p.ingreso, Icons.savings_outlined)),
            ]),
            const SizedBox(height: 12),
            NeonButton(
              label: 'Nuevo cliente',
              icon: Icons.person_add,
              height: 58,
              fontSize: 20,
              onPressed: () async {
                final id = await formularioCliente(context);
                if (id != null && context.mounted) {
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetalleClienteScreen(clienteId: id)));
                }
              },
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Buscar cliente'),
              onChanged: (v) => setState(() => _q = v),
            ),
            const SizedBox(height: 12),
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
            if (snap.hasData && lista.isEmpty)
              GlassCard(
                child: Row(children: [
                  Icon(Icons.groups_outlined, color: p.textoSuave),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _q.isEmpty
                          ? 'Aún no tienes clientes. Crea uno para llevar su cuenta: adelantos, carreras y pagos.'
                          : 'No se encontró "$_q".',
                      style: TextStyle(color: p.textoSuave),
                    ),
                  ),
                ]),
              ),
            for (final c in lista)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GlassCard(
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => DetalleClienteScreen(clienteId: c.cliente.id))),
                  child: Row(children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: p.acento.withValues(alpha: 0.2),
                      child: Text(c.cliente.nombre[0].toUpperCase(),
                          style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 22, color: p.acento)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.cliente.nombre, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                        Text(
                          '${c.carreras} ${c.carreras == 1 ? 'carrera' : 'carreras'}'
                          '${c.cliente.telefono != null ? ' · ${c.cliente.telefono}' : ''}',
                          style: TextStyle(color: p.textoSuave, fontSize: 12),
                        ),
                      ]),
                    ),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(
                        c.saldo == 0 ? 'S/ 0' : soles(c.saldo.abs()),
                        style: TextStyle(
                            fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 22, color: estadoSaldo(c, context).color),
                      ),
                      Text(c.saldo > 0 ? 'a favor' : (c.saldo < 0 ? 'te debe' : 'al día'),
                          style: TextStyle(color: p.textoSuave, fontSize: 11)),
                    ]),
                  ]),
                ),
              ),
            if (snap.hasData && _q.isEmpty && lista.isNotEmpty) ...[
              const SizedBox(height: 8),
              NeonButton(
                label: 'Limpiar lista de clientes',
                icon: Icons.delete_sweep,
                outlined: true,
                color: p.egreso,
                height: 52,
                fontSize: 18,
                onPressed: () async {
                  final debe = lista.where((x) => x.pendiente > 0).toList();
                  if (debe.isNotEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text('No puedes limpiar la lista: ${debe.length} ${debe.length == 1 ? 'cliente tiene' : 'clientes tienen'} carreras pendientes de cobro (${debe.map((x) => x.cliente.nombre).join(', ')}).')));
                    return;
                  }
                  final a = await confirmar(context,
                      titulo: 'Limpiar lista de clientes',
                      mensaje: 'Se eliminarán TODOS tus clientes con sus adelantos y estados de cuenta. '
                          'Las carreras NO se borran de los movimientos del día, así tus ingresos no cambian.',
                      aceptar: 'Continuar',
                      peligro: true,
                      estado: s,
                      total: true);
                  if (!a || !context.mounted) return;
                  final b = await confirmar(context,
                      titulo: '¿Seguro?',
                      mensaje: 'Esta acción no se puede deshacer. Si quieres conservar algo, comparte antes el estado de cuenta de cada cliente.',
                      aceptar: 'Sí, limpiar todo',
                      peligro: true);
                  if (!b) return;
                  await s.db.limpiarClientes();
                  await s.cambioClientes();
                },
              ),
            ],
          ],
        );
      },
    );
  }
}

class _Total extends StatelessWidget {
  const _Total(this.titulo, this.valor, this.color, this.icono);
  final String titulo;
  final double valor;
  final Color color;
  final IconData icono;
  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icono, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(child: Text(titulo, style: TextStyle(color: p.textoSuave, fontSize: 12))),
        ]),
        const SizedBox(height: 4),
        NumeroAnimado(valor: valor, formato: soles, color: color),
      ]),
    );
  }
}

/// Cuenta de un cliente: saldo, carreras (pagadas o no), adelantos, y botón para compartir en imagen.
class DetalleClienteScreen extends StatefulWidget {
  const DetalleClienteScreen({super.key, required this.clienteId});
  final int clienteId;
  @override
  State<DetalleClienteScreen> createState() => _DetalleClienteScreenState();
}

class _DetalleClienteScreenState extends State<DetalleClienteScreen> {
  Future<(ClienteResumen?, List<MovimientoCuenta>)>? _futuro;
  int _rev = -1;

  Future<(ClienteResumen?, List<MovimientoCuenta>)> _cargar(AppState s) async =>
      (await s.db.clientePorId(widget.clienteId), await s.db.movimientosCliente(widget.clienteId));

  void _aviso(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));


  Future<void> _seguro(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (mounted) _aviso(e is StateError ? e.message : 'Ocurrió un error: $e');
    }
  }

  Future<void> _agregarCarrera(AppState s, ClienteResumen c) async {
    // La carrera se anota en los movimientos de hoy: hace falta tener el día abierto.
    if (!s.puedeRegistrar) {
      _aviso(s.turnoHoy == null
          ? 'Primero aperture su día en Inicio para agregar carreras.'
          : 'El día está cerrado. Reábrelo en Inicio para agregar carreras.');
      return;
    }
    final r = await elegirCarreraCuenta(context, c.cliente.nombre);
    if (r == null) return;
    await _seguro(() async {
      final carreraId = await s.agregarCarrera(r.monto, r.medio ?? 'Efectivo', c.cliente.id, r.pagada, r.detalles);
      await s.cambioClientes();
      if (mounted) {
        mostrarAvisoCarrera(
          context,
          mensaje: 'Carrera de ${soles(r.monto)} anotada\n'
              '${r.pagada ? 'pagada (${r.medio})' : 'se descuenta del adelanto o queda pendiente'}',
          onComprobante: () => compartirComprobante(context, carreraId),
        );
      }
    });
  }

  Future<void> _corregir(AppState s, MovimientoCuenta m) async {
    final r = await corregirCarreraCuenta(context, m);
    if (r == null) return;
    await _seguro(() async {
      await s.db.corregirCarreraCuenta(m.id, r.monto, pagada: r.pagada, medio: r.medio, detalles: r.detalles);
      await s.refrescar(); // los ingresos del día cambian si pasó a pagada
      await s.cambioClientes();
    });
  }

  /// Un adelanto se elimina. Una carrera solo se elimina mientras NO esté cobrada (desaparece también de los movimientos
  /// del inicio, sin afectar los ingresos). Las pagadas ya son ingresos: solo se limpian con "Limpiar cuenta".
  Future<void> _eliminar(AppState s, MovimientoCuenta m) async {
    final ok = await confirmar(context,
        titulo: m.esPago ? 'Eliminar adelanto' : 'Eliminar carrera',
        mensaje: m.esPago
            ? '¿Eliminar el adelanto de ${soles(m.monto)}? El saldo del cliente cambiará.'
            : '¿Eliminar la carrera de ${soles(m.monto)} que aún no se cobró? Se borrará de la cuenta del cliente y también de los movimientos del inicio. Tus ingresos no cambian porque todavía no contaba como ingreso.',
        aceptar: 'Eliminar',
        peligro: true,
        estado: s);
    if (!ok) return;
    await _seguro(() async {
      if (m.esPago) {
        await s.db.eliminarPagoCliente(m.id);
      } else {
        await s.db.eliminarCarreraPendiente(m.id);
      }
      await s.refrescar(); // los movimientos del inicio cambian
      await s.cambioClientes();
    });
  }

  Future<void> _cobrar(AppState s, ClienteResumen c, List<MovimientoCuenta> movs) async {
    final pendientes = movs.where((m) => !m.esPago && !m.pagada).toList();
    if (pendientes.isEmpty) {
      _aviso('No hay carreras pendientes de cobro.');
      return;
    }
    final r = await elegirCobro(context, nombre: c.cliente.nombre, pendientes: pendientes);
    if (r == null) return;
    await _seguro(() async {
      final cobro = await s.db.cobrarPendientes(c.cliente.id, r.medio, ids: r.ids, monto: r.monto);
      await s.refrescar();
      await s.cambioClientes();
      if (mounted) {
        mostrarAvisoCarrera(
          context,
          mensaje: 'Cobrado ${soles(cobro.total)} con ${r.medio}\n'
              '${cobro.pendiente > 0.001 ? 'Aún debe ${soles(cobro.pendiente)}' : 'Sin deuda de carreras'}',
          duracion: const Duration(seconds: 6),
          onComprobante: () => compartirComprobanteCobro(context, cobro, c.cliente.nombre),
        );
      }
    });
  }

  Future<void> _compartir(AppState s, ClienteResumen c, List<MovimientoCuenta> movs) async {
    final op = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(padding: EdgeInsets.all(16), child: Text('Compartir estado de cuenta (imagen)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17))),
          ListTile(
            leading: const Icon(Icons.receipt_long),
            title: const Text('Todo: adelantos y carreras'),
            onTap: () => Navigator.pop(ctx, false),
          ),
          ListTile(
            leading: const Icon(Icons.pending_actions),
            title: const Text('Solo carreras pendientes de pago'),
            onTap: () => Navigator.pop(ctx, true),
          ),
        ]),
      ),
    );
    if (op == null) return;
    await _seguro(() async {
      final png = await generarEstadoCuentaPng(c, movs, s.theme.paleta, soloPendientes: op);
      final dir = await getTemporaryDirectory();
      final nombre = c.cliente.nombre.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
      final f = File('${dir.path}/estado_cuenta_$nombre.png');
      await f.writeAsBytes(png, flush: true);
      // Abre el menú de Android: elige WhatsApp u otra app.
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], text: 'Estado de cuenta de ${c.cliente.nombre}'));
      if (await f.exists()) await f.delete(); // no dejar archivos temporales
    });
  }

  Future<void> _deshacerCobro(AppState s, MovimientoCuenta m) async {
    final ok = await confirmar(context,
        titulo: 'Deshacer cobro',
        mensaje: 'La carrera de ${soles(m.monto)} volverá a PENDIENTE de cobro y dejará de sumar a los ingresos del día en que se hizo. ¿Continuar?',
        aceptar: 'Deshacer cobro',
        peligro: true);
    if (!ok) return;
    await _seguro(() async {
      await s.db.deshacerCobro(m.id);
      await s.refrescar();
      await s.cambioClientes();
      if (mounted) _aviso('Cobro deshecho: la carrera quedó pendiente');
    });
  }

  Future<void> _limpiarPagadas(AppState s, ClienteResumen c, List<MovimientoCuenta> movs) async {
    final n = movs.where((m) => !m.esPago && m.pagada).length;
    if (n == 0) {
      _aviso('No hay carreras pagadas para limpiar.');
      return;
    }
    final ok = await confirmar(context,
        titulo: 'Limpiar carreras pagadas',
        mensaje: 'Se quitarán $n carreras pagadas de la cuenta de ${c.cliente.nombre}. Siguen en los movimientos del día, así tus ingresos no cambian. '
            'Sus adelantos, su saldo y sus carreras pendientes se mantienen.',
        aceptar: 'Limpiar pagadas');
    if (!ok) return;
    await _seguro(() async {
      final k = await s.db.limpiarPagadasCliente(c.cliente.id);
      await s.cambioClientes();
      if (mounted) _aviso('$k carreras pagadas limpiadas de la cuenta');
    });
  }

  Future<void> _limpiarCuenta(AppState s, ClienteResumen c) async {
    if (c.pendiente > 0) {
      _aviso('No puedes limpiar la cuenta: ${c.cliente.nombre} aún debe ${soles(c.pendiente)}. Cóbralo primero con "Cobrar pendientes".');
      return;
    }
    final ok = await confirmar(context,
        titulo: 'Limpiar cuenta',
        mensaje: 'Se borrará el estado de cuenta de ${c.cliente.nombre} (adelantos y carreras) para empezar desde cero. '
            'Las carreras NO se borran de los movimientos del día, así tus ingresos no cambian.',
        aceptar: 'Sí, limpiar cuenta',
        peligro: true,
        estado: s,
        total: true);
    if (!ok) return;
    await _seguro(() async {
      await s.db.limpiarCuentaCliente(c.cliente.id);
      await s.cambioClientes();
      if (mounted) _aviso('Cuenta de ${c.cliente.nombre} en cero');
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = paletaDe(context);
    if (_futuro == null || _rev != s.revision) {
      _rev = s.revision;
      _futuro = _cargar(s);
    }
    return FutureBuilder<(ClienteResumen?, List<MovimientoCuenta>)>(
      future: _futuro,
      builder: (context, snap) {
        if (!snap.hasData) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        final c = snap.data!.$1;
        if (c == null) return Scaffold(appBar: AppBar(), body: const Center(child: Text('Cliente no encontrado')));
        final movs = snap.data!.$2;
        final estado = estadoSaldo(c, context);
        return Scaffold(
          appBar: AppBar(
            title: Text(c.cliente.nombre),
            actions: [
              IconButton(
                tooltip: 'Compartir imagen',
                icon: const Icon(Icons.share),
                onPressed: () => _compartir(s, c, movs),
              ),
              PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'e') {
                    await formularioCliente(context, existente: c.cliente);
                  } else if (v == 'l') {
                    await _limpiarCuenta(s, c);
                  } else {
                    if (c.pendiente > 0) {
                      _aviso('No puedes eliminar a ${c.cliente.nombre}: aún debe ${soles(c.pendiente)}. Cóbralo primero.');
                      return;
                    }
                    final ok = await confirmar(context,
                        titulo: 'Eliminar cliente',
                        mensaje: 'Se eliminará a ${c.cliente.nombre} con todas sus carreras y adelantos. ¿Continuar?',
                        aceptar: 'Eliminar',
                        peligro: true,
                        estado: s,
                        total: true);
                    if (!ok || !context.mounted) return;
                    await s.db.eliminarCliente(c.cliente.id);
                    await s.cambioClientes();
                    if (context.mounted) Navigator.of(context).pop();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'e', child: Text('Editar cliente')),
                  PopupMenuItem(value: 'x', child: Text('Eliminar cliente')),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              GlassCard(
                glow: true,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (c.cliente.telefono != null || c.cliente.nota != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text([if (c.cliente.telefono != null) c.cliente.telefono!, if (c.cliente.nota != null) c.cliente.nota!].join(' · '),
                          style: TextStyle(color: p.textoSuave)),
                    ),
                  Text(estado.texto, style: TextStyle(color: estado.color, fontWeight: FontWeight.w700, fontSize: 16)),
                  NumeroAnimado(
                    valor: c.saldo.abs(),
                    formato: soles,
                    color: estado.color,
                    style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 54, height: 1.1),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Adelantos ${soles(c.pagado)} · Usado ${soles(c.usado)} · Pendiente de cobro ${soles(c.pendiente)} · Pagadas al momento ${soles(c.pagadas)}',
                    style: TextStyle(color: p.textoSuave, fontSize: 12.5),
                  ),
                  const SizedBox(height: 14),
                  NeonButton(
                    label: 'Agregar carrera',
                    icon: Icons.two_wheeler,
                    height: 62,
                    fontSize: 22,
                    onPressed: () => _agregarCarrera(s, c),
                  ),
                  ...[
                  const SizedBox(height: 10),
                  NeonButton(
                    label: c.pagado > 0 ? 'Agregar otro adelanto' : 'Agregar adelanto',
                    icon: Icons.add_card,
                    outlined: true,
                    height: 52,
                    fontSize: 18,
                    onPressed: () => registrarPagoCliente(context, c),
                  ),
                  ],
                  if (c.pendiente > 0) ...[
                    const SizedBox(height: 10),
                    NeonButton(
                      label: 'Cobrar carreras (pendiente ${soles(c.pendiente)})',
                      icon: Icons.price_check,
                      color: colorMedio(medioCuenta, p),
                      height: 52,
                      fontSize: 18,
                      onPressed: () => _cobrar(s, c, movs),
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 14),
              GlassCard(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                    child: Text('Estado de cuenta (${movs.length})', style: Theme.of(context).textTheme.titleMedium),
                  ),
                  if (movs.isEmpty)
                    Padding(padding: const EdgeInsets.all(10), child: Text('Sin movimientos todavía.', style: TextStyle(color: p.textoSuave))),
                  if (movs.any((m) => !m.esPago && m.pagada))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                      child: Text('Las carreras pagadas ya son ingresos: no se editan ni se borran una por una. Para reiniciar la cuenta usa "Limpiar cuenta". Las pendientes sí se pueden corregir o eliminar.',
                          style: TextStyle(color: p.textoSuave, fontSize: 12)),
                    ),
                  for (final m in movs) _FilaMovimiento(m: m, onCorregir: () => _corregir(s, m), onEliminar: () => _eliminar(s, m), onCompartir: () => compartirComprobante(context, m.id), onDeshacer: () => _deshacerCobro(s, m)),
                ]),
              ),
const SizedBox(height: 14),
              if (movs.any((m) => !m.esPago && m.pagada)) ...[
                NeonButton(
                  label: 'Limpiar carreras pagadas',
                  icon: Icons.done_all,
                  outlined: true,
                  height: 52,
                  fontSize: 18,
                  onPressed: () => _limpiarPagadas(s, c, movs),
                ),
                const SizedBox(height: 10),
              ],
              NeonButton(                label: 'Limpiar cuenta',                icon: Icons.cleaning_services,                outlined: true,                color: p.egreso,                height: 52,                fontSize: 18,                onPressed: () => _limpiarCuenta(s, c),              ),
            ],
          ),
        );
      },
    );
  }
}

class _FilaMovimiento extends StatelessWidget {
  const _FilaMovimiento({required this.m, required this.onCorregir, required this.onEliminar, required this.onCompartir, required this.onDeshacer});
  final VoidCallback onCompartir;
  final VoidCallback onDeshacer;

  final MovimientoCuenta m;
  final VoidCallback onCorregir;
  final VoidCallback onEliminar;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    final pagada = !m.esPago && m.pagada;
    final color = m.esPago ? p.ingreso : (pagada ? p.textoSuave : colorMedio(medioCuenta, p));
    final titulo = m.esPago ? (m.nota ?? 'Adelanto / pago') : (m.parte ? 'Cobro parcial de carrera' : 'Carrera');
    final detalle = m.esPago
        ? (m.medio ?? '')
        : pagada
            ? (m.deAdelanto ? 'Con su adelanto · ${m.medio}' : 'Pagada${m.medio != null ? ' · ${m.medio}' : ''}')
            : 'PENDIENTE de cobro';
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.only(left: 10, right: 0),
      leading: CircleAvatar(
        radius: 20,
        backgroundColor: color.withValues(alpha: 0.15),
        child: Icon(m.esPago ? Icons.south_west : (pagada ? Icons.check : Icons.hourglass_bottom), size: 20, color: color),
      ),
      title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        '${fechaCorta(LimaTime.parse(m.fechaHora))} ${LimaTime.hhmm(m.fechaHora)}${detalle.isEmpty ? '' : ' · $detalle'}${m.detalles.resumen != null ? '\n${m.detalles.resumen}' : ''}',
        style: TextStyle(color: p.textoSuave),
      ),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text('${m.esPago ? '+' : ''}${soles(m.monto)}',
            style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 20, color: color)),
        PopupMenuButton<String>(
          icon: Icon(Icons.more_vert, color: p.textoSuave),
          onSelected: (v) => switch (v) {
            'c' => onCorregir(),
            's' => onCompartir(),
            'd' => onDeshacer(),
            _ => onEliminar(),
          },
          itemBuilder: (_) => [
            if (!m.esPago) const PopupMenuItem(value: 's', child: Text('Compartir comprobante')),
            // Solo las carreras sin cobrar se corrigen o eliminan una por una; las pagadas ya son ingresos.
            if (!m.esPago && !m.pagada) const PopupMenuItem(value: 'c', child: Text('Corregir')),
            if (!m.esPago && m.pagada && !m.deAdelanto) const PopupMenuItem(value: 'd', child: Text('Deshacer cobro (volver a pendiente)')),
            if (m.esPago || !m.pagada) PopupMenuItem(value: 'x', child: Text(m.esPago ? 'Eliminar adelanto' : 'Eliminar carrera')),
          ],
        ),
      ]),
    );
  }
}
