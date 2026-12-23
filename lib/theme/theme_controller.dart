import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_themes.dart';
import 'tipografia.dart';

/// Controla el color del tema y el modo (oscuro/claro) y los guarda en el teléfono.
class ThemeController extends ChangeNotifier {
  ThemeController(this._prefs) {
    Tipografia.actual = fuentePorId(_prefs.getString(_claveFuente));
    _id = _prefs.getString(_claveId);
    _claro = _prefs.getBool(_claveModo) ?? false;
    // Migración: antes existía un tema llamado "claro".
    if (_id == 'claro') {
      _id = 'cian';
      _claro = true;
      _prefs.setString(_claveId, 'cian');
      _prefs.setBool(_claveModo, true);
    }
  }

  static const _claveId = 'tema_id';
  static const _claveModo = 'tema_claro';
  static const _claveFuente = 'tema_fuente';
  final SharedPreferences _prefs;
  String? _id;
  bool _claro = false;

  bool get tieneTema => _id != null;
  bool get modoClaro => _claro;
  String get idColor => paletaPorId(_id).id;

  /// Paleta activa: el color elegido en el modo elegido.
  RutaPalette get paleta => paletaPorId(_id).enModo(_claro);

  Future<void> elegir(String id) async {
    _id = id;
    notifyListeners(); // se aplica al instante
    await _prefs.setString(_claveId, id);
  }

  String get idFuente => Tipografia.actual.id;

  Future<void> elegirFuente(String id) async {
    Tipografia.actual = fuentePorId(id);
    notifyListeners();
    await _prefs.setString(_claveFuente, Tipografia.actual.id);
  }

  Future<void> elegirModo(bool claro) async {
    _claro = claro;
    notifyListeners();
    await _prefs.setBool(_claveModo, claro);
  }

  Future<void> borrar() async {
    _id = null;
    _claro = false;
    await _prefs.remove(_claveId);
    await _prefs.remove(_claveModo);
    await _prefs.remove(_claveFuente);
    Tipografia.actual = fuentes.first;
    notifyListeners();
  }
}
