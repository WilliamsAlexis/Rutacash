import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_themes.dart';

/// Controla el tema activo y lo guarda en el teléfono (shared_preferences).
class ThemeController extends ChangeNotifier {
  ThemeController(this._prefs) : _id = _prefs.getString(_clave);

  static const _clave = 'tema_id';
  final SharedPreferences _prefs;
  String? _id;

  /// ¿El usuario ya tiene un tema guardado?
  bool get tieneTema => _id != null;
  RutaPalette get paleta => paletaPorId(_id);

  Future<void> elegir(String id) async {
    _id = id;
    notifyListeners(); // se aplica al instante
    await _prefs.setString(_clave, id);
  }

  Future<void> borrar() async {
    _id = null;
    await _prefs.remove(_clave);
    notifyListeners();
  }
}
