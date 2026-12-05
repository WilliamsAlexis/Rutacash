import 'package:flutter/material.dart';

import '../models/models.dart';

/// Paleta de un tema Rutacash. Todos conservan el estilo futurista (vidrio + neón).
class RutaPalette {
  final String id;
  final String nombre;
  final bool claro;
  final Color fondoA; // degradado de fondo (arriba)
  final Color fondoB; // degradado de fondo (abajo)
  final Color acento; // color neón principal
  final Color acento2; // color neón secundario
  final Color texto;
  final Color textoSuave;

  const RutaPalette({
    required this.id,
    required this.nombre,
    this.claro = false,
    required this.fondoA,
    required this.fondoB,
    required this.acento,
    required this.acento2,
    required this.texto,
    required this.textoSuave,
  });

  /// Variante clara del mismo color: fondo claro teñido y acentos más oscuros para que se lean.
  RutaPalette enModo(bool claro) {
    if (!claro || this.claro) return this;
    Color oscurecer(Color c) {
      final h = HSLColor.fromColor(c);
      return h.withLightness(0.38).withSaturation((h.saturation).clamp(0.0, 0.95)).toColor();
    }

    return RutaPalette(
      id: id,
      nombre: nombre,
      claro: true,
      fondoA: Color.lerp(Colors.white, acento, 0.12)!,
      fondoB: Color.lerp(Colors.white, acento2, 0.16)!,
      acento: oscurecer(acento),
      acento2: oscurecer(acento2),
      texto: const Color(0xFF0E1A2B),
      textoSuave: const Color(0xFF5B6B80),
    );
  }

  Color get ingreso => claro ? const Color(0xFF0E9F6E) : const Color(0xFF2DFFA0);
  Color get egreso => claro ? const Color(0xFFE02450) : const Color(0xFFFF4D7A);
  Color get vidrio => claro ? Colors.white.withValues(alpha: 0.72) : Colors.white.withValues(alpha: 0.07);
  Color get borde => claro ? acento.withValues(alpha: 0.35) : acento.withValues(alpha: 0.30);
  LinearGradient get gradienteAcento =>
      LinearGradient(colors: [acento, acento2], begin: Alignment.topLeft, end: Alignment.bottomRight);
  LinearGradient get gradienteFondo =>
      LinearGradient(colors: [fondoA, fondoB], begin: Alignment.topCenter, end: Alignment.bottomCenter);
}

const temas = <RutaPalette>[
  RutaPalette(
    id: 'cian',
    nombre: 'Cian Neón',
    fondoA: Color(0xFF0A1330),
    fondoB: Color(0xFF03060F),
    acento: Color(0xFF00E5FF),
    acento2: Color(0xFF2979FF),
    texto: Color(0xFFEAF6FF),
    textoSuave: Color(0xFF8FA8C4),
  ),
  RutaPalette(
    id: 'rosa',
    nombre: 'Rosa Neón',
    fondoA: Color(0xFF1D0B33),
    fondoB: Color(0xFF080313),
    acento: Color(0xFFFF4FD8),
    acento2: Color(0xFF9B5CFF),
    texto: Color(0xFFFFEEFB),
    textoSuave: Color(0xFFB69BCB),
  ),
  RutaPalette(
    id: 'violeta',
    nombre: 'Violeta Neón',
    fondoA: Color(0xFF130B33),
    fondoB: Color(0xFF05030F),
    acento: Color(0xFFA066FF),
    acento2: Color(0xFF5B6CFF),
    texto: Color(0xFFF1EBFF),
    textoSuave: Color(0xFF9F94C4),
  ),
  RutaPalette(
    id: 'verde',
    nombre: 'Verde Eléctrico',
    fondoA: Color(0xFF07201A),
    fondoB: Color(0xFF020907),
    acento: Color(0xFF39FF88),
    acento2: Color(0xFF00D4B4),
    texto: Color(0xFFE9FFF3),
    textoSuave: Color(0xFF86B3A0),
  ),
  RutaPalette(
    id: 'ambar',
    nombre: 'Ámbar Solar',
    fondoA: Color(0xFF241405),
    fondoB: Color(0xFF0A0502),
    acento: Color(0xFFFFB300),
    acento2: Color(0xFFFF6D00),
    texto: Color(0xFFFFF4E0),
    textoSuave: Color(0xFFC4A57F),
  ),
  RutaPalette(
    id: 'rojo',
    nombre: 'Rojo Neón',
    fondoA: Color(0xFF2A0A12),
    fondoB: Color(0xFF0C0205),
    acento: Color(0xFFFF2D55),
    acento2: Color(0xFFFF6B35),
    texto: Color(0xFFFFEEF0),
    textoSuave: Color(0xFFC49199),
  ),
  RutaPalette(
    id: 'oceano',
    nombre: 'Océano Turquesa',
    fondoA: Color(0xFF062A33),
    fondoB: Color(0xFF020B10),
    acento: Color(0xFF1DE9D6),
    acento2: Color(0xFF00A3FF),
    texto: Color(0xFFE6FFFC),
    textoSuave: Color(0xFF86B4B8),
  ),
  RutaPalette(
    id: 'naranja',
    nombre: 'Naranja Fuego',
    fondoA: Color(0xFF2B1305),
    fondoB: Color(0xFF0B0502),
    acento: Color(0xFFFF7A1A),
    acento2: Color(0xFFFF3D00),
    texto: Color(0xFFFFF0E4),
    textoSuave: Color(0xFFC9A082),
  ),
  RutaPalette(
    id: 'lima',
    nombre: 'Lima Ácido',
    fondoA: Color(0xFF1A2205),
    fondoB: Color(0xFF080B02),
    acento: Color(0xFFC6FF00),
    acento2: Color(0xFF64DD17),
    texto: Color(0xFFF6FFE0),
    textoSuave: Color(0xFFA5B88A),
  ),
  RutaPalette(
    id: 'azul',
    nombre: 'Azul Real',
    fondoA: Color(0xFF0A1040),
    fondoB: Color(0xFF030518),
    acento: Color(0xFF4D7CFF),
    acento2: Color(0xFF7C4DFF),
    texto: Color(0xFFE8EEFF),
    textoSuave: Color(0xFF93A0C9),
  ),
  RutaPalette(
    id: 'dorado',
    nombre: 'Oro Dorado',
    fondoA: Color(0xFF211A06),
    fondoB: Color(0xFF090702),
    acento: Color(0xFFFFD54F),
    acento2: Color(0xFFFFA000),
    texto: Color(0xFFFFF8E1),
    textoSuave: Color(0xFFC4B27E),
  ),
  RutaPalette(
    id: 'magenta',
    nombre: 'Magenta Eléctrico',
    fondoA: Color(0xFF2A0624),
    fondoB: Color(0xFF0B020A),
    acento: Color(0xFFFF1FBF),
    acento2: Color(0xFFD500F9),
    texto: Color(0xFFFFEAFA),
    textoSuave: Color(0xFFC490BD),
  ),
];

/// Devuelve el color base (versión oscura) por id. "claro" era un tema antiguo: ahora es el modo.
RutaPalette paletaPorId(String? id) => temas.firstWhere((t) => t.id == id, orElse: () => temas.first);

/// Tema sugerido según el sexo del usuario.
String temaSugerido(Sexo s) => s == Sexo.femenino ? 'rosa' : 'cian';

/// Construye el ThemeData de Material a partir de la paleta.
ThemeData construirTema(RutaPalette p) {
  final base = p.claro ? ThemeData.light(useMaterial3: true) : ThemeData.dark(useMaterial3: true);
  final scheme = ColorScheme.fromSeed(
    seedColor: p.acento,
    brightness: p.claro ? Brightness.light : Brightness.dark,
  ).copyWith(
    primary: p.acento,
    secondary: p.acento2,
    surface: p.fondoA,
    onSurface: p.texto,
    // Fondo de diálogos y hojas inferiores acorde al tema.
    surfaceContainerHigh: p.claro ? Colors.white : Color.lerp(p.fondoA, Colors.black, 0.2),
    surfaceContainerLow: p.claro ? Colors.white : Color.lerp(p.fondoA, Colors.black, 0.15),
  );

  final texto = base.textTheme.apply(fontFamily: 'Inter', bodyColor: p.texto, displayColor: p.texto);
  TextStyle titulo(TextStyle? s, double size) =>
      (s ?? const TextStyle()).copyWith(fontFamily: 'Rajdhani', fontWeight: FontWeight.w700, fontSize: size, color: p.texto);

  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent, // el fondo lo pinta FondoNeon
    textTheme: texto.copyWith(
      displayLarge: titulo(texto.displayLarge, 56),
      displayMedium: titulo(texto.displayMedium, 44),
      headlineMedium: titulo(texto.headlineMedium, 30),
      titleLarge: titulo(texto.titleLarge, 24),
      titleMedium: titulo(texto.titleMedium, 19),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: titulo(null, 24),
      foregroundColor: p.texto,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.vidrio,
      labelStyle: TextStyle(color: p.textoSuave),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.borde)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.borde)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.acento, width: 2)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.claro ? Colors.white : Color.lerp(p.fondoA, Colors.black, 0.2),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.claro ? const Color(0xFF1B2A41) : const Color(0xFF1B2440),
      contentTextStyle: const TextStyle(color: Colors.white, fontFamily: 'Inter'),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: ZoomPageTransitionsBuilder(),
    }),
  );
}
