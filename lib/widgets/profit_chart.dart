import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/models.dart';
import '../theme/app_themes.dart';
import '../utils/formatters.dart';
import '../utils/lima_time.dart';
import 'compartible.dart';
import 'glass_card.dart';

enum Periodo { hoy, semana, mes }

/// Gráfico de ganancia con selector Hoy / Semana / Mes (animado, con los colores del tema).
class GananciaChart extends StatefulWidget {
  const GananciaChart({super.key, this.plegable = false});

  /// Si es true, arranca oculto con botón "Mostrar" / "Ocultar".
  final bool plegable;
  @override
  State<GananciaChart> createState() => _GananciaChartState();
}

class _GananciaChartState extends State<GananciaChart> {
  late bool _abierto = !widget.plegable;
  Periodo _periodo = Periodo.hoy;
  List<GananciaDia> _dias = [];
  Object? _huella; // para recargar cuando cambian los datos de hoy

  Future<void> _cargar(AppState s) async {
    if (_periodo == Periodo.hoy) return;
    final d = await s.db.gananciaPorDia(_periodo == Periodo.semana ? 7 : 30);
    if (mounted) setState(() => _dias = d);
  }

  @override
  Widget build(BuildContext context) => Compartible(nombre: 'ganancia_${_periodo.name}', builder: _contenido);

  Widget _contenido(BuildContext context, bool cap, Widget boton) {
    final abierto = _abierto || cap;
    final s = AppScope.of(context);
    final p = paletaDe(context);
    // Recarga semana/mes cuando cambian los movimientos de hoy.
    final huella = Object.hash(s.resumenHoy?.ingresos, s.resumenHoy?.egresos, s.resumenHoy?.numCarreras, _periodo);
    if (huella != _huella) {
      _huella = huella;
      WidgetsBinding.instance.addPostFrameCallback((_) => _cargar(s));
    }

    return GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(cap ? 'Ganancia · ${const {Periodo.hoy: 'Hoy', Periodo.semana: 'Semana', Periodo.mes: 'Mes'}[_periodo]}' : 'Ganancia',
                  style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              if (abierto && !cap) _Selector(periodo: _periodo, onChanged: (v) => setState(() => _periodo = v)),
              boton,
              if (widget.plegable && !cap)
                TextButton.icon(
                  onPressed: () => setState(() => _abierto = !_abierto),
                  icon: AnimatedRotation(
                    turns: _abierto ? 0.5 : 0,
                    duration: const Duration(milliseconds: 250),
                    child: const Icon(Icons.expand_more),
                  ),
                  label: Text(_abierto ? '' : 'Mostrar'),
                ),
            ],
          ),
          if (abierto) ...[
          const SizedBox(height: 4),
          Text(
            _periodo == Periodo.hoy ? 'Ingresos acumulados por hora' : 'Ganancia neta por día',
            style: TextStyle(color: p.textoSuave, fontSize: 12),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 190,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              child: _periodo == Periodo.hoy
                  ? _LineaHoy(key: const ValueKey('hoy'), resumen: s.resumenHoy, p: p)
                  : _Barras(key: ValueKey(_periodo), dias: _dias, p: p, mes: _periodo == Periodo.mes),
            ),
          ),
          ],
        ],
      ),
    );
  }
}

class _Selector extends StatelessWidget {
  const _Selector({required this.periodo, required this.onChanged});
  final Periodo periodo;
  final ValueChanged<Periodo> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    const nombres = {Periodo.hoy: 'Hoy', Periodo.semana: 'Semana', Periodo.mes: 'Mes'};
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: p.vidrio, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borde)),
      child: Row(
        children: [
          for (final e in nombres.entries)
            GestureDetector(
              onTap: () => onChanged(e.key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  gradient: periodo == e.key ? p.gradienteAcento : null,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(e.value,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: periodo == e.key ? (p.claro ? Colors.white : const Color(0xFF031018)) : p.textoSuave,
                    )),
              ),
            ),
        ],
      ),
    );
  }
}

/// Ingresos acumulados por hora del turno de hoy (línea con área).
class _LineaHoy extends StatelessWidget {
  const _LineaHoy({super.key, required this.resumen, required this.p});
  final ResumenTurno? resumen;
  final RutaPalette p;

  @override
  Widget build(BuildContext context) {
    final r = resumen;
    if (r == null || r.cobradas.isEmpty) {
      return Center(child: Text('Aún no hay carreras hoy', style: TextStyle(color: p.textoSuave)));
    }
    // Acumulado por hora desde la primera carrera hasta la hora actual.
    final porHora = <int, double>{};
    for (final c in r.cobradas) {
      final h = LimaTime.parse(c.fechaHora).hour;
      porHora[h] = (porHora[h] ?? 0) + c.monto;
    }
    final desde = porHora.keys.reduce((a, b) => a < b ? a : b);
    final hasta = [LimaTime.now().hour, porHora.keys.reduce((a, b) => a > b ? a : b)].reduce((a, b) => a > b ? a : b);
    var acum = 0.0;
    final spots = <FlSpot>[];
    for (var h = desde; h <= hasta; h++) {
      acum += porHora[h] ?? 0;
      spots.add(FlSpot(h.toDouble(), acum));
    }
    if (spots.length == 1) spots.add(FlSpot(spots.first.x + 1, spots.first.y));

    return LineChart(
      LineChartData(
        minY: 0,
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(color: p.textoSuave.withValues(alpha: 0.15), strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (v, m) => v == m.max || v == m.min && v != 0
                  ? const SizedBox()
                  : Text(solesCorto(v), style: TextStyle(color: p.textoSuave, fontSize: 10)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: spots.length > 8 ? 2 : 1,
              getTitlesWidget: (v, m) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('${v.toInt()}h', style: TextStyle(color: p.textoSuave, fontSize: 10)),
              ),
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.25,
            barWidth: 4,
            gradient: p.gradienteAcento,
            dotData: FlDotData(
              getDotPainter: (a, b, c, d) =>
                  FlDotCirclePainter(radius: 4, color: p.acento, strokeWidth: 2, strokeColor: Colors.white),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [p.acento.withValues(alpha: 0.35), p.acento.withValues(alpha: 0.0)],
              ),
            ),
          ),
        ],
      ),
      duration: const Duration(milliseconds: 600),
    );
  }
}

/// Ganancia neta por día en barras (verde ingreso / rojo si el día fue negativo).
class _Barras extends StatelessWidget {
  const _Barras({super.key, required this.dias, required this.p, required this.mes});
  final List<GananciaDia> dias;
  final RutaPalette p;
  final bool mes;

  @override
  Widget build(BuildContext context) {
    if (dias.isEmpty || dias.every((d) => d.ingresos == 0 && d.egresos == 0)) {
      return Center(child: Text('Sin datos en este período', style: TextStyle(color: p.textoSuave)));
    }
    final netos = dias.map((d) => d.neto);
    final maxY = netos.reduce((a, b) => a > b ? a : b);
    final minY = netos.reduce((a, b) => a < b ? a : b);
    return BarChart(
      BarChartData(
        maxY: maxY <= 0 ? 10 : maxY * 1.15,
        minY: minY < 0 ? minY * 1.15 : 0,
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(color: p.textoSuave.withValues(alpha: 0.15), strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (g, gi, rod, ri) => BarTooltipItem(
              '${fechaCorta(dias[g.x].dia).substring(0, 5)}\n${soles(rod.toY)}',
              const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
            ),
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (v, m) => v == m.max || v == m.min && v != 0
                  ? const SizedBox()
                  : Text(solesCorto(v), style: TextStyle(color: p.textoSuave, fontSize: 10)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: mes ? 5 : 1,
              getTitlesWidget: (v, m) {
                final d = dias[v.toInt().clamp(0, dias.length - 1)].dia;
                const letras = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(mes ? '${d.day}' : letras[d.weekday - 1],
                      style: TextStyle(color: p.textoSuave, fontSize: 10)),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < dias.length; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(
                toY: dias[i].neto,
                width: mes ? 5 : 16,
                borderRadius: BorderRadius.circular(4),
                gradient: dias[i].neto >= 0
                    ? LinearGradient(colors: [p.acento2, p.acento], begin: Alignment.bottomCenter, end: Alignment.topCenter)
                    : LinearGradient(colors: [p.egreso, p.egreso]),
              ),
            ]),
        ],
      ),
      duration: const Duration(milliseconds: 600),
    );
  }
}
