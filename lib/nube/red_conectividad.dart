import 'package:connectivity_plus/connectivity_plus.dart';

import 'respaldo_nube.dart';

/// Estado de la conexión con connectivity_plus: Wi-Fi, datos móviles o sin conexión.
class RedConectividad implements EstadoRed {
  RedConectividad([Connectivity? c]) : _c = c ?? Connectivity();
  final Connectivity _c;

  static TipoRed tipoDe(List<ConnectivityResult> r) {
    if (r.contains(ConnectivityResult.wifi) || r.contains(ConnectivityResult.ethernet)) return TipoRed.wifi;
    if (r.isEmpty || r.every((e) => e == ConnectivityResult.none)) return TipoRed.ninguna;
    return TipoRed.datos; // móvil, VPN u otra: se trata como datos para no gastar sin querer
  }

  @override
  Future<TipoRed> actual() async => tipoDe(await _c.checkConnectivity());

  @override
  Stream<TipoRed> get cambios => _c.onConnectivityChanged.map(tipoDe).distinct();
}
