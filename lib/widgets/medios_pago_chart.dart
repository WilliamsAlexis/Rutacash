import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/models.dart';
import '../utils/formatters.dart';
import 'dialogs.dart' show colorMedio, iconoMedio;
import 'compartible.dart';
import 'glass_card.dart';
import '../theme/tipografia.dart';

typedef DatosMedios = Map<String, ({int carreras, double total})>;

/// Gráfico de dona + leyenda: ¿por qué medio te pagan más? (por cantidad de carreras).
/// Con [plegable] arranca oculto y tiene botón Mostrar / Ocultar.
class MediosPagoCard extends StatefulWidget {
  const MediosPagoCard({super.key, required this.datos, this.titulo = 'Medios de pago', this.plegable = false});
  final DatosMedios datos;
  final String titulo;
  final bool plegable;

  @override
  State<MediosPagoCard> createState() => _MediosPagoCardState();
}

class _MediosPagoCardState extends State<MediosPagoCard> {
  late bool _abierto = !widget.plegable;

  @override
  Widget build(BuildContext context) => Compartible(nombre: 'medios_de_pago', builder: _contenido);

  Widget _contenido(BuildContext context, bool cap, Widget boton) {
    final abierto = _abierto || cap;
    final p = paletaDe(context);
    final datos = widget.datos;
    final totalCarreras = datos.values.fold<int>(0, (s, e) => s + e.carreras);
    // Ordenados de mayor a menor número de carreras.
    final orden = [for (final m in todosLosMedios) if (datos.containsKey(m)) m]
      ..sort((a, b) => datos[b]!.carreras.compareTo(datos[a]!.carreras));

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text(widget.titulo, style: Theme.of(context).textTheme.titleMedium)),
            boton,
            if (widget.plegable && !cap)
              TextButton.icon(
                onPressed: () => setState(() => _abierto = !_abierto),
                icon: AnimatedRotation(
                  turns: _abierto ? 0.5 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: const Icon(Icons.expand_more),
                ),
                label: Text(_abierto ? 'Ocultar' : 'Mostrar'),
              ),
          ]),
          if (abierto) ...[
            if (totalCarreras == 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('Aún no hay carreras para comparar.', style: TextStyle(color: p.textoSuave)),
              )
            else ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 190,
                child: Stack(alignment: Alignment.center, children: [
                  PieChart(
                    PieChartData(
                      sectionsSpace: 3,
                      centerSpaceRadius: 44,
                      sections: [
                        for (final m in orden)
                          PieChartSectionData(
                            value: datos[m]!.carreras.toDouble(),
                            color: colorMedio(m, p),
                            radius: 46,
                            // Porcentaje dentro de cada porción (se oculta si es muy pequeña).
                            showTitle: datos[m]!.carreras * 100 / totalCarreras >= 7,
                            title: '${(datos[m]!.carreras * 100 / totalCarreras).round()}%',
                            titleStyle: TextStyle(
                              fontFamily: Tipografia.titulo,
                              fontWeight: FontWeight.w700,
                              fontSize: 17,
                              color: Colors.white,
                              shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                            ),
                          ),
                      ],
                    ),
                    duration: const Duration(milliseconds: 600),
                  ),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('$totalCarreras',
                        style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 30)),
                    Text('carreras', style: TextStyle(color: p.textoSuave, fontSize: 12)),
                  ]),
                ]),
              ),
              const SizedBox(height: 8),
              for (final m in orden)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Icon(iconoMedio(m), size: 20, color: colorMedio(m, p)),
                    const SizedBox(width: 8),
                    Text(m, style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(width: 8),
                    Text('${(datos[m]!.carreras * 100 / totalCarreras).round()}%',
                        style: TextStyle(
                            fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 20, color: colorMedio(m, p))),
                    const SizedBox(width: 6),
                    Text('(${datos[m]!.carreras} ${datos[m]!.carreras == 1 ? 'carrera' : 'carreras'})',
                        style: TextStyle(color: p.textoSuave, fontSize: 12)),
                    const Spacer(),
                    Text(soles(datos[m]!.total),
                        style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 20)),
                  ]),
                ),
              const SizedBox(height: 4),
              Text('Te pagan más con ${orden.first} (${(datos[orden.first]!.carreras * 100 / totalCarreras).round()}% de tus carreras).',
                  style: TextStyle(color: colorMedio(orden.first, p), fontWeight: FontWeight.w700)),
            ],
          ],
        ],
      ),
    );
  }
}
