import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../widgets/dialogs.dart';
import '../widgets/glass_card.dart';
import 'patron_pad.dart';
import 'seguridad.dart';

/// Marco común de las pantallas de seguridad: ícono, título y contenido centrado.
class _Marco extends StatelessWidget {
  const _Marco({required this.titulo, this.subtitulo, required this.hijos, this.atras = false, this.icono = Icons.lock_outline});
  final String titulo;
  final String? subtitulo;
  final List<Widget> hijos;
  final bool atras;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return Scaffold(
      appBar: atras ? AppBar(backgroundColor: Colors.transparent, elevation: 0) : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(icono, size: 56, color: p.acento),
                const SizedBox(height: 14),
                Text(titulo, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                if (subtitulo != null) ...[
                  const SizedBox(height: 8),
                  Text(subtitulo!, textAlign: TextAlign.center, style: TextStyle(color: p.textoSuave)),
                ],
                const SizedBox(height: 24),
                ...hijos,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _mmss(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
}

// ───────────────────────── Verificar número con código por SMS ─────────────────────────

/// Pide el número (o usa [numeroFijo]), envía el código por SMS (vale 15 minutos) y lo comprueba.
class VerificarTelefonoScreen extends StatefulWidget {
  const VerificarTelefonoScreen({
    super.key,
    required this.seguridad,
    required this.onVerificado,
    this.numeroFijo,
    this.correoFijo,
    this.pedirCorreo = false,
    this.titulo = 'Verifica tu número',
    this.subtitulo = 'Te enviaremos un código de 6 dígitos por mensaje de texto o por correo.',
    this.onOmitir,
    this.atras = false,
  });

  final Seguridad seguridad;

  /// Se llama con el número (formato +51XXXXXXXXX) y el correo (si lo escribió) tras verificar el código.
  final Future<void> Function(String numero, String? correo) onVerificado;

  /// Recuperación: el número ya registrado (no se puede cambiar).
  final String? numeroFijo;

  /// Recuperación: el correo ya registrado, si hay uno (permite recibir el código por correo).
  final String? correoFijo;

  /// Registro: muestra un campo opcional de correo.
  final bool pedirCorreo;
  final String titulo;
  final String subtitulo;
  final VoidCallback? onOmitir;
  final bool atras;

  @override
  State<VerificarTelefonoScreen> createState() => _VerificarTelefonoState();
}

class _VerificarTelefonoState extends State<VerificarTelefonoScreen> {
  final _numero = TextEditingController();
  final _correo = TextEditingController();
  final _codigo = TextEditingController();
  Timer? _reloj;
  bool _enCodigo = false;
  bool _ocupado = false;
  CanalCodigo _canal = CanalCodigo.sms;
  String? _error;
  String? _aviso;
  String? _destino; // a dónde se envió el código

  Seguridad get _s => widget.seguridad;
  bool get _fijo => widget.numeroFijo != null;

  @override
  void initState() {
    super.initState();
    _reloj = Timer.periodic(const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _numero.dispose();
    _correo.dispose();
    _codigo.dispose();
    super.dispose();
  }

  String? get _correoDestino => _fijo ? widget.correoFijo : (_correo.text.trim().isEmpty ? null : _correo.text.trim());

  Future<void> _enviar(CanalCodigo canal) async {
    final porCorreo = canal == CanalCodigo.correo;
    final tel = Seguridad.normalizarTelefono(widget.numeroFijo ?? _numero.text);
    if (tel == null) {
      setState(() => _error = 'Escribe un número de celular válido de 9 dígitos (ej. 987654321).');
      return;
    }
    final mail = _correoDestino;
    if (porCorreo && (mail == null || !Seguridad.validarCorreo(mail))) {
      setState(() => _error = 'Escribe un correo válido para recibir el código.');
      return;
    }
    if (!porCorreo && mail != null && !_fijo && !Seguridad.validarCorreo(mail)) {
      setState(() => _error = 'El correo no es válido. Corrígelo o déjalo vacío.');
      return;
    }
    setState(() {
      _ocupado = true;
      _error = null;
      _aviso = null;
    });
    try {
      final aviso = await _s.enviarCodigo(porCorreo ? mail! : tel, canal: canal);
      if (!mounted) return;
      setState(() {
        _canal = canal;
        _destino = porCorreo ? mail!.toLowerCase() : tel;
        _aviso = aviso;
        _enCodigo = true;
        _codigo.clear();
      });
    } on SeguridadError catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo enviar el código: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _comprobar() async {
    if (_codigo.text.trim().length != 6) {
      setState(() => _error = 'El código tiene 6 dígitos.');
      return;
    }
    setState(() => _ocupado = true);
    final r = await _s.verificarCodigo(_codigo.text);
    if (!mounted) return;
    switch (r) {
      case ResultadoCodigo.correcto:
        try {
          final tel = Seguridad.normalizarTelefono(widget.numeroFijo ?? _numero.text)!;
          final mail = _correoDestino;
          await widget.onVerificado(tel, mail != null && Seguridad.validarCorreo(mail) ? mail : null);
        } finally {
          if (mounted) setState(() => _ocupado = false);
        }
        return;
      case ResultadoCodigo.incorrecto:
        _error = 'Código incorrecto. Te quedan ${_s.intentosRestantesCodigo} intentos.';
      case ResultadoCodigo.vencido:
        _error = 'El código venció (dura 15 minutos). Pide uno nuevo.';
        _enCodigo = false;
      case ResultadoCodigo.bloqueado:
        _error = 'Demasiados intentos fallidos. Pide un código nuevo.';
        _enCodigo = false;
      case ResultadoCodigo.sinCodigo:
        _error = 'No hay un código activo. Pide uno nuevo.';
        _enCodigo = false;
    }
    setState(() => _ocupado = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    final vence = _s.codigoVenceEn;
    final restante = vence?.difference(DateTime.now()) ?? Duration.zero;
    final espera = _s.segundosParaReenviar;
    final hayCorreo = _fijo ? widget.correoFijo != null : true;
    return _Marco(
      titulo: widget.titulo,
      subtitulo: _enCodigo
          ? switch (_canal) {
              CanalCodigo.correo => 'Abrimos tu app de correo con el mensaje listo: toca Enviar, espera el correo en tu bandeja y escribe aquí el código.',
              CanalCodigo.whatsapp => 'Abrimos WhatsApp con el mensaje listo en tu propio chat: toca Enviar, vuelve a Rutacash y escribe aquí el código.',
              CanalCodigo.sms => 'Escribe el código que llegó por mensaje de texto a $_destino.',
            }
          : widget.subtitulo,
      icono: _enCodigo && _canal == CanalCodigo.correo ? Icons.mark_email_unread_outlined : (_enCodigo && _canal == CanalCodigo.whatsapp ? Icons.chat : Icons.sms_outlined),
      atras: widget.atras,
      hijos: [
        if (!_enCodigo) ...[
          if (_fijo)
            GlassCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.phone_android, color: p.acento),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Celular: ${_s.telefonoOculto}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                ]),
                if (widget.correoFijo != null) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Icon(Icons.alternate_email, color: p.acento),
                    const SizedBox(width: 12),
                    Expanded(child: Text('Correo: ${_s.correoOculto}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                  ]),
                ],
              ]),
            )
          else ...[
            TextField(
              controller: _numero,
              autofocus: true,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]'))],
              style: const TextStyle(fontFamily: 'Rajdhani', fontWeight: FontWeight.w700, fontSize: 28),
              decoration: const InputDecoration(prefixText: '+51  ', labelText: 'Número de celular', prefixIcon: Icon(Icons.phone_android)),
            ),
            if (widget.pedirCorreo) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _correo,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Correo (opcional)', prefixIcon: Icon(Icons.alternate_email)),
              ),
            ],
          ],
          const SizedBox(height: 8),
          Text(
            'Por SMS: sale desde tu chip y usa el saldo de SMS de tu línea (no los datos); Android te pedirá permiso. '
            'Por WhatsApp o correo: se abre la app con el mensaje listo, usa tus datos y solo tocas Enviar. Rutacash no lee tus mensajes ni correos.',
            style: TextStyle(color: p.textoSuave, fontSize: 12),
          ),
        ] else ...[
          TextField(
            controller: _codigo,
            autofocus: true,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(fontFamily: 'Rajdhani', fontWeight: FontWeight.w700, fontSize: 40, letterSpacing: 8),
            decoration: const InputDecoration(counterText: '', hintText: '••••••'),
            onChanged: (v) {
              if (v.length == 6) _comprobar();
            },
          ),
          const SizedBox(height: 4),
          Text(
            restante.inSeconds > 0 ? 'El código vence en ${_mmss(restante)}' : 'El código venció. Pide uno nuevo.',
            textAlign: TextAlign.center,
            style: TextStyle(color: restante.inSeconds > 0 ? p.textoSuave : p.egreso),
          ),
          if (_aviso != null) ...[
            const SizedBox(height: 8),
            Text(_aviso!, textAlign: TextAlign.center, style: TextStyle(color: p.textoSuave, fontSize: 13)),
          ],
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.egreso, fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: 18),
        if (_ocupado)
          const Center(child: CircularProgressIndicator())
        else if (!_enCodigo) ...[
          NeonButton(label: 'Enviar código por SMS', icon: Icons.sms, height: 58, fontSize: 19, onPressed: () => _enviar(CanalCodigo.sms)),
          const SizedBox(height: 10),
          NeonButton(
            label: 'Enviar código por WhatsApp',
            icon: Icons.chat,
            outlined: true,
            height: 52,
            fontSize: 18,
            onPressed: () => _enviar(CanalCodigo.whatsapp),
          ),
          if (hayCorreo) ...[
            const SizedBox(height: 10),
            NeonButton(
              label: 'Enviar código por correo',
              icon: Icons.mail_outline,
              outlined: true,
              height: 52,
              fontSize: 18,
              onPressed: () => _enviar(CanalCodigo.correo),
            ),
          ],
        ] else ...[
          NeonButton(label: 'Verificar', icon: Icons.check_circle_outline, height: 58, fontSize: 20, onPressed: _comprobar),
          const SizedBox(height: 10),
          TextButton(
            onPressed: espera > 0 ? null : () => _enviar(_canal),
            child: Text(espera > 0 ? 'Reenviar código en ${espera}s' : 'Reenviar código'),
          ),
          TextButton(
            onPressed: () => setState(() {
              _enCodigo = false;
              _error = null;
              _aviso = null;
            }),
            child: Text(_fijo || hayCorreo ? 'Probar otro medio de envío' : 'Cambiar el número'),
          ),
        ],
        if (widget.onOmitir != null && !_enCodigo) ...[
          const SizedBox(height: 8),
          TextButton(onPressed: _ocupado ? null : widget.onOmitir, child: const Text('Ahora no')),
        ],
      ],
    );
  }
}

// ───────────────────────── Configurar patrón / contraseña ─────────────────────────

/// Dibuja el patrón dos veces. Devuelve true (con Navigator.pop) si quedó guardado.
class ConfigurarPatronScreen extends StatefulWidget {
  const ConfigurarPatronScreen({super.key, required this.seguridad});
  final Seguridad seguridad;
  @override
  State<ConfigurarPatronScreen> createState() => _ConfigurarPatronState();
}

class _ConfigurarPatronState extends State<ConfigurarPatronScreen> {
  List<int>? _primero;
  String? _error;
  int _n = 0;

  Future<void> _fin(List<int> pts) async {
    if (pts.length < Seguridad.minPuntosPatron) {
      setState(() {
        _error = 'Une al menos ${Seguridad.minPuntosPatron} puntos';
        _n++;
      });
      return;
    }
    if (_primero == null) {
      setState(() {
        _primero = pts;
        _error = null;
        _n++;
      });
      return;
    }
    if (_primero!.join() != pts.join()) {
      setState(() {
        _primero = null;
        _error = 'No coincide. Empieza de nuevo.';
        _n++;
      });
      return;
    }
    try {
      await widget.seguridad.establecerPatron(pts);
      if (mounted) Navigator.pop(context, true);
    } on SeguridadError catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return _Marco(
      titulo: _primero == null ? 'Dibuja tu patrón' : 'Dibújalo otra vez',
      subtitulo: _primero == null ? 'Une al menos ${Seguridad.minPuntosPatron} puntos.' : 'Para confirmar que lo recuerdas.',
      icono: Icons.pattern,
      atras: true,
      hijos: [
        Center(child: PatronPad(key: ValueKey(_n), onTerminado: _fin, error: _error != null)),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.egreso, fontWeight: FontWeight.w600)),
        ],
      ],
    );
  }
}

/// Escribe la contraseña dos veces. Devuelve true (con Navigator.pop) si quedó guardada.
class ConfigurarClaveScreen extends StatefulWidget {
  const ConfigurarClaveScreen({super.key, required this.seguridad});
  final Seguridad seguridad;
  @override
  State<ConfigurarClaveScreen> createState() => _ConfigurarClaveState();
}

class _ConfigurarClaveState extends State<ConfigurarClaveScreen> {
  final _a = TextEditingController();
  final _b = TextEditingController();
  bool _ver = false;
  String? _error;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final e = Seguridad.validarClave(_a.text);
    if (e != null) {
      setState(() => _error = e);
      return;
    }
    if (_a.text != _b.text) {
      setState(() => _error = 'Las contraseñas no coinciden');
      return;
    }
    try {
      await widget.seguridad.establecerClave(_a.text);
      if (mounted) Navigator.pop(context, true);
    } on SeguridadError catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return _Marco(
      titulo: 'Crea tu contraseña',
      subtitulo: 'Mínimo 4 caracteres. Si la olvidas, podrás recuperarla con un código por mensaje de texto.',
      icono: Icons.password,
      atras: true,
      hijos: [
        TextField(
          controller: _a,
          obscureText: !_ver,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Contraseña',
            suffixIcon: IconButton(icon: Icon(_ver ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => _ver = !_ver)),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _b,
          obscureText: !_ver,
          decoration: const InputDecoration(labelText: 'Repite la contraseña'),
          onSubmitted: (_) => _guardar(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.egreso, fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: 18),
        NeonButton(label: 'Guardar contraseña', icon: Icons.check, height: 58, fontSize: 20, onPressed: _guardar),
      ],
    );
  }
}

/// Abre la pantalla para crear un patrón o una contraseña. Devuelve true si se guardó.
/// Si el teléfono tiene huella y aún no está activa, ofrece activarla.
Future<bool> configurarBloqueo(BuildContext context, Seguridad s, Bloqueo tipo) async {
  final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
    builder: (_) => tipo == Bloqueo.patron ? ConfigurarPatronScreen(seguridad: s) : ConfigurarClaveScreen(seguridad: s),
  ));
  if (ok != true) return false;
  if (context.mounted && !s.huellaActiva && await s.huellaDisponible() && context.mounted) {
    final quiere = await confirmar(context,
        titulo: '¿Activar la huella?', mensaje: 'Podrás entrar con tu huella. Si falla 3 veces, te pediremos tu ${tipo == Bloqueo.patron ? 'patrón' : 'contraseña'}.',
        aceptar: 'Activar');
    if (quiere && await s.pedirHuella('Confirma tu huella para activarla')) await s.usarHuella(true);
  }
  return true;
}

// ───────────────────────── Elección inicial ─────────────────────────

/// Se muestra una sola vez, tras verificar el número: elegir cómo proteger la app.
class EleccionInicialScreen extends StatelessWidget {
  const EleccionInicialScreen({super.key, required this.seguridad});
  final Seguridad seguridad;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return _Marco(
      titulo: 'Protege tu Rutacash',
      subtitulo: 'Elige cómo quieres entrar a la app. Puedes cambiarlo cuando quieras en Perfil > Seguridad.',
      icono: Icons.shield_outlined,
      hijos: [
        NeonButton(
          label: 'Patrón',
          icon: Icons.pattern,
          height: 58,
          fontSize: 20,
          onPressed: () async {
            if (await configurarBloqueo(context, seguridad, Bloqueo.patron)) await seguridad.marcarInicialHecho();
          },
        ),
        const SizedBox(height: 12),
        NeonButton(
          label: 'Contraseña',
          icon: Icons.password,
          height: 58,
          fontSize: 20,
          onPressed: () async {
            if (await configurarBloqueo(context, seguridad, Bloqueo.clave)) await seguridad.marcarInicialHecho();
          },
        ),
        const SizedBox(height: 12),
        NeonButton(label: 'Sin bloqueo', icon: Icons.lock_open, outlined: true, color: p.textoSuave, height: 52, fontSize: 18, onPressed: seguridad.marcarInicialHecho),
        const SizedBox(height: 8),
        Text('Con patrón o contraseña también podrás activar la huella.', textAlign: TextAlign.center, style: TextStyle(color: p.textoSuave, fontSize: 12)),
      ],
    );
  }
}

// ───────────────────────── Pantalla de bloqueo ─────────────────────────

/// Pide patrón o contraseña (o huella) para entrar. Tras 3 fallos ofrece recuperar con código por SMS.
class BloqueoScreen extends StatefulWidget {
  const BloqueoScreen({super.key, required this.seguridad, required this.onDesbloqueado});
  final Seguridad seguridad;
  final VoidCallback onDesbloqueado;
  @override
  State<BloqueoScreen> createState() => _BloqueoState();
}

class _BloqueoState extends State<BloqueoScreen> {
  final _clave = TextEditingController();
  bool _ver = false;
  bool _error = false;
  int _fallosHuella = 0;
  int _n = 0;
  bool _recuperando = false;

  Seguridad get _s => widget.seguridad;
  static const _maxHuella = Seguridad.maxFallos;
  bool get _huellaLista => _s.huellaActiva && _fallosHuella < _maxHuella;

  @override
  void initState() {
    super.initState();
    if (_huellaLista) WidgetsBinding.instance.addPostFrameCallback((_) => _huella());
  }

  @override
  void dispose() {
    _clave.dispose();
    super.dispose();
  }

  Future<void> _huella() async {
    if (!_huellaLista || !mounted) return;
    final ok = await _s.pedirHuella('Entra a Rutacash con tu huella');
    if (!mounted) return;
    if (ok) {
      await _s.reiniciarFallos();
      widget.onDesbloqueado();
    } else {
      setState(() => _fallosHuella++);
    }
  }

  Future<void> _resultado(bool ok) async {
    if (ok) {
      widget.onDesbloqueado();
      return;
    }
    setState(() {
      _error = true;
      _n++;
      _clave.clear();
    });
    if (_s.pideRecuperar) await _recuperar();
  }

  Future<void> _recuperar() async {
    if (_recuperando || !mounted) return;
    _recuperando = true;
    final ok = await recuperarAcceso(context, _s);
    _recuperando = false;
    if (ok && mounted) widget.onDesbloqueado();
  }

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    final esPatron = _s.bloqueo == Bloqueo.patron;
    return PopScope(
      canPop: false,
      child: _Marco(
        titulo: 'Rutacash',
        subtitulo: esPatron ? 'Dibuja tu patrón para entrar' : 'Escribe tu contraseña para entrar',
        icono: Icons.lock_outline,
        hijos: [
          if (esPatron)
            Center(child: PatronPad(key: ValueKey(_n), error: _error, onTerminado: (pts) async => _resultado(await _s.verificarPatron(pts))))
          else ...[
            TextField(
              controller: _clave,
              obscureText: !_ver,
              onChanged: (_) => _error ? setState(() => _error = false) : null,
              decoration: InputDecoration(
                labelText: 'Contraseña',
                errorText: _error ? 'Contraseña incorrecta' : null,
                suffixIcon: IconButton(icon: Icon(_ver ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => _ver = !_ver)),
              ),
              onSubmitted: (v) async => _resultado(await _s.verificarClave(v)),
            ),
            const SizedBox(height: 14),
            NeonButton(label: 'Entrar', icon: Icons.login, height: 56, fontSize: 20, onPressed: () async => _resultado(await _s.verificarClave(_clave.text))),
          ],
          if (esPatron && _error) ...[
            const SizedBox(height: 10),
            Text('Patrón incorrecto', textAlign: TextAlign.center, style: TextStyle(color: p.egreso, fontWeight: FontWeight.w700)),
          ],
          if (_s.fallos > 0 && !_s.pideRecuperar)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Intentos fallidos: ${_s.fallos} de ${Seguridad.maxFallos}', textAlign: TextAlign.center, style: TextStyle(color: p.textoSuave, fontSize: 12)),
            ),
          const SizedBox(height: 10),
          if (_s.huellaActiva)
            _huellaLista
                ? TextButton.icon(onPressed: _huella, icon: const Icon(Icons.fingerprint), label: const Text('Usar huella'))
                : Text('Huella desactivada por intentos fallidos: usa tu ${esPatron ? 'patrón' : 'contraseña'}.',
                    textAlign: TextAlign.center, style: TextStyle(color: p.textoSuave, fontSize: 12)),
          TextButton(onPressed: _recuperar, child: Text('¿Olvidaste tu ${esPatron ? 'patrón' : 'contraseña'}? Recuperar con código por SMS')),
        ],
      ),
    );
  }
}

// ───────────────────────── Recuperar acceso ─────────────────────────

/// Envía un código por SMS al número registrado. Si es correcto, deja crear un patrón o una contraseña nuevos
/// (o quitar el bloqueo). Devuelve true si se recuperó el acceso.
Future<bool> recuperarAcceso(BuildContext context, Seguridad s) async {
  if (!s.tieneTelefono) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No hay un número registrado para recuperar el acceso.')));
    return false;
  }
  final nav = Navigator.of(context);
  final verificado = await nav.push<bool>(MaterialPageRoute(
    builder: (ctx) => VerificarTelefonoScreen(
      seguridad: s,
      numeroFijo: s.telefono,
      correoFijo: s.correo,
      titulo: 'Recuperar acceso',
      subtitulo: 'Te enviaremos un código por mensaje de texto a tu número registrado' + (s.correo != null ? ' o a tu correo' : '') + '. Vale 15 minutos.',
      atras: true,
      onVerificado: (_, __) async => Navigator.of(ctx).pop(true),
    ),
  ));
  if (verificado != true || !context.mounted) return false;
  final listo = await nav.push<bool>(MaterialPageRoute(builder: (_) => NuevoAccesoScreen(seguridad: s)));
  if (listo == true) await s.reiniciarFallos();
  return listo == true;
}

/// Tras verificar el código: crear un patrón nuevo, una contraseña nueva, o quitar el bloqueo.
class NuevoAccesoScreen extends StatelessWidget {
  const NuevoAccesoScreen({super.key, required this.seguridad});
  final Seguridad seguridad;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return PopScope(
      canPop: false,
      child: _Marco(
        titulo: 'Número verificado',
        subtitulo: 'Elige cómo quieres entrar de ahora en adelante.',
        icono: Icons.verified_user_outlined,
        hijos: [
          NeonButton(
            label: 'Nuevo patrón',
            icon: Icons.pattern,
            height: 58,
            fontSize: 20,
            onPressed: () async {
              if (await configurarBloqueo(context, seguridad, Bloqueo.patron) && context.mounted) Navigator.pop(context, true);
            },
          ),
          const SizedBox(height: 12),
          NeonButton(
            label: 'Nueva contraseña',
            icon: Icons.password,
            height: 58,
            fontSize: 20,
            onPressed: () async {
              if (await configurarBloqueo(context, seguridad, Bloqueo.clave) && context.mounted) Navigator.pop(context, true);
            },
          ),
          const SizedBox(height: 12),
          NeonButton(
            label: 'Quitar el bloqueo',
            icon: Icons.lock_open,
            outlined: true,
            color: p.textoSuave,
            height: 52,
            fontSize: 18,
            onPressed: () async {
              await seguridad.quitarBloqueo();
              if (context.mounted) Navigator.pop(context, true);
            },
          ),
        ],
      ),
    );
  }
}
