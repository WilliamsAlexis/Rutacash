# Rutacash

App Android (Flutter) para que un mototaxista controle sus ingresos y egresos diarios.
Español · soles (S/) · zona horaria America/Lima · **100 % offline** (internet solo para "Buscar actualizaciones").

## Estructura

```
lib/
  main.dart            arranque, MaterialApp, localización es-PE
  app_state.dart       estado global (usuario, turno de hoy, tema) + AppScope
  models/              Usuario, Turno, Carrera, Gasto, ResumenTurno
  database/            SQLite (sqflite): tablas, reglas, respaldo
  screens/             registro, main_shell (nav inferior), home, historial, perfil
  widgets/             GlassCard, NeonButton, NumeroAnimado, gráficos, diálogos, cumpleaños
  theme/               6 paletas + ThemeController (shared_preferences)
  utils/               hora de Lima, formato de soles
tool/generate_icons.js genera icon.png, icon_foreground.png e icon.svg
android_overrides/     AndroidManifest sin INTERNET
test/                  regla "un turno por día", cambio de fecha, respaldo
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

## Instalador y actualizaciones

El APK se publica en [Releases](https://github.com/WilliamsAlexis/Rutacash/releases) (archivo `Rutacash-X.Y.Z.apk`).
Dentro de la app: **Perfil > Actualizaciones > Buscar actualizaciones** descarga e instala la última versión.

> Para actualizar sobre una instalación existente, el APK debe estar firmado con la misma clave. Compila siempre desde este equipo.
> El repositorio debe ser público para que la app pueda consultar las versiones.
