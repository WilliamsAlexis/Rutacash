import 'package:flutter/material.dart';

import '../app_state.dart';
import '../seguridad/seguridad.dart';
import '../utils/formatters.dart';
import '../utils/lima_time.dart';
import '../widgets/dialogs.dart';
import '../widgets/glass_card.dart';
import 'respaldo_nube.dart';

String _cuando(DateTime d) {
  final hora = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  return LimaTime.diaDe(d) == LimaTime.hoy() ? 'hoy a las $hora' : '${fechaCorta(d)} $hora';
}

/// Inicia sesión con Google y resuelve qué hacer con el respaldo que pudiera existir en la nube.
/// Devuelve un mensaje para mostrar, o null si el usuario canceló. Lanza [NubeError] si algo falla.
///
/// La app no considera "resuelto" el inicio de sesión hasta decidir sobre el respaldo (restaurar o reemplazar),
/// así nunca se pisa una copia buena de la nube con un teléfono vacío.
Future<String?> iniciarSesionGoogle(BuildContext context, AppState s) async {
  final nube = s.nube!;
  final remoto = await nube.iniciarSesion();
  final c = nube.cuenta;
  if (c == null) return null; // canceló
  try {
    await s.seguridad.vincularCuenta(c.correo);
  } on SeguridadError catch (e) {
    await nube.cerrarSesion();
    throw NubeError(e.mensaje);
  }
  final hayDatos = s.usuario != null;
  if (remoto == null) {
    // Cuenta sin respaldo: si ya hay datos en el teléfono, se hace el primero.
    if (hayDatos) await nube.respaldar(s.db);
    await nube.marcarResuelto();
    return hayDatos ? 'Sesión iniciada. Se hizo el primer respaldo.' : 'Sesión iniciada.';
  }
  if (!context.mounted) return null;
  // Ya hay un respaldo en esta cuenta (por ejemplo, de otro teléfono): hay que decidir antes de subir nada.
  final restaurar = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: const Text('Encontramos tu respaldo'),
      content: Text('Tu cuenta ya tiene un respaldo del ${_cuando(remoto.fecha)}:\n${nube.describir(remoto)}.\n\n'
          '${hayDatos ? '¿Qué quieres hacer?' : 'Puedes recuperar todos tus datos ahora.'}'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(hayDatos ? 'Reemplazarlo con los datos de este teléfono' : 'Empezar de cero'),
        ),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(hayDatos ? 'Restaurarlo aquí' : 'Restaurar mis datos')),
      ],
    ),
  );
  if (restaurar == true) {
    await s.restaurarDeNube();
    await nube.marcarResuelto();
    return 'Datos restaurados desde la nube.';
  }
  if (hayDatos) await nube.respaldar(s.db);
  await nube.marcarResuelto();
  return hayDatos ? 'Sesión iniciada. El respaldo de la nube se reemplazó con los datos de este teléfono.' : 'Sesión iniciada.';
}

/// Pantalla obligatoria al abrir la app sin sesión: hay que entrar con Google para continuar.
class InicioGoogleScreen extends StatefulWidget {
  const InicioGoogleScreen({super.key});
  @override
  State<InicioGoogleScreen> createState() => _InicioGoogleState();
}

class _InicioGoogleState extends State<InicioGoogleScreen> {
  bool _ocupado = false;
  String? _error;

  Future<void> _entrar() async {
    final s = AppScope.of(context);
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      await iniciarSesionGoogle(context, s);
    } on NubeError catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo iniciar sesión: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _local() async {
    final ok = await confirmar(context,
        titulo: 'Usar solo en este teléfono',
        mensaje: 'Tus datos NO tendrán respaldo. Si pierdes el teléfono, te lo roban, lo formateas o desinstalas Rutacash, perderás toda tu información y no se podrá recuperar.\n\n'
            'La app te lo recordará siempre, y podrás iniciar sesión con Google cuando quieras desde Perfil.',
        aceptar: 'Entiendo el riesgo',
        peligro: true);
    if (ok) await AppScope.of(context).nube!.entrarModoLocal();
  }

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(26, 24, 26, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Image.asset('assets/icon/icon.png', height: 110),
                const SizedBox(height: 18),
                ShaderMask(
                  shaderCallback: (r) => p.gradienteAcento.createShader(r),
                  child: Text('Bienvenido a Rutacash',
                      textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: Colors.white)),
                ),
                const SizedBox(height: 10),
                Text('Elige cómo quieres usar la app:', textAlign: TextAlign.center, style: TextStyle(color: p.textoSuave)),
                const SizedBox(height: 18),
                _Opcion(
                  icono: Icons.cloud_done_outlined,
                  titulo: 'Con tu cuenta de Google (recomendado)',
                  texto: 'Tus datos se respaldan en la nube y se sincronizan solos. Puedes recuperarlos si cambias o pierdes el teléfono, '
                      'y recuperar el acceso si olvidas tu patrón o contraseña.',
                ),
                const SizedBox(height: 10),
                _Opcion(
                  icono: Icons.phone_android,
                  titulo: 'Solo en este teléfono',
                  texto: 'No necesitas cuenta. Pero tus datos solo existen aquí: si pierdes el teléfono o desinstalas la app, se pierden para siempre.',
                  advertencia: true,
                ),
                const SizedBox(height: 22),
                if (_ocupado)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  NeonButton(label: 'Continuar con Google', icon: Icons.login, height: 58, fontSize: 20, onPressed: _entrar),
                  const SizedBox(height: 10),
                  NeonButton(
                    label: 'Usar solo en este teléfono',
                    icon: Icons.phone_android,
                    outlined: true,
                    color: p.textoSuave,
                    height: 50,
                    fontSize: 17,
                    onPressed: _local,
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.egreso, fontWeight: FontWeight.w600)),
                ],
                const SizedBox(height: 18),
                Text('Necesitas internet solo para iniciar sesión. Luego la app funciona sin conexión y sincroniza cuando haya señal.',
                    textAlign: TextAlign.center, style: TextStyle(color: p.textoSuave, fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Opcion extends StatelessWidget {
  const _Opcion({required this.icono, required this.titulo, required this.texto, this.advertencia = false});
  final IconData icono;
  final String titulo, texto;
  final bool advertencia;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    final color = advertencia ? const Color(0xFFFF9800) : p.acento;
    return GlassCard(
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icono, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(texto, style: TextStyle(color: p.textoSuave, fontSize: 13)),
          ]),
        ),
      ]),
    );
  }
}
