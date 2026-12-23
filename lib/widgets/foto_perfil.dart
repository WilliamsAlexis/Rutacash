import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme/tipografia.dart';

/// Avatar circular: muestra la foto de perfil o la inicial del nombre.
class FotoPerfil extends StatelessWidget {
  const FotoPerfil({super.key, this.radius = 30});
  final double radius;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = paletaDe(context);
    final foto = s.fotoPerfil;
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: p.acento, width: 2),
        boxShadow: [BoxShadow(color: p.acento.withValues(alpha: 0.4), blurRadius: 14)],
      ),
      child: CircleAvatar(
        radius: radius,
        backgroundColor: p.acento.withValues(alpha: 0.2),
        backgroundImage: foto == null ? null : FileImage(foto),
        child: foto != null
            ? null
            : Text(s.usuario!.nombres[0].toUpperCase(),
                style: TextStyle(fontFamily: Tipografia.titulo, fontWeight: FontWeight.w700, fontSize: radius, color: p.acento)),
      ),
    );
  }
}
