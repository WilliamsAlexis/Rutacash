import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';

import '../app_state.dart';
import '../models/models.dart';
import '../utils/formatters.dart';
import '../utils/lima_time.dart';
import 'dialogs.dart';
import 'detalles_carrera.dart';
import 'glass_card.dart';
import '../theme/tipografia.dart';

/// Texto y color del saldo de un cliente.
({String texto, Color color}) estadoSaldo(ClienteResumen c, BuildContext context) {
  final p = paletaDe(context);
  final s = c.saldo;
  if (s > 0) return (texto: 'Adelanto a favor ${soles(s)}', color: p.ingreso);
  if (s < 0) return (texto: 'Te debe ${soles(-s)}', color: p.egreso);
  return (texto: 'Al día', color: p.textoSuave);
}

/// Crea o edita un cliente. Al crear se puede registrar un adelanto inicial.
/// Devuelve el id del cliente guardado (o null si se cancela).
Future<int?> formularioCliente(BuildContext context, {Cliente? existente}) {
  final estado = AppScope.of(context);
  final nombre = TextEditingController(text: existente?.nombre);
  final telefono = TextEditingController(text: existente?.telefono);
  final nota = TextEditingController(text: existente?.nota);
  final adelanto = TextEditingController();
  var medio = 'Efectivo';
  String? errorNombre, errorAdelanto;
  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSt) => AlertDialog(
        title: Text(existente == null ? 'Nuevo cliente' : 'Editar cliente'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Selector de contactos de Android: no pide permiso, solo recibe el contacto que elijas.
            TextButton.icon(
              onPressed: () async {
                try {
                  final c = await FlutterNativeContactPicker().selectContact();
                  if (c == null) return;
                  final tel = (c.selectedPhoneNumber ?? ((c.phoneNumbers?.isNotEmpty ?? false) ? c.phoneNumbers!.first : null))
                      ?.replaceAll(RegExp(r'[\s-]'), '');
                  setSt(() {
                    if (nombre.text.trim().isEmpty && (c.fullName ?? '').isNotEmpty) {
                      nombre.text = c.fullName!;
                      errorNombre = null;
                    }
                    if (tel != null) telefono.text = tel;
                  });
                } catch (_) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('No se pudo abrir los contactos')));
                  }
                }
              },
              icon: const Icon(Icons.contacts),
              label: const Text('Elegir de mis contactos'),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: nombre,
              autofocus: existente == null,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: 'Nombre del cliente', errorText: errorNombre),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: telefono,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Teléfono (opcional)', prefixIcon: Icon(Icons.phone)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nota,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nota (opcional)'),
            ),
            if (existente == null) ...[
              const SizedBox(height: 16),
              Text('Adelanto inicial (opcional)', style: TextStyle(color: paletaDe(ctx).textoSuave)),
              const SizedBox(height: 6),
              TextField(
                controller: adelanto,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                decoration: InputDecoration(prefixText: 'S/ ', hintText: '0', errorText: errorAdelanto),
              ),
              const SizedBox(height: 10),
              SelectorMedioPago(valor: medio, onChanged: (m) => setSt(() => medio = m)),
            ],
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () async {
              if (nombre.text.trim().length < 2) {
                setSt(() => errorNombre = 'Escribe el nombre');
                return;
              }
              double? monto;
              if (existente == null && adelanto.text.trim().isNotEmpty) {
                monto = parseMonto(adelanto.text);
                if (monto == null) {
                  setSt(() => errorAdelanto = 'Monto inválido');
                  return;
                }
              }
              int id;
              if (existente == null) {
                id = await estado.db.crearCliente(capitalizar(nombre.text), telefono: telefono.text, nota: nota.text);
                if (monto != null) await estado.db.agregarPagoCliente(id, monto, medio, 'Adelanto inicial');
              } else {
                id = existente.id;
                await estado.db.actualizarCliente(id, capitalizar(nombre.text), telefono: telefono.text, nota: nota.text);
              }
              await estado.cambioClientes();
              if (ctx.mounted) Navigator.pop(ctx, id);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
}

/// Registra un pago o adelanto de un cliente (con fecha y hora actuales).
Future<bool> registrarPagoCliente(BuildContext context, ClienteResumen c) async {
  final estado = AppScope.of(context);
  const double? deuda = null; // las carreras pendientes se cobran con "Cobrar pendientes"
  final monto = TextEditingController();
  final nota = TextEditingController();
  var medio = 'Efectivo';
  String? error;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSt) => AlertDialog(
        title: Text('Agregar adelanto de ${c.cliente.nombre}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (deuda != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('Debe ${soles(deuda)}', style: TextStyle(color: paletaDe(ctx).egreso, fontWeight: FontWeight.w700)),
              ),
            TextField(
              controller: monto,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 34),
              decoration: InputDecoration(prefixText: 'S/ ', labelText: 'Monto del adelanto', errorText: error),
            ),
            const SizedBox(height: 12),
            SelectorMedioPago(valor: medio, onChanged: (m) => setSt(() => medio = m)),
            const SizedBox(height: 12),
            TextField(controller: nota, decoration: const InputDecoration(labelText: 'Nota (opcional)')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () async {
              final v = parseMonto(monto.text);
              if (v == null) {
                setSt(() => error = 'Escribe un monto válido');
                return;
              }
              await estado.db.agregarPagoCliente(c.cliente.id, v, medio, nota.text);
              await estado.cambioClientes();
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('Registrar'),
          ),
        ],
      ),
    ),
  );
  return ok ?? false;
}

/// Hoja inferior para buscar y elegir un cliente (o crear uno nuevo).
Future<ClienteResumen?> elegirCliente(BuildContext context) {
  return showModalBottomSheet<ClienteResumen>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => const _BuscadorClientes(),
  );
}

class _BuscadorClientes extends StatefulWidget {
  const _BuscadorClientes();
  @override
  State<_BuscadorClientes> createState() => _BuscadorClientesState();
}

class _BuscadorClientesState extends State<_BuscadorClientes> {
  String _q = '';
  Future<List<ClienteResumen>>? _futuro;

  void _cargar() => _futuro = AppScope.of(context).db.clientes(buscar: _q);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _futuro ??= AppScope.of(context).db.clientes();
  }

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
          child: Column(children: [
            Text('Elegir cliente', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 10),
            TextField(
              autofocus: true,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Buscar por nombre o teléfono'),
              onChanged: (v) => setState(() {
                _q = v;
                _cargar();
              }),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: FutureBuilder<List<ClienteResumen>>(
                future: _futuro,
                builder: (context, snap) {
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final l = snap.data!;
                  if (l.isEmpty) {
                    return Center(
                      child: Text(_q.isEmpty ? 'Aún no tienes clientes.' : 'No se encontró "$_q".',
                          style: TextStyle(color: p.textoSuave)),
                    );
                  }
                  return ListView(children: [
                    for (final c in l)
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: p.acento.withValues(alpha: 0.2),
                          child: Text(c.cliente.nombre[0].toUpperCase(), style: TextStyle(color: p.acento, fontWeight: FontWeight.w800)),
                        ),
                        title: Text(c.cliente.nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(estadoSaldo(c, context).texto, style: TextStyle(color: estadoSaldo(c, context).color)),
                        onTap: () => Navigator.pop(context, c),
                      ),
                  ]);
                },
              ),
            ),
            NeonButton(
              label: 'Nuevo cliente',
              icon: Icons.person_add,
              outlined: true,
              height: 52,
              fontSize: 19,
              onPressed: () async {
                final id = await formularioCliente(context);
                if (id == null || !context.mounted) return;
                final c = await AppScope.of(context).db.clientePorId(id);
                if (c != null && context.mounted) Navigator.pop(context, c);
              },
            ),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
  }
}

/// Datos de una carrera de la cuenta de un cliente.
typedef CarreraCuentaElegida = ({double monto, bool pagada, String? medio, DetallesCarrera detalles});

/// Anota una carrera al cliente: ¿la pagó? Si pagó, ¿con qué medio? Luego toca el monto.
Future<CarreraCuentaElegida?> elegirCarreraCuenta(BuildContext context, String nombreCliente) {
  return showModalBottomSheet<CarreraCuentaElegida>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final p = paletaDe(ctx);
      var pagada = false;
      var medio = 'Efectivo';
      var detalles = DetallesCarrera.vacio;
      return StatefulBuilder(
        builder: (ctx, setSt) => SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Carrera para $nombreCliente', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(pagada ? 'Pagó esta carrera' : 'Aún no la paga', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  pagada ? 'Suma a tus ingresos de hoy' : 'Se descuenta de su adelanto; si no alcanza queda pendiente (no suma a ingresos)',
                  style: TextStyle(color: p.textoSuave, fontSize: 12),
                ),
                value: pagada,
                onChanged: (v) => setSt(() => pagada = v),
              ),
              if (pagada) ...[
                Text('¿Con qué pagó?', style: TextStyle(color: p.textoSuave)),
                const SizedBox(height: 8),
                SelectorMedioPago(valor: medio, onChanged: (m) => setSt(() => medio = m)),
              ],
              DetallesEditor(onChanged: (d) => detalles = d),
              const SizedBox(height: 10),
              Text('Toca el monto de la carrera', style: TextStyle(color: p.textoSuave)),
              const SizedBox(height: 8),
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.25,
                children: [
                  for (var m = 3; m <= 10; m++)
                    NeonButton(
                      label: 'S/$m',
                      fontSize: 26,
                      onPressed: () => Navigator.pop(ctx, (monto: m.toDouble(), pagada: pagada, medio: pagada ? medio : null, detalles: detalles)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              NeonButton(
                label: 'Otro monto',
                icon: Icons.dialpad,
                outlined: true,
                color: p.acento2,
                height: 58,
                fontSize: 20,
                onPressed: () async {
                  final v = await pedirMonto(ctx, titulo: 'Otro monto', boton: 'Registrar');
                  if (v != null && ctx.mounted) Navigator.pop(ctx, (monto: v, pagada: pagada, medio: pagada ? medio : null, detalles: detalles));
                },
              ),
            ]),
          ),
        ),
      );
    },
  );
}

/// Corrige una carrera de la cuenta: monto, si pagó y con qué medio.
Future<CarreraCuentaElegida?> corregirCarreraCuenta(BuildContext context, MovimientoCuenta m) {
  final ctrl = TextEditingController(text: m.monto == m.monto.roundToDouble() ? '${m.monto.round()}' : '${m.monto}');
  var pagada = m.pagada;
  var medio = m.medio ?? 'Efectivo';
  var detalles = m.detalles;
  String? error;
  return showDialog<CarreraCuentaElegida>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSt) => AlertDialog(
        title: const Text('Corregir carrera'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 36),
              decoration: InputDecoration(prefixText: 'S/ ', errorText: error),
            ),
            ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(pagada ? 'Pagó esta carrera' : 'Aún no la paga'),
                value: pagada,
                onChanged: (v) => setSt(() => pagada = v),
              ),
              if (pagada) SelectorMedioPago(valor: medio, onChanged: (x) => setSt(() => medio = x)),
            ],
            DetallesEditor(inicial: m.detalles, onChanged: (d) => detalles = d),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              final v = parseMonto(ctrl.text);
              if (v == null) {
                setSt(() => error = 'Escribe un monto válido');
              } else {
                Navigator.pop(ctx, (monto: v, pagada: pagada, medio: pagada ? medio : null, detalles: detalles));
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
}

/// Resultado de [elegirCobro]: qué carreras se cobran, cuánto pagó realmente y con qué medio.
typedef CobroElegido = ({List<int> ids, double monto, String medio});

/// Cobro de carreras pendientes: se marcan las que pagó (por defecto todas), se escribe cuánto pagó realmente
/// (puede ser menos: lo que falta queda pendiente) y se elige el medio. Devuelve null si se cancela.
Future<CobroElegido?> elegirCobro(BuildContext context, {required String nombre, required List<MovimientoCuenta> pendientes}) {
  // De la más antigua a la más nueva: es el orden en que se aplica el pago.
  final lista = [...pendientes]..sort((a, b) => a.fechaHora.compareTo(b.fechaHora));
  final marcadas = {for (final m in lista) m.id};
  var medio = 'Efectivo';
  var editado = false;
  String? error;
  double suma() => lista.where((m) => marcadas.contains(m.id)).fold(0.0, (a, m) => a + m.monto);
  String txt(double v) => ((v * 100).round() / 100).toString().replaceAll(RegExp(r'\.0$'), '');
  final ctrl = TextEditingController(text: txt(suma()));
  return showDialog<CobroElegido>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSt) {
        final p = paletaDe(ctx);
        final total = suma();
        final pago = parseMonto(ctrl.text);
        final falta = pago == null ? null : ((total - pago) * 100).round() / 100;
        return AlertDialog(
          title: Text('Cobrar a $nombre'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('Marca las carreras que pagó', style: TextStyle(color: p.textoSuave))),
                  TextButton(
                    onPressed: () => setSt(() {
                      if (marcadas.length == lista.length) {
                        marcadas.clear();
                      } else {
                        marcadas.addAll(lista.map((m) => m.id));
                      }
                      if (!editado) ctrl.text = txt(suma());
                      error = null;
                    }),
                    child: Text(marcadas.length == lista.length ? 'Ninguna' : 'Todas'),
                  ),
                ]),
                for (final m in lista)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: marcadas.contains(m.id),
                    onChanged: (v) => setSt(() {
                      v == true ? marcadas.add(m.id) : marcadas.remove(m.id);
                      if (!editado) ctrl.text = txt(suma());
                      error = null;
                    }),
                    title: Text(soles(m.monto), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      '${fechaCorta(LimaTime.parse(m.fechaHora))} ${LimaTime.hhmm(m.fechaHora)}${m.detalles.resumen != null ? ' · ${m.detalles.resumen}' : ''}',
                      style: TextStyle(color: p.textoSuave, fontSize: 12),
                    ),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: ctrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Cuánto pagó (S/)',
                    helperText: 'Seleccionado: ${soles(total)}. Si pagó menos, lo que falta sigue pendiente.',
                    helperMaxLines: 2,
                    errorText: error,
                  ),
                  onChanged: (_) => setSt(() {
                    editado = true;
                    error = null;
                  }),
                ),
                if (pago != null && falta != null && falta > 0.001 && marcadas.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Quedará pendiente ${soles(falta)}', style: TextStyle(color: p.egreso, fontWeight: FontWeight.w600)),
                  ),
                const SizedBox(height: 14),
                SelectorMedioPago(valor: medio, onChanged: (m) => setSt(() => medio = m)),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                final v = parseMonto(ctrl.text);
                if (marcadas.isEmpty) {
                  setSt(() => error = 'Marca al menos una carrera');
                } else if (v == null) {
                  setSt(() => error = 'Escribe un monto válido');
                } else if (v > total + 0.001) {
                  setSt(() => error = 'No puede ser más de ${soles(total)}');
                } else {
                  Navigator.pop(ctx, (ids: marcadas.toList(), monto: v, medio: medio));
                }
              },
              child: const Text('Cobrar'),
            ),
          ],
        );
      },
    ),
  );
}
