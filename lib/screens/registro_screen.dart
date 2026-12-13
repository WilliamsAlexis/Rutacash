import 'package:flutter/material.dart';

import '../app_state.dart';
import '../widgets/formulario_usuario.dart';

/// Bienvenida + registro único (solo la primera vez que se abre la app).
class RegistroScreen extends StatelessWidget {
  const RegistroScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = paletaDe(context);
    final estado = AppScope.of(context);
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 28, 22, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Image.asset('assets/icon/icon.png', height: 96),
              const SizedBox(height: 18),
              ShaderMask(
                shaderCallback: (r) => p.gradienteAcento.createShader(r),
                child: Text('Bienvenido a Rutacash',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: Colors.white)),
              ),
              const SizedBox(height: 8),
              Text(
                'Controla tus carreras y gastos de cada día. Tus datos se guardan en tu celular y se respaldan en tu cuenta de Google.',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.textoSuave),
              ),
              const SizedBox(height: 28),
              FormularioUsuario(
                textoBoton: 'Comenzar',
                onGuardar: (u) => estado.registrar(u), // al terminar, main.dart muestra el Inicio
              ),
            ],
          ),
        ),
      ),
    );
  }
}
