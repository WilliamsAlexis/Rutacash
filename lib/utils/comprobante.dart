import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/models.dart';
import 'reporte_imagen.dart';

/// Comprobante del pago de varias carreras de un cliente (imagen para compartir).
Future<void> compartirComprobanteCobro(BuildContext context, CobroRealizado cobro, String cliente) async {
  final s = AppScope.of(context);
  final p = paletaDe(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final carreras = await s.db.carrerasPorIds(cobro.carreraIds);
    final png = await comprobanteCobroPng(cobro, carreras, cliente: cliente, conductor: s.usuario?.nombreCompleto, p: p);
    await compartirPng(png, 'comprobante_pago_${cliente.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}',
        texto: 'Comprobante de pago Rutacash');
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('No se pudo compartir: $e')));
  }
}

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
