import 'package:flutter/material.dart';

import '../app_state.dart';
import '../utils/icono_app.dart';
import 'dialogs.dart';
import 'glass_card.dart';

/// Cuadrícula para elegir el ícono de la app (distintos colores y diseños).
class SelectorIcono extends StatefulWidget {
  const SelectorIcono({super.key});
  @override
  State<SelectorIcono> createState() => _SelectorIconoState();
}

class _SelectorIconoState extends State<SelectorIcono> {
  String? _actual;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    iconoActual().then((v) => mounted ? setState(() => _actual = v) : null);
  }

  Future<void> _elegir(IconoApp i) async {
    if (_ocupado || i.id == _actual) return;
    final ok = await confirmar(context,
        titulo: 'Cambiar el ícono',
        mensaje: 'Se usará el ícono "${i.nombre}". Tu lanzador de Android puede tardar unos segundos en mostrarlo '
            'y, si lo tenías en la pantalla de inicio, tal vez debas volver a agregarlo desde el menú de aplicaciones.',
        aceptar: 'Cambiar');
    if (!ok || !mounted) return;
    setState(() => _ocupado = true);
    final mensajes = ScaffoldMessenger.of(context);
    try {
      await cambiarIconoApp(i.id);
      if (mounted) setState(() => _actual = i.id);
      mensajes.showSnackBar(SnackBar(content: Text('Ícono "${i.nombre}" aplicado')));
    } catch (e) {
      mensajes.showSnackBar(SnackBar(content: Text('No se pudo cambiar el ícono: $e')));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return GlassCard(
      child: LayoutBuilder(builder: (context, c) {
        const columnas = 4;
        const sep = 12.0;
        final lado = (c.maxWidth - sep * (columnas - 1)) / columnas;
        return Wrap(spacing: sep, runSpacing: 14, children: [
          for (final i in iconosApp)
            SizedBox(
              width: lado,
              child: GestureDetector(
                onTap: () => _elegir(i),
                child: Column(children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(lado * 0.28),
                      border: Border.all(color: i.id == _actual ? p.acento : Colors.transparent, width: 2.5),
                    ),
                    child: Stack(alignment: Alignment.bottomRight, children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(lado * 0.24),
                        child: Image.asset(i.asset, width: lado - 6, height: lado - 6, fit: BoxFit.cover),
                      ),
                      if (i.id == _actual)
                        Container(
                          margin: const EdgeInsets.all(3),
                          decoration: BoxDecoration(color: p.acento, shape: BoxShape.circle),
                          child: Icon(Icons.check, size: 16, color: p.claro ? Colors.white : const Color(0xFF031018)),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 4),
                  Text(i.nombre, textAlign: TextAlign.center, maxLines: 2, style: TextStyle(fontSize: 11, color: p.textoSuave)),
                ]),
              ),
            ),
        ]);
      }),
    );
  }
}
