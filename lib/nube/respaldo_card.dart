import 'package:flutter/material.dart';

import '../app_state.dart';
import '../utils/formatters.dart';
import '../utils/lima_time.dart';
import '../widgets/dialogs.dart';
import '../widgets/glass_card.dart';
import 'inicio_google.dart';
import 'respaldo_nube.dart';

/// Sección "Respaldo en la nube" del Perfil: iniciar sesión con Google, respaldar, restaurar y borrar.
class RespaldoNubeCard extends StatefulWidget {
  const RespaldoNubeCard({super.key});
  @override
  State<RespaldoNubeCard> createState() => _RespaldoNubeCardState();
}

class _RespaldoNubeCardState extends State<RespaldoNubeCard> {
  String? _mensaje;
  bool _esError = false;

  void _decir(String t, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _mensaje = t;
      _esError = error;
    });
  }

  Future<void> _ejecutar(Future<void> Function() f) async {
    try {
      await f();
    } on NubeError catch (e) {
      _decir(e.mensaje, error: true);
    } catch (e) {
      _decir('Ocurrió un error: $e', error: true);
    }
  }

  String _cuando(DateTime? d) {
    if (d == null) return 'Aún no hay respaldo';
    final hoy = LimaTime.hoy();
    final dia = LimaTime.diaDe(d);
    final hora = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return dia == hoy ? 'hoy a las $hora' : '${fechaCorta(d)} $hora';
  }

  Future<void> _iniciar(AppState s) => _ejecutar(() async {
        final msg = await iniciarSesionGoogle(context, s);
        if (msg != null) _decir(msg);
      });

  Future<void> _elegirRed(RespaldoNube nube) async {
    final elegida = await showDialog<PoliticaRed>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Sincronizar automáticamente'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text('Elige con qué conexión se suben solos tus datos. Sin internet la app sigue funcionando y sube todo al detectar señal.',
                style: TextStyle(fontSize: 13)),
          ),
          RadioGroup<PoliticaRed>(
            groupValue: nube.politicaRed,
            onChanged: (v) => Navigator.pop(ctx, v),
            child: Column(children: [
              for (final op in PoliticaRed.values) RadioListTile<PoliticaRed>(value: op, title: Text(op.etiqueta)),
            ]),
          ),
        ],
      ),
    );
    if (elegida != null && elegida != nube.politicaRed) {
      await nube.definirPolitica(elegida);
      _decir('Sincronización: ${elegida.etiqueta.toLowerCase()}.');
    }
  }

  Future<void> _sincronizar(AppState s) => _ejecutar(() async {
        final subio = await s.nube!.sincronizarAhora(s.db);
        _decir(subio ? 'Sincronizado: tus datos están en la nube.' : 'Ya estaba todo sincronizado.');
      });

  Future<void> _restaurar(AppState s) => _ejecutar(() async {
        final nube = s.nube!;
        final meta = await nube.metaRemota();
        if (meta == null) {
          _decir('No hay ningún respaldo en tu cuenta.', error: true);
          return;
        }
        if (!mounted) return;
        final ok = await confirmar(context,
            titulo: 'Restaurar desde la nube',
            mensaje: 'Se reemplazarán TODOS los datos de este teléfono por el respaldo del ${_cuando(meta.fecha)}:\n${nube.describir(meta)}.',
            aceptar: 'Restaurar',
            peligro: true);
        if (!ok) return;
        await s.restaurarDeNube();
        await nube.marcarResuelto();
        _decir('Datos restaurados desde la nube.');
      });

  Future<void> _borrarNube(AppState s) => _ejecutar(() async {
        final ok = await confirmar(context,
            titulo: 'Borrar mi respaldo de la nube',
            mensaje: 'Se eliminará la copia guardada en tu cuenta de Google. Los datos de este teléfono no se tocan, y la sincronización automática se desactivará para que la copia no se vuelva a crear sola.',
            aceptar: 'Borrar de la nube',
            peligro: true);
        if (!ok) return;
        await s.nube!.borrarNube();
        // Si siguiera sincronizando solo, la copia se volvería a crear con el próximo cambio.
        await s.nube!.definirPolitica(PoliticaRed.manual);
        _decir('Respaldo borrado de la nube. La sincronización automática quedó desactivada: actívala cuando quieras volver a respaldar.');
      });

  Future<void> _cerrar(AppState s) => _ejecutar(() async {
        final ok = await confirmar(context,
            titulo: 'Cerrar sesión',
            mensaje: 'Para volver a usar Rutacash tendrás que iniciar sesión con Google otra vez. Tus datos del teléfono no se borran.'
                '${s.nube!.pendiente ? '\n\nATENCIÓN: hay datos sin sincronizar y no se subirán si cierras sesión ahora. Cancela y toca "Sincronizar ahora" primero.' : ''}',
            aceptar: 'Cerrar sesión');
        if (!ok) return;
        await s.nube!.cerrarSesion();
      });

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final nube = s.nube!;
    final p = paletaDe(context);
    return ListenableBuilder(
      listenable: nube,
      builder: (context, _) {
        final c = nube.cuenta;
        final ocupado = nube.ocupado;
        Widget accion(String texto, IconData icono, VoidCallback f, {bool peligro = false}) => ListTile(
              dense: true,
              enabled: !ocupado,
              leading: Icon(icono, color: peligro ? p.egreso : p.acento),
              title: Text(texto, style: peligro ? TextStyle(color: p.egreso) : null),
              onTap: ocupado ? null : f,
            );
        return GlassCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            if (c == null) ...[
              ListTile(
                leading: Icon(nube.modoLocal ? Icons.warning_amber_rounded : Icons.cloud_off_outlined, color: nube.modoLocal ? const Color(0xFFFF9800) : null),
                title: Text(nube.modoLocal ? 'Modo local: sin respaldo' : 'Sin sesión'),
                subtitle: Text(nube.modoLocal
                    ? 'Tus datos solo están en este teléfono. Si lo pierdes o desinstalas la app, se pierden. Inicia sesión con Google para respaldarlos.'
                    : 'Inicia sesión con Google para guardar una copia de seguridad en la nube.'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: NeonButton(
                  label: ocupado ? 'Conectando…' : 'Iniciar sesión con Google',
                  icon: Icons.login,
                  height: 54,
                  fontSize: 18,
                  onPressed: ocupado ? null : () => _iniciar(s),
                ),
              ),
            ] else ...[
              ListTile(
                leading: Icon(Icons.cloud_done_outlined, color: p.acento),
                title: Text(c.nombre?.isNotEmpty == true ? c.nombre! : c.correo),
                subtitle: Text('${c.correo}\nÚltima sincronización: ${_cuando(nube.ultimoRespaldo)}'),
                isThreeLine: true,
                trailing: ocupado ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)) : null,
              ),
              Divider(height: 1, color: p.borde),
              ListTile(
                dense: true,
                leading: Icon(nube.pendiente ? Icons.cloud_sync_outlined : Icons.cloud_done_outlined, color: nube.pendiente ? const Color(0xFFFF9800) : p.acento),
                title: Text(nube.pendiente ? 'Hay datos sin sincronizar' : 'Todo sincronizado'),
                subtitle: Text(nube.pendiente
                    ? (nube.ultimaRed == TipoRed.ninguna ? 'Sin conexión: se subirán solos cuando haya señal.' : 'Aún no se han subido los últimos cambios.')
                    : 'Lo que ingresas, editas o borras se sube solo.'),
              ),
              accion('Sincronizar ahora', Icons.sync, () => _sincronizar(s)),
              accion('Restaurar desde la nube', Icons.cloud_download_outlined, () => _restaurar(s)),
              ListTile(
                leading: Icon(Icons.network_check, color: p.acento),
                title: const Text('Sincronizar automáticamente'),
                subtitle: Text(nube.politicaRed.etiqueta),
                trailing: const Icon(Icons.arrow_drop_down),
                enabled: !ocupado,
                onTap: ocupado ? null : () => _elegirRed(nube),
              ),
              Divider(height: 1, color: p.borde),
              accion('Borrar mi respaldo de la nube', Icons.delete_outline, () => _borrarNube(s), peligro: true),
              accion('Cerrar sesión', Icons.logout, () => _cerrar(s)),
            ],
            if (_mensaje != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: Text(_mensaje!, style: TextStyle(color: _esError ? p.egreso : p.textoSuave, fontSize: 13, fontWeight: FontWeight.w600)),
              )
            else if (nube.ultimoError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: Text('Último intento: ${nube.ultimoError}', style: TextStyle(color: p.egreso, fontSize: 12)),
              ),
          ]),
        );
      },
    );
  }
}
