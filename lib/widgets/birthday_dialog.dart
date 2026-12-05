import 'dart:math';

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import 'glass_card.dart';

/// Diálogo de cumpleaños con confeti. Se cierra con un botón.
class BirthdayDialog extends StatefulWidget {
  const BirthdayDialog({super.key, required this.nombre});
  final String nombre;

  @override
  State<BirthdayDialog> createState() => _BirthdayDialogState();
}

class _BirthdayDialogState extends State<BirthdayDialog> {
  final _confeti = ConfettiController(duration: const Duration(seconds: 6));

  @override
  void initState() {
    super.initState();
    _confeti.play();
  }

  @override
  void dispose() {
    _confeti.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Material(
              color: Colors.transparent,
              child: GlassCard(
                glow: true,
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('🎂', style: TextStyle(fontSize: 64)),
                    const SizedBox(height: 8),
                    Text(
                      '¡Feliz cumpleaños, ${widget.nombre}! 🎂🎉',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text('Que tengas un día lleno de buenas carreras.',
                        textAlign: TextAlign.center, style: TextStyle(color: p.textoSuave)),
                    const SizedBox(height: 20),
                    NeonButton(label: 'Cerrar', height: 54, onPressed: () => Navigator.of(context).pop()),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Confeti cayendo desde arriba.
        ConfettiWidget(
          confettiController: _confeti,
          blastDirection: pi / 2,
          blastDirectionality: BlastDirectionality.explosive,
          emissionFrequency: 0.06,
          numberOfParticles: 18,
          maxBlastForce: 22,
          minBlastForce: 6,
          gravity: 0.25,
          colors: [p.acento, p.acento2, Colors.amber, Colors.pinkAccent, Colors.greenAccent],
        ),
      ],
    );
  }
}

/// Muestra el diálogo de cumpleaños.
Future<void> mostrarCumpleanios(BuildContext context, String nombre) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 400),
    transitionBuilder: (_, a, __, child) =>
        ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.elasticOut), child: child),
    pageBuilder: (_, __, ___) => BirthdayDialog(nombre: nombre),
  );
}
