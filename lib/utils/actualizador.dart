import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

/// Datos de una versión publicada en GitHub.
class VersionNueva {
  final String version; // "1.2.0"
  final String notas;
  final String urlApk;
  const VersionNueva(this.version, this.notas, this.urlApk);
}

/// Resultado de buscar actualizaciones.
class ResultadoBusqueda {
  final String versionActual;
  final VersionNueva? nueva; // null = ya tienes la última
  const ResultadoBusqueda(this.versionActual, this.nueva);
}

class ActualizadorException implements Exception {
  final String mensaje;
  const ActualizadorException(this.mensaje);
  @override
  String toString() => mensaje;
}

/// Busca la última versión publicada en GitHub (Releases) del repositorio de Rutacash.
/// Es lo único de la app que usa internet, y solo cuando el usuario lo pide.
class Actualizador {
  static const repo = 'WilliamsAlexis/Rutacash';

  static List<int> _partes(String v) =>
      v.replaceFirst(RegExp(r'^[vV]'), '').split('+').first.split('.').map((e) => int.tryParse(e) ?? 0).toList();

  static bool esMasNueva(String candidata, String actual) {
    final a = _partes(candidata), b = _partes(actual);
    for (var i = 0; i < 3; i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  static Future<ResultadoBusqueda> buscar() async {
    final actual = (await PackageInfo.fromPlatform()).version;
    final cliente = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await cliente.getUrl(Uri.parse('https://api.github.com/repos/$repo/releases/latest'));
      req.headers.set('Accept', 'application/vnd.github+json');
      req.headers.set('User-Agent', 'Rutacash-App');
      final resp = await req.close().timeout(const Duration(seconds: 20));
      if (resp.statusCode == 404) {
        throw const ActualizadorException(
            'Todavía no hay versiones publicadas (o el repositorio no es público).');
      }
      if (resp.statusCode != 200) {
        throw ActualizadorException('GitHub respondió con error ${resp.statusCode}. Intenta más tarde.');
      }
      final json = jsonDecode(await resp.transform(utf8.decoder).join()) as Map<String, dynamic>;
      final tag = (json['tag_name'] as String?) ?? '';
      final apk = (json['assets'] as List? ?? [])
          .cast<Map<String, dynamic>>()
          .where((a) => (a['name'] as String).toLowerCase().endsWith('.apk'))
          .firstOrNull;
      if (!esMasNueva(tag, actual)) return ResultadoBusqueda(actual, null);
      if (apk == null) throw const ActualizadorException('La versión nueva no tiene el archivo APK adjunto.');
      return ResultadoBusqueda(
        actual,
        VersionNueva(tag.replaceFirst(RegExp(r'^[vV]'), ''), (json['body'] as String?)?.trim() ?? '',
            apk['browser_download_url'] as String),
      );
    } on SocketException {
      throw const ActualizadorException('Sin conexión a internet. Conéctate e intenta de nuevo.');
    } on TimeoutException {
      throw const ActualizadorException('La conexión tardó demasiado. Intenta de nuevo.');
    } on HandshakeException {
      throw const ActualizadorException('No se pudo establecer una conexión segura.');
    } finally {
      cliente.close();
    }
  }

  /// Borra instaladores descargados antes (no dejar archivos temporales).
  static Future<void> limpiarDescargas() async {
    try {
      final dir = Directory('${(await getApplicationSupportDirectory()).parent.path}/files/ota_update');
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }
}
