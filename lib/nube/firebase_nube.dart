import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'respaldo_nube.dart';

/// ID de cliente web de tu proyecto Firebase (viene en google-services.json; no es secreto).
const _clienteWeb = '455265689797-j7m9lj3ptragbdr9re2fjqgvh58jpj2f.apps.googleusercontent.com';

/// Inicia Firebase. Si falla (por ejemplo, sin Google Play Services), la app sigue funcionando sin la nube.
Future<bool> iniciarFirebase() async {
  try {
    await Firebase.initializeApp();
    // Sin copia local de Firestore: el respaldo vive en la nube y los datos del teléfono en SQLite.
    FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: false);
    return true;
  } catch (_) {
    return false;
  }
}

/// Google Sign-In + Firebase Auth.
class CuentaGoogle implements ServicioCuenta {
  bool _iniciado = false;

  @override
  CuentaNube? get actual {
    try {
      final u = FirebaseAuth.instance.currentUser;
      if (u == null) return null;
      return CuentaNube(uid: u.uid, correo: u.email ?? '', nombre: u.displayName);
    } catch (_) {
      return null; // Firebase no se pudo iniciar
    }
  }

  Future<GoogleSignInAccount?> _elegirCuenta() async {
    if (!_iniciado) {
      await GoogleSignIn.instance.initialize(serverClientId: _clienteWeb);
      _iniciado = true;
    }
    try {
      return await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  @override
  Future<String?> verificarCorreo() async {
    try {
      if (_iniciado) await GoogleSignIn.instance.signOut(); // para que Google vuelva a preguntar qué cuenta usar
    } catch (_) {}
    final g = await _elegirCuenta();
    if (g == null) return null;
    if (g.authentication.idToken == null) throw NubeError('Google no devolvió la credencial. Inténtalo otra vez.');
    return g.email;
  }

  @override
  Future<CuentaNube?> iniciarSesion() async {
    final g = await _elegirCuenta();
    if (g == null) return null;
    final token = g.authentication.idToken;
    if (token == null) throw NubeError('Google no devolvió la credencial. Inténtalo otra vez.');
    await FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(idToken: token));
    return actual;
  }

  @override
  Future<void> cerrarSesion() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await FirebaseAuth.instance.signOut();
  }
}

/// Firestore: usuarios/{uid}/respaldo/datos  y  usuarios/{uid}/respaldo_partes/{0..n}
class AlmacenFirestore implements AlmacenNube {
  DocumentReference<Map<String, dynamic>> _datos(String uid) =>
      FirebaseFirestore.instance.collection('usuarios').doc(uid).collection('respaldo').doc('datos');
  CollectionReference<Map<String, dynamic>> _partes(String uid) =>
      FirebaseFirestore.instance.collection('usuarios').doc(uid).collection('respaldo_partes');

  @override
  Future<void> guardar(String uid, MetaRespaldo meta, List<String> partes) async {
    // Primero las partes, al final los datos: si algo falla a medias, el respaldo anterior sigue siendo el válido.
    final lote = FirebaseFirestore.instance.batch();
    for (var i = 0; i < partes.length; i++) {
      lote.set(_partes(uid).doc('$i'), {'texto': partes[i]});
    }
    await lote.commit();
    // Borra partes sobrantes de un respaldo anterior más largo.
    final viejas = await _partes(uid).get(const GetOptions(source: Source.server));
    final sobrantes = viejas.docs.where((d) => (int.tryParse(d.id) ?? 0) >= partes.length).toList();
    final b2 = FirebaseFirestore.instance.batch();
    b2.set(_datos(uid), meta.toMap());
    for (final d in sobrantes) {
      b2.delete(d.reference);
    }
    await b2.commit();
  }

  @override
  Future<MetaRespaldo?> leerMeta(String uid) async {
    final d = await _datos(uid).get(const GetOptions(source: Source.server));
    final m = d.data();
    return m == null ? null : MetaRespaldo.fromMap(m);
  }

  @override
  Future<List<String>> leerPartes(String uid, int cuantas) async {
    final r = <String>[];
    for (var i = 0; i < cuantas; i++) {
      final d = await _partes(uid).doc('$i').get(const GetOptions(source: Source.server));
      final t = d.data()?['texto'] as String?;
      if (t != null) r.add(t);
    }
    return r;
  }

  @override
  Future<void> borrar(String uid) async {
    final lote = FirebaseFirestore.instance.batch();
    final partes = await _partes(uid).get(const GetOptions(source: Source.server));
    for (final d in partes.docs) {
      lote.delete(d.reference);
    }
    lote.delete(_datos(uid));
    await lote.commit();
  }
}
