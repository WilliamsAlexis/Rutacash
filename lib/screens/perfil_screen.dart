import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../models/models.dart';
import '../nube/respaldo_card.dart';
import '../nube/respaldo_nube.dart';
import '../seguridad/seguridad_card.dart';
import '../theme/app_themes.dart';
import '../theme/tipografia.dart';
import '../utils/formatters.dart';
import '../utils/lima_time.dart';
import '../widgets/actualizacion.dart';
import '../widgets/dialogs.dart';
import '../widgets/formulario_usuario.dart';
import '../widgets/foto_perfil.dart';
import '../widgets/glass_card.dart';
import '../widgets/selector_icono.dart';
import 'recortar_foto_screen.dart';

/// Perfil: datos del usuario, apariencia (tema), respaldo local y borrado de datos.
class PerfilScreen extends StatelessWidget {
  const PerfilScreen({super.key});

  void _msg(BuildContext c, String t) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = paletaDe(context);
    final u = s.usuario!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      children: [
        Text('Perfil', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 14),

        // ── Datos ──
        GlassCard(
          glow: true,
          child: Column(
            children: [
              Row(children: [
                GestureDetector(
                  onTap: () => _opcionesFoto(context, s),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const FotoPerfil(radius: 34),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: CircleAvatar(
                          radius: 12,
                          backgroundColor: p.acento,
                          child: Icon(Icons.camera_alt, size: 14, color: p.claro ? Colors.white : const Color(0xFF031018)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(u.nombreCompleto, style: Theme.of(context).textTheme.titleLarge),
                    Text('${u.sexo.etiqueta} · ${LimaTime.edad(u.fechaNacimiento)} años',
                        style: TextStyle(color: p.textoSuave)),
                    Text('Nació el ${fechaCorta(u.fechaNacimiento)}', style: TextStyle(color: p.textoSuave)),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              NeonButton(
                label: 'Editar mis datos',
                icon: Icons.edit,
                height: 52,
                fontSize: 19,
                outlined: true,
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _EditarPerfil())),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ── Personalización (cada opción abre una ventana flotante) ──
        Text('Personalizar', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        GlassCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            ListTile(
              leading: Icon(Icons.palette_outlined, color: p.acento),
              title: const Text('Apariencia'),
              subtitle: Text('${paletaPorId(s.theme.idColor).nombre} · ${s.theme.modoClaro ? 'Claro' : 'Oscuro'}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _ventanaFlotante(context, 'Apariencia', 'Elige el modo y el color de la app.', (_) => const _PanelApariencia()),
            ),
            Divider(height: 1, color: p.borde),
            ListTile(
              leading: Icon(Icons.text_fields, color: p.acento),
              title: const Text('Tipo de letra'),
              subtitle: Text(fuentePorId(s.theme.idFuente).nombre),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _ventanaFlotante(context, 'Tipo de letra', 'Elige la letra que te resulte más cómoda de leer.', (_) => const _PanelFuente()),
            ),
            Divider(height: 1, color: p.borde),
            ListTile(
              leading: Icon(Icons.apps, color: p.acento),
              title: const Text('Ícono de la app'),
              subtitle: const Text('Colores y diseños para el ícono'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _ventanaFlotante(context, 'Ícono de la app', 'Elige el color y el diseño que más te guste.', (_) => const SelectorIcono()),
            ),
          ]),
        ),
        const SizedBox(height: 20),

        // ── Seguridad ──
        Text('Seguridad', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text('Tu número, patrón, contraseña y huella.', style: TextStyle(color: p.textoSuave, fontSize: 13)),
        const SizedBox(height: 10),
        const SeguridadCard(),
        const SizedBox(height: 20),

        // ── Actualizaciones ──
        Text('Actualizaciones', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        GlassCard(
          padding: EdgeInsets.zero,
          child: FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snap) => ListTile(
              leading: Icon(Icons.system_update, color: p.acento),
              title: const Text('Buscar actualizaciones'),
              subtitle: Text('Versión instalada: ${snap.data?.version ?? '…'} · requiere internet'),
              onTap: () => buscarActualizacion(context),
            ),
          ),
        ),
        const SizedBox(height: 20),

        // ── Respaldo ──
        Text('Respaldo local', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text('Sin internet: se guarda un archivo en tu celular.', style: TextStyle(color: p.textoSuave, fontSize: 13)),
        const SizedBox(height: 10),
        GlassCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            ListTile(
              leading: Icon(Icons.upload_file, color: p.acento),
              title: const Text('Exportar mis datos'),
              subtitle: const Text('Crea un archivo .json para guardarlo'),
              onTap: () => _exportar(context, s),
            ),
            Divider(height: 1, color: p.borde),
            ListTile(
              leading: Icon(Icons.download, color: p.acento),
              title: const Text('Restaurar desde archivo'),
              subtitle: const Text('Reemplaza los datos actuales'),
              onTap: () => _restaurar(context, s),
            ),
          ]),
        ),
        const SizedBox(height: 20),

        // ── Respaldo en la nube ──
        if (s.nube != null) ...[
          Text('Respaldo en la nube', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text('Una copia de seguridad en tu cuenta de Google. Opcional.', style: TextStyle(color: p.textoSuave, fontSize: 13)),
          const SizedBox(height: 10),
          const RespaldoNubeCard(),
          const SizedBox(height: 20),
        ],

        // ── Zona de peligro ──
        NeonButton(
          label: 'Borrar historial de carreras',
          icon: Icons.delete_sweep,
          outlined: true,
          color: p.egreso,
          height: 56,
          fontSize: 19,
          onPressed: () => _borrarHistorial(context, s),
        ),
        const SizedBox(height: 12),
        NeonButton(
          label: 'Borrar todos mis datos',
          icon: Icons.delete_forever,
          outlined: true,
          color: p.egreso,
          height: 56,
          fontSize: 19,
          onPressed: () => _borrar(context, s),
        ),
        const SizedBox(height: 18),
        Center(child: Text('Rutacash · tus datos están en tu celular y en tu respaldo de Google', style: TextStyle(color: p.textoSuave, fontSize: 12))),
      ],
    );
  }

  /// Menú de la foto: elegir de la galería (con recorte circular) o quitarla.
  Future<void> _opcionesFoto(BuildContext context, AppState s) async {
    final op = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: const Text('Elegir de la galería'),
            onTap: () => Navigator.pop(ctx, 'g'),
          ),
          if (s.fotoPerfil != null)
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Quitar foto'),
              onTap: () => Navigator.pop(ctx, 'q'),
            ),
        ]),
      ),
    );
    if (op == null || !context.mounted) return;
    try {
      if (op == 'q') {
        await s.quitarFoto();
        return;
      }
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2048, maxHeight: 2048);
      if (x == null || !context.mounted) return;
      final png = await Navigator.of(context).push<Uint8List>(
        MaterialPageRoute(builder: (_) => RecortarFotoScreen(archivo: File(x.path))),
      );
      if (png != null) await s.guardarFoto(png);
      try {
        await File(x.path).delete(); // copia temporal del selector
      } catch (_) {}
    } catch (e) {
      if (context.mounted) _msg(context, 'No se pudo cargar la imagen');
    }
  }

  Future<void> _exportar(BuildContext context, AppState s) async {
    try {
      final json = await s.db.exportarJson();
      final dir = await getTemporaryDirectory();
      final sello = LimaTime.ahoraTexto().replaceAll(RegExp(r'[: ]'), '-');
      final f = File('${dir.path}/rutacash-respaldo-$sello.json');
      await f.writeAsString(json);
      // Abre el menú de Android para guardar el archivo (Archivos, Drive, WhatsApp, etc.).
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: 'Respaldo Rutacash'));
      if (await f.exists()) await f.delete(); // no dejar archivos temporales
    } catch (e) {
      if (context.mounted) _msg(context, 'No se pudo exportar: $e');
    }
  }

  Future<void> _restaurar(BuildContext context, AppState s) async {
    try {
      final r = await FilePicker.pickFile(type: FileType.any);
      if (r == null || r.path == null) return;
      final texto = await File(r.path!).readAsString();
      if (!context.mounted) return;
      final ok = await confirmar(context,
          titulo: 'Restaurar respaldo',
          mensaje: 'Se reemplazarán todos los datos actuales por los del archivo. ¿Continuar?',
          aceptar: 'Restaurar',
          peligro: true,
          estado: s);
      if (!ok) return;
      await s.restaurar(texto);
      if (context.mounted) _msg(context, 'Datos restaurados correctamente');
    } on FormatException catch (e) {
      if (context.mounted) _msg(context, e.message);
    } catch (e) {
      if (context.mounted) _msg(context, 'No se pudo restaurar el archivo');
    }
  }

  Future<void> _borrarHistorial(BuildContext context, AppState s) async {
    final ok = await confirmar(context,
        titulo: 'Borrar historial',
        mensaje: 'Se eliminarán todos tus turnos, carreras, gastos y carreras (incluidas las pendientes de cobro de clientes) para empezar de nuevo. '
            'Tu perfil, tu tema y tus clientes con sus adelantos se conservan. Esta acción no se puede deshacer.',
        aceptar: 'Sí, borrar historial',
        peligro: true,
        estado: s,
        total: true);
    if (!ok) return;
    await s.borrarHistorial();
    if (context.mounted) _msg(context, 'Historial borrado. Puedes empezar de nuevo.');
  }

  Future<void> _borrar(BuildContext context, AppState s) async {
    final conNube = s.nube?.conSesion == true;
    final a = await confirmar(context,
        titulo: 'Borrar todos mis datos',
        mensaje: 'Se eliminarán tu perfil, turnos, carreras, gastos y clientes de este celular.',
        aceptar: 'Continuar',
        peligro: true,
        estado: s,
        total: true);
    if (!a || !context.mounted) return;
    // Con sesión, se pregunta si la copia de la nube también se borra (lo normal, para que ambas queden iguales).
    var borrarNube = conNube;
    final b = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('¿Estás completamente seguro?'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Esta acción no se puede deshacer. Si quieres conservar algo, exporta un respaldo antes.'),
            if (conNube) ...[
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: borrarNube,
                onChanged: (v) => setSt(() => borrarNube = v ?? true),
                title: const Text('Borrar también mi respaldo de la nube', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(borrarNube
                    ? 'No quedará ninguna copia.'
                    : 'La copia de la nube se conserva: podrás restaurarla al volver a iniciar sesión.'),
              ),
            ] else if (s.nube?.modoLocal == true) ...[
              const SizedBox(height: 8),
              const Text('Estás en modo local: no hay copia en la nube, no se podrá recuperar.', style: TextStyle(fontWeight: FontWeight.w700)),
            ],
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: paletaDe(ctx).egreso),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sí, borrar todo'),
            ),
          ],
        ),
      ),
    );
    if (b != true) return;
    try {
      await s.borrarTodo(borrarNube: borrarNube); // la app vuelve a la pantalla de inicio
    } on NubeError catch (e) {
      if (context.mounted) _msg(context, 'No se borró nada: ${e.mensaje}');
    }
  }
}

/// Ventana flotante con título, botón X y contenido que se desplaza (para no llenar la pantalla de Perfil).
Future<void> _ventanaFlotante(BuildContext context, String titulo, String subtitulo, WidgetBuilder cuerpo) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 250),
    transitionBuilder: (_, a, __, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutCubic), child: child),
    ),
    pageBuilder: (ctx, _, __) {
      final p = paletaDe(ctx);
      return SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Material(
              color: Colors.transparent,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 460, maxHeight: MediaQuery.of(ctx).size.height * 0.82),
                child: GlassCard(
                  glow: true,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(titulo, style: Theme.of(ctx).textTheme.titleLarge)),
                      IconButton(
                        key: const Key('cerrar_ventana'),
                        tooltip: 'Cerrar',
                        icon: Icon(Icons.close, color: p.textoSuave),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ]),
                    Text(subtitulo, style: TextStyle(color: p.textoSuave, fontSize: 13)),
                    const SizedBox(height: 12),
                    Flexible(
                      child: SingleChildScrollView(
                        child: cuerpo(ctx),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _PanelApariencia extends StatelessWidget {
  const _PanelApariencia();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Column(children: [
      SizedBox(
        width: double.infinity,
        child: SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, icon: Icon(Icons.dark_mode), label: Text('Oscuro')),
            ButtonSegment(value: true, icon: Icon(Icons.light_mode), label: Text('Claro')),
          ],
          selected: {s.theme.modoClaro},
          onSelectionChanged: (v) => s.theme.elegirModo(v.first),
        ),
      ),
      const SizedBox(height: 12),
      // Dos columnas de altura fija (sin huecos sobrantes).
      LayoutBuilder(
        builder: (context, c) {
          final ancho = (c.maxWidth - 10) / 2;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final t in temas)
                SizedBox(
                  width: ancho,
                  height: 62,
                  child: _TemaTile(
                    t: t.enModo(s.theme.modoClaro),
                    activo: t.id == s.theme.idColor,
                    onTap: () => s.theme.elegir(t.id),
                  ),
                ),
            ],
          );
        },
      ),
    ]);
  }
}

class _PanelFuente extends StatelessWidget {
  const _PanelFuente();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Column(children: [
      for (final f in fuentes)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _FuenteTile(f: f, activo: f.id == s.theme.idFuente, onTap: () => s.theme.elegirFuente(f.id)),
        ),
    ]);
  }
}

class _FuenteTile extends StatelessWidget {
  const _FuenteTile({required this.f, required this.activo, required this.onTap});
  final Fuente f;
  final bool activo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return GlassCard(
      onTap: onTap,
      glow: activo,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f.nombre, style: TextStyle(fontFamily: f.cuerpo, fontWeight: FontWeight.w600, fontSize: 14, color: p.textoSuave)),
            Text('S/ 125.50 · Carrera', style: TextStyle(fontFamily: f.titulo, fontWeight: FontWeight.w700, fontSize: 22, color: p.texto)),
          ]),
        ),
        if (activo) Icon(Icons.check_circle, color: p.acento),
      ]),
    );
  }
}

class _TemaTile extends StatelessWidget {
  const _TemaTile({required this.t, required this.activo, required this.onTap});
  final RutaPalette t;
  final bool activo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(colors: [t.fondoA, t.fondoB]),
        border: Border.all(color: activo ? t.acento : t.acento.withValues(alpha: 0.25), width: activo ? 2.4 : 1),
        boxShadow: activo ? [BoxShadow(color: t.acento.withValues(alpha: 0.45), blurRadius: 16)] : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: t.gradienteAcento),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(t.nombre,
                    style: TextStyle(color: t.texto, fontWeight: FontWeight.w700, fontSize: 13.5)),
              ),
              if (activo) Icon(Icons.check_circle, color: t.acento, size: 20),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Edición de datos del usuario (con validación). Si cambia el sexo, ofrece el tema sugerido.
class _EditarPerfil extends StatelessWidget {
  const _EditarPerfil();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Editar mis datos')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: FormularioUsuario(
          inicial: s.usuario,
          textoBoton: 'Guardar cambios',
          onGuardar: (u) async {
            final cambioSexo = await s.actualizarUsuario(u);
            if (!context.mounted) return;
            if (cambioSexo) {
              final sugerido = temaSugerido(u.sexo);
              if (s.theme.paleta.id != sugerido) {
                final nombreTema = paletaPorId(sugerido).nombre;
                // Pregunta; nunca cambia el tema automáticamente.
                final cambiar = await confirmar(context,
                    titulo: 'Cambiar de tema',
                    mensaje: '¿Quieres cambiar también al tema sugerido "$nombreTema"?',
                    aceptar: 'Sí, cambiar');
                if (cambiar) await s.theme.elegir(sugerido);
              }
            }
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Datos actualizados')));
              Navigator.of(context).pop();
            }
          },
        ),
      ),
    );
  }
}
