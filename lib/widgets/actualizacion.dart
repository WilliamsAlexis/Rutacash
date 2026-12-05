import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';

import '../app_state.dart';
import '../utils/actualizador.dart';
import 'glass_card.dart';

/// Busca actualizaciones y, si hay, ofrece descargarla e instalarla.
Future<void> buscarActualizacion(BuildContext context) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const AlertDialog(
      content: Row(children: [
        CircularProgressIndicator(),
        SizedBox(width: 18),
        Expanded(child: Text('Buscando actualizaciones…')),
      ]),
    ),
  );
  ResultadoBusqueda? r;
  String? error;
  try {
    r = await Actualizador.buscar();
  } on ActualizadorException catch (e) {
    error = e.mensaje;
  } catch (_) {
    error = 'No se pudo buscar actualizaciones.';
  }
  if (!context.mounted) return;
  Navigator.of(context).pop(); // cierra "Buscando…"

  if (error != null) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('No se pudo comprobar'),
        content: Text(error!),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendido'))],
      ),
    );
    return;
  }
  final nueva = r!.nueva;
  if (nueva == null) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Estás al día ✅'),
        content: Text('Tienes la última versión (${r!.versionActual}).'),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Aceptar'))],
      ),
    );
    return;
  }
  final instalar = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Nueva versión ${nueva.version}'),
      content: SingleChildScrollView(
        child: Text('Tienes la ${r!.versionActual}.${nueva.notas.isEmpty ? '' : '\n\n${nueva.notas}'}\n\n'
            'Tus datos se conservan al actualizar.'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Más tarde')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Descargar e instalar')),
      ],
    ),
  );
  if (instalar == true && context.mounted) {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DescargaDialog(url: nueva.urlApk),
    );
  }
}

class _DescargaDialog extends StatefulWidget {
  const _DescargaDialog({required this.url});
  final String url;
  @override
  State<_DescargaDialog> createState() => _DescargaDialogState();
}

class _DescargaDialogState extends State<_DescargaDialog> {
  double? _progreso;
  String _texto = 'Iniciando descarga…';
  bool _terminado = false;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    try {
      OtaUpdate().execute(widget.url, destinationFilename: 'rutacash_update.apk').listen(
        (e) {
          if (!mounted) return;
          setState(() {
            switch (e.status) {
              case OtaStatus.DOWNLOADING:
                _progreso = (double.tryParse(e.value ?? '0') ?? 0) / 100;
                _texto = 'Descargando… ${e.value}%';
              case OtaStatus.INSTALLING:
                _texto = 'Abriendo instalador de Android…\nToca "Instalar" para terminar.';
                _progreso = 1;
                _terminado = true;
              case OtaStatus.INSTALLATION_DONE:
                _texto = 'Actualización instalada.';
                _terminado = true;
              case OtaStatus.ALREADY_RUNNING_ERROR:
                _texto = 'Ya hay una descarga en curso.';
                _error = true;
              case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
                _texto = 'Falta el permiso para instalar apps. Actívalo en los ajustes de Android y vuelve a intentar.';
                _error = true;
              case OtaStatus.CHECKSUM_ERROR:
                _texto = 'El archivo descargado está dañado. Intenta de nuevo.';
                _error = true;
              case OtaStatus.INTERNAL_ERROR:
              case OtaStatus.DOWNLOAD_ERROR:
              case OtaStatus.INSTALLATION_ERROR:
              case OtaStatus.CANCELED:
                _texto = 'No se pudo completar la descarga o instalación. Revisa tu conexión e intenta de nuevo.';
                _error = true;
            }
          });
        },
        onError: (_) {
          if (mounted) {
            setState(() {
              _texto = 'No se pudo descargar la actualización.';
              _error = true;
            });
          }
        },
      );
    } catch (_) {
      _texto = 'No se pudo iniciar la descarga.';
      _error = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return AlertDialog(
      title: const Text('Actualizando Rutacash'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!_error) LinearProgressIndicator(value: _progreso, color: p.acento, minHeight: 8, borderRadius: BorderRadius.circular(8)),
        const SizedBox(height: 14),
        Text(_texto),
      ]),
      actions: [
        if (_terminado || _error) TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
      ],
    );
  }
}
