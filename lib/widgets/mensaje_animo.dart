import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/models.dart';
import '../theme/tipografia.dart';
import '../utils/formatters.dart';
import 'glass_card.dart';

/// Mensaje corto con emojis según cómo va el día: festeja si hay ganancia y anima si se va perdiendo.
class MensajeAnimo {
  final String emojis;
  final String texto;
  final bool bien; // true: ganancia · false: pérdida o día parejo
  const MensajeAnimo(this.emojis, this.texto, this.bien);
}

/// Devuelve el mensaje del día o null si aún no hay movimientos. [variante] elige entre frases del mismo nivel
/// (se usa la cantidad de movimientos, así la frase no cambia en cada redibujo, solo al registrar algo).
MensajeAnimo? mensajeDelDia(ResumenTurno? r, {int variante = 0}) {
  if (r == null || (r.carreras.isEmpty && r.gastos.isEmpty)) return null;
  final neto = r.neto;
  final cerrado = !r.turno.abierto;
  T pick<T>(List<T> l) => l[variante.abs() % l.length];

  if (neto > 0.004) {
    final monto = soles(neto);
    if (neto >= 120) {
      return pick([
        MensajeAnimo('🤩🏆💸', cerrado ? '¡Día espectacular! Cerraste con $monto de ganancia.' : '¡Día espectacular! Ya llevas $monto de ganancia.', true),
        MensajeAnimo('🔥🚀💰', '¡Estás imparable! $monto de ganancia. ¡Sigue así!', true),
      ]);
    }
    if (neto >= 60) {
      return pick([
        MensajeAnimo('🔥💰😎', '¡Excelente día! Llevas $monto de ganancia.', true),
        MensajeAnimo('🎉💪🏍️', '¡Muy bien, campeón! $monto a tu favor.', true),
      ]);
    }
    if (neto >= 20) {
      return pick([
        MensajeAnimo('💪😄✨', '¡Te está yendo bien! $monto de ganancia.', true),
        MensajeAnimo('👏🛵💚', '¡Vas muy bien! Ya sumas $monto de ganancia.', true),
      ]);
    }
    return pick([
      MensajeAnimo('🚀🙂', '¡Buen comienzo! Ya estás en verde con $monto.', true),
      MensajeAnimo('🌱😊', '¡Vas ganando! $monto a tu favor, sigue sumando.', true),
    ]);
  }
  if (neto < -0.004) {
    final monto = soles(neto.abs());
    if (cerrado) {
      return pick([
        MensajeAnimo('🌅💪', 'Hoy fue un día difícil (−$monto), pero mañana será mejor. ¡Descansa!', false),
        MensajeAnimo('🌟🤝', 'No todos los días son iguales. Mañana vuelves con todo. ¡Ánimo!', false),
      ]);
    }
    return pick([
      MensajeAnimo('💪🏍️🙏', '¡Ánimo! Vas con −$monto, pero las carreras vienen. No te rindas.', false),
      MensajeAnimo('🌈😉🛵', 'Un mal momento no define tu día. ¡Falta poco para remontar!', false),
      MensajeAnimo('🔋💛🚦', 'Tranquilo, hay tiempo: una buena carrera y cambias el día. ¡Tú puedes!', false),
    ]);
  }
  return const MensajeAnimo('⚖️🙂', 'Vas parejo, ni ganas ni pierdes. ¡La próxima carrera te pone en verde!', false);
}

/// Tarjeta con el mensaje del día (no se muestra si todavía no hay movimientos).
class TarjetaAnimo extends StatelessWidget {
  const TarjetaAnimo({super.key, required this.resumen});
  final ResumenTurno? resumen;

  @override
  Widget build(BuildContext context) {
    final r = resumen;
    final m = mensajeDelDia(r, variante: r == null ? 0 : r.carreras.length + r.gastos.length);
    if (m == null) return const SizedBox.shrink();
    final p = paletaDe(context);
    final color = m.bien ? p.ingreso : p.acento;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Text(m.emojis, style: const TextStyle(fontSize: 28)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(m.texto,
                style: TextStyle(fontFamily: Tipografia.cuerpo, fontWeight: FontWeight.w600, fontSize: 14.5, color: color, height: 1.25)),
          ),
        ]),
      ),
    );
  }
}
