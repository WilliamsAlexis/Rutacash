import 'package:flutter/material.dart';

import '../app_state.dart';
import 'reporte_imagen.dart';

/// Arma el comprobante de una carrera como imagen y abre el menú de compartir (WhatsApp, etc.).
Future<void> compartirComprobante(BuildContext context, int carreraId) async {
  final s = AppScope.of(context);
  final p = paletaDe(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final c = await s.db.carreraPorId(carreraId);
    if (c == null) {
      messenger.showSnackBar(const SnackBar(content: Text('No se encontró la carrera')));
      return;
    }
    final png = await comprobanteCarreraPng(c, conductor: s.usuario?.nombreCompleto, p: p);
    await compartirPng(png, 'comprobante_${c.id}', texto: 'Comprobante de carrera Rutacash');
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('No se pudo compartir: $e')));
  }
}
