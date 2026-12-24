import 'package:flutter/material.dart';

import '../app_state.dart';
import '../nube/aviso_nube.dart';
import '../widgets/birthday_dialog.dart';
import '../widgets/mensaje_inicio_dia.dart';
import 'clientes_screen.dart';
import 'historial_screen.dart';
import 'home_screen.dart';
import 'perfil_screen.dart';
import '../theme/tipografia.dart';

/// Contenedor con la barra de navegación inferior: Inicio, Historial, Clientes y Perfil.
class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  /// La alerta del modo local sale en cada apertura de la app (no cada vez que se reconstruye esta pantalla).
  static bool _alertaLocalMostrada = false;
  int _indice = 0;
  bool _cumpleEnCurso = false;

  @override
  void initState() {
    super.initState();
    // Revisa el cumpleaños después del primer cuadro (al abrir la app).
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _revisarCumple();
      if (!mounted) return;
      final s = AppScope.of(context);
      // Primera apertura del día: mensaje de motivación, gratitud o bendición.
      if (s.usuario != null) {
        await mostrarMensajeDelDiaSiToca(context, nombre: s.usuario!.primerNombre);
        if (!mounted) return;
      }
      if (s.nube?.modoLocal == true && !_alertaLocalMostrada) {
        _alertaLocalMostrada = true;
        await alertaModoLocal(context, s);
      }
    });
  }

  Future<void> _revisarCumple() async {
    final s = AppScope.of(context);
    if (!s.mostrarCumple || _cumpleEnCurso || !mounted) return;
    _cumpleEnCurso = true;
    final nombre = s.usuario!.primerNombre;
    s.mostrarCumple = false; // solo una vez por apertura de la app
    await mostrarCumpleanios(context, nombre);
    _cumpleEnCurso = false;
  }

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    const paginas = [HomeScreen(), HistorialScreen(), ClientesScreen(), PerfilScreen()];
    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          const AvisoNube(),
          Expanded(child: IndexedStack(index: _indice, children: paginas)),
        ]),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: p.claro ? Colors.white.withValues(alpha: 0.9) : Colors.black.withValues(alpha: 0.45),
          border: Border(top: BorderSide(color: p.borde)),
          boxShadow: [BoxShadow(color: p.acento.withValues(alpha: 0.15), blurRadius: 20)],
        ),
        child: NavigationBarTheme(
          data: NavigationBarThemeData(
            backgroundColor: Colors.transparent,
            indicatorColor: p.acento.withValues(alpha: 0.2),
            labelTextStyle: WidgetStatePropertyAll(
              TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: 14, color: p.texto),
            ),
            iconTheme: WidgetStateProperty.resolveWith(
              (st) => IconThemeData(color: st.contains(WidgetState.selected) ? p.acento : p.textoSuave, size: 26),
            ),
          ),
          child: NavigationBar(
            selectedIndex: _indice,
            elevation: 0,
            height: 68,
            onDestinationSelected: (i) => setState(() => _indice = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.speed_outlined), selectedIcon: Icon(Icons.speed), label: 'Inicio'),
              NavigationDestination(icon: Icon(Icons.history), selectedIcon: Icon(Icons.history_toggle_off), label: 'Historial'),
              NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: 'Clientes'),
              NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Perfil'),
            ],
          ),
        ),
      ),
    );
  }
}
