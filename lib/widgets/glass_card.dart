import 'dart:ui';

import 'package:flutter/material.dart';

import '../app_state.dart' show paletaDe;
import '../theme/tipografia.dart';

/// Fondo degradado con halos de luz neón detrás de todas las pantallas.
class FondoNeon extends StatelessWidget {
  const FondoNeon({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: p.gradienteFondo),
      child: Stack(
        children: [
          Positioned(
            top: -120,
            right: -90,
            child: _Halo(color: p.acento.withValues(alpha: p.claro ? 0.18 : 0.20), size: 320),
          ),
          Positioned(
            bottom: -140,
            left: -110,
            child: _Halo(color: p.acento2.withValues(alpha: p.claro ? 0.16 : 0.18), size: 360),
          ),
          child,
        ],
      ),
    );
  }
}

class _Halo extends StatelessWidget {
  const _Halo({required this.color, required this.size});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      );
}

/// Tarjeta de vidrio (glassmorphism) con borde y brillo neón suave.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.glow = false,
    this.onTap,
    this.radius = 22,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool glow;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    final borderRadius = BorderRadius.circular(radius);
    return Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: p.acento.withValues(alpha: glow ? 0.28 : 0.10),
            blurRadius: glow ? 26 : 14,
            spreadRadius: glow ? 1 : 0,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Material(
            color: p.vidrio,
            child: InkWell(
              onTap: onTap,
              child: Container(
                padding: padding,
                decoration: BoxDecoration(
                  borderRadius: borderRadius,
                  border: Border.all(color: p.borde, width: 1.2),
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón grande con degradado neón, pensado para tocar con una mano sobre la moto.
class NeonButton extends StatelessWidget {
  const NeonButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 64,
    this.outlined = false,
    this.color,
    this.fontSize = 22,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;
  final bool outlined;
  final Color? color; // si se da, reemplaza al degradado
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    final habilitado = onPressed != null;
    final fg = outlined ? (color ?? p.acento) : (p.claro ? Colors.white : const Color(0xFF031018));
    final radius = BorderRadius.circular(20);
    return Opacity(
      opacity: habilitado ? 1 : 0.45,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: outlined ? null : (color != null ? LinearGradient(colors: [color!, color!]) : p.gradienteAcento),
          border: outlined ? Border.all(color: color ?? p.acento, width: 1.6) : null,
          boxShadow: outlined || !habilitado
              ? null
              : [BoxShadow(color: (color ?? p.acento).withValues(alpha: 0.45), blurRadius: 22, spreadRadius: 0.5)],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: onPressed,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[Icon(icon, color: fg, size: fontSize + 4), const SizedBox(width: 10)],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: Tipografia.titulo,
                        fontWeight: FontWeight.w700,
                        fontSize: fontSize,
                        letterSpacing: 0.6,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Número que "sube" con animación suave cuando cambia su valor.
class NumeroAnimado extends StatefulWidget {
  const NumeroAnimado({super.key, required this.valor, required this.formato, this.style, this.color});
  final double valor;
  final String Function(double) formato;
  final TextStyle? style;
  final Color? color;

  @override
  State<NumeroAnimado> createState() => _NumeroAnimadoState();
}

class _NumeroAnimadoState extends State<NumeroAnimado> {
  late double _anterior = widget.valor;

  @override
  void didUpdateWidget(covariant NumeroAnimado old) {
    super.didUpdateWidget(old);
    if (old.valor != widget.valor) _anterior = old.valor;
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.style ??
        TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 40);
    return TweenAnimationBuilder<double>(
      key: ValueKey(widget.valor),
      tween: Tween(begin: _anterior, end: widget.valor),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(widget.formato(v), style: base.copyWith(color: widget.color ?? base.color)),
      ),
    );
  }
}
