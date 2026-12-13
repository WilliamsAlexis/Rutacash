# Rutacash

App Android (Flutter) para que un mototaxista controle sus ingresos y egresos diarios.
Español · soles (S/) · zona horaria America/Lima · **funciona sin internet**.

Se puede usar de dos formas:
- **Con cuenta de Google:** los datos se respaldan y se sincronizan solos con la nube (Firebase / Firestore) y se pueden restaurar en otro teléfono.
- **Solo en el teléfono (modo local):** sin cuenta ni respaldo; la app avisa siempre del riesgo de perder los datos.

## Estructura

```
lib/
  main.dart            arranque, MaterialApp, localización es-PE
  app_state.dart       estado global (usuario, turno de hoy, tema, nube) + AppScope
  models/              Usuario, Turno, Carrera, Gasto, ResumenTurno
  database/            SQLite (sqflite): tablas, reglas, respaldo
  screens/             registro, main_shell (nav inferior), home, historial, clientes, perfil
  seguridad/           patrón, contraseña, huella, número verificado y recuperación de acceso
  nube/                inicio de sesión con Google, respaldo y sincronización con Firestore
  widgets/             GlassCard, NeonButton, NumeroAnimado, gráficos, diálogos, cumpleaños
  theme/               6 paletas + ThemeController (shared_preferences)
  utils/               hora de Lima, formato de soles
tool/generate_icons.js genera icon.png, icon_foreground.png e icon.svg
android_overrides/     AndroidManifest y MainActivity (SMS, WhatsApp, ícono de la app)
firestore.rules        reglas de seguridad de Firestore (cada usuario solo ve su respaldo)
test/                  reglas de turnos, clientes, seguridad, respaldo y sincronización
```

## Base de datos (SQLite local)

| Tabla      | Columnas |
|------------|----------|
| `usuario`  | id (=1), nombres, apellidos, sexo, fecha_nacimiento |
| `turnos`   | id, **fecha UNIQUE**, hora_apertura, hora_cierre? |
| `carreras` | id, turno_id → turnos, monto, fecha_hora |
| `gastos`   | id, turno_id → turnos, monto, categoria, nota?, fecha_hora |
| `ajustes`  | clave (PK), valor |

El tema elegido se guarda en `shared_preferences`.

## Comandos

```powershell
# 1) Preparar el proyecto Android + dependencias + ícono + splash (una sola vez)
powershell -ExecutionPolicy Bypass -File .\setup.ps1

# 2) Ejecutar en un celular/emulador
flutter run

# 3) Compilar el APK
flutter build apk --release
#   -> build\app\outputs\flutter-apk\app-release.apk
```

Regenerar el ícono (opcional): `node tool/generate_icons.js` (deja el ícono en assets/icon y las fuentes en tool/arte) y luego
`dart run flutter_launcher_icons` y `dart run flutter_native_splash:create`.

Pruebas: `flutter test` (necesitan la librería nativa de SQLite en el PC: en Windows copia `sqlite3.dll` junto al ejecutable de Dart/Flutter o ponla en el PATH).

## Nube (Firebase)

1. Crea un proyecto en Firebase, activa **Authentication > Google** y **Firestore Database**.
2. Registra la app Android `com.rutacash.app` con la huella SHA-1 de tu firma y descarga `google-services.json` a `android/app/` (no se sube al repositorio).
3. En **Firestore > Reglas** pega el contenido de `firestore.rules` y publica.

El respaldo guarda toda la base SQLite (más tema y foto) comprimida en `usuarios/{uid}/respaldo*`.
La sincronización es automática con Wi-Fi o datos móviles según el ajuste del Perfil, y hay un botón **Sincronizar**.

## Instalador y actualizaciones

El APK se publica en [Releases](https://github.com/WilliamsAlexis/Rutacash/releases) (archivo `Rutacash-X.Y.Z.apk`).
Dentro de la app: **Perfil > Actualizaciones > Buscar actualizaciones** descarga e instala la última versión.

> Para actualizar sobre una instalación existente, el APK debe estar firmado con la misma clave. Compila siempre desde este equipo.
> El repositorio debe ser público para que la app pueda consultar las versiones.
