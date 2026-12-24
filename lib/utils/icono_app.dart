import 'package:flutter/services.dart';

/// Un ícono alternativo de la app (vista previa en `assets/icons/<id>.png`).
class IconoApp {
  const IconoApp(this.id, this.nombre);
  final String id;
  final String nombre;
  String get asset => 'assets/icons/$id.png';
}

/// Íconos disponibles (se generan con tool/generate_icon_variants.js; el primero es el original).
const iconosApp = <IconoApp>[
  IconoApp('neon', 'Neón clásico'),
  IconoApp('fuego', 'Fuego'),
  IconoApp('esmeralda', 'Esmeralda'),
  IconoApp('oro', 'Oro'),
  IconoApp('moto_cian', 'Moto neón'),
  IconoApp('moto_fucsia', 'Moto fucsia'),
  IconoApp('ubicacion_lima', 'Ubicación lima'),
  IconoApp('ubicacion_roja', 'Ubicación roja'),
  IconoApp('velocimetro_azul', 'Velocímetro azul'),
  IconoApp('velocimetro_dorado', 'Velocímetro dorado'),
  IconoApp('moneda_clara', 'Moneda clara'),
  IconoApp('moto_clara', 'Moto clara'),
  IconoApp('moneda_rosa', 'Moneda rosa'),
  IconoApp('moneda_violeta', 'Moneda violeta'),
  IconoApp('moto_turquesa', 'Moto turquesa'),
  IconoApp('moto_dorada', 'Moto dorada'),
  IconoApp('ubicacion_violeta', 'Ubicación violeta'),
  IconoApp('ubicacion_turquesa', 'Ubicación turquesa'),
  IconoApp('velocimetro_verde', 'Velocímetro verde'),
  IconoApp('velocimetro_fucsia', 'Velocímetro fucsia'),
  IconoApp('rayo_cian', 'Rayo neón'),
  IconoApp('rayo_dorado', 'Rayo dorado'),
  IconoApp('rayo_fucsia', 'Rayo fucsia'),
  IconoApp('estrella_dorada', 'Estrella dorada'),
  IconoApp('estrella_neon', 'Estrella neón'),
  IconoApp('estrella_fuego', 'Estrella fuego'),
  IconoApp('moneda_verde_clara', 'Moneda verde clara'),
  IconoApp('rayo_rosa_claro', 'Rayo rosa claro'),
];

const _canal = MethodChannel('rutacash/icono');

/// Id del ícono que está activo ahora.
Future<String> iconoActual() async {
  try {
    return await _canal.invokeMethod<String>('actual') ?? iconosApp.first.id;
  } catch (_) {
    return iconosApp.first.id;
  }
}

/// Cambia el ícono del lanzador de Android. Algunos lanzadores tardan unos segundos en actualizarlo.
Future<void> cambiarIconoApp(String id) async {
  await _canal.invokeMethod('cambiar', {'id': id});
}
