/// Tipo de letra de la app: uno para títulos y números, otro para el texto. El usuario elige la combinación.
class Fuente {
  final String id;
  final String nombre;
  final String titulo; // familia de títulos y montos
  final String cuerpo; // familia del texto normal
  const Fuente(this.id, this.nombre, this.titulo, this.cuerpo);
}

const fuentes = <Fuente>[
  Fuente('futurista', 'Futurista', 'Rajdhani', 'Inter'),
  Fuente('poppins', 'Moderna', 'Poppins', 'Poppins'),
  Fuente('nunito', 'Redondeada', 'Nunito', 'Nunito'),
  Fuente('montserrat', 'Elegante', 'Montserrat', 'Montserrat'),
  Fuente('quicksand', 'Suave', 'Quicksand', 'Quicksand'),
  Fuente('space', 'Técnica', 'SpaceGrotesk', 'SpaceGrotesk'),
  Fuente('comfortaa', 'Divertida', 'Comfortaa', 'Nunito'),
  Fuente('exo2', 'Digital', 'Exo2', 'Exo2'),
  Fuente('fredoka', 'Alegre', 'Fredoka', 'Fredoka'),
  Fuente('raleway', 'Fina', 'Raleway', 'Raleway'),
  Fuente('opensans', 'Clásica', 'OpenSans', 'OpenSans'),
  Fuente('lora', 'Con serifa', 'Lora', 'Lora'),
  Fuente('playfair', 'Lujo', 'PlayfairDisplay', 'Lora'),
  Fuente('oswald', 'Compacta', 'Oswald', 'OpenSans'),
];

Fuente fuentePorId(String? id) => fuentes.firstWhere((f) => f.id == id, orElse: () => fuentes.first);

/// Fuente activa. Se lee en cada texto, así que al cambiarla toda la app se redibuja con la nueva.
class Tipografia {
  static Fuente actual = fuentes.first;
  static String get titulo => actual.titulo;
  static String get cuerpo => actual.cuerpo;
}
