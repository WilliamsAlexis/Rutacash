# Prepara el proyecto Android de Rutacash (ejecutar UNA vez, desde esta carpeta):
#   powershell -ExecutionPolicy Bypass -File .\setup.ps1
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

# 1) Generar la carpeta android/ sin pisar nuestros archivos
Copy-Item pubspec.yaml pubspec.yaml.bak -Force
Copy-Item lib\main.dart lib\main.dart.bak -Force
flutter create --org com.rutacash --project-name rutacash --platforms android .
Move-Item pubspec.yaml.bak pubspec.yaml -Force
Move-Item lib\main.dart.bak lib\main.dart -Force
Remove-Item test\widget_test.dart -ErrorAction SilentlyContinue   # prueba de ejemplo que ya no aplica

# 2) Manifest sin permiso INTERNET, nombre "Rutacash" e íconos
Copy-Item android_overrides\AndroidManifest.xml android\app\src\main\AndroidManifest.xml -Force

# 3) Identificador del paquete: com.rutacash.app
foreach ($g in 'android\app\build.gradle.kts', 'android\app\build.gradle') {
  if (Test-Path $g) {
    (Get-Content $g -Raw) -replace 'com\.rutacash\.rutacash', 'com.rutacash.app' | Set-Content $g -NoNewline
  }
}
Remove-Item android\app\src\main\kotlin -Recurse -Force
$dir = 'android\app\src\main\kotlin\com\rutacash\app'
New-Item -ItemType Directory -Force $dir | Out-Null
@'
package com.rutacash.app

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity()
'@ | Set-Content "$dir\MainActivity.kt"

# 4) Dependencias, ícono y splash
flutter pub get
dart run flutter_launcher_icons
dart run flutter_native_splash:create

# 5) Asegurar el ícono redondo referenciado en el manifest
Get-ChildItem android\app\src\main\res -Directory -Filter 'mipmap-*' | ForEach-Object {
  $normal = Get-ChildItem $_.FullName -Filter 'ic_launcher.*' | Select-Object -First 1
  if ($normal) {
    $ext = $normal.Extension
    $redondo = Join-Path $_.FullName "ic_launcher_round$ext"
    if (-not (Test-Path $redondo)) { Copy-Item $normal.FullName $redondo }
  }
}

Write-Host "`nListo. Ahora: flutter run   |   flutter build apk --release" -ForegroundColor Green

# 6) Necesario para la actualización dentro de la app (ota_update): desugaring en Gradle
$kts = 'android\app\build.gradle.kts'
if ((Test-Path $kts) -and -not (Select-String -Path $kts -Pattern 'isCoreLibraryDesugaringEnabled' -Quiet)) {
  $c = Get-Content $kts -Raw
  $c = $c -replace '(targetCompatibility = JavaVersion\.VERSION_17)', "`$1`n        isCoreLibraryDesugaringEnabled = true"
  $c += "`ndependencies {`n    coreLibraryDesugaring(`"com.android.tools:desugar_jdk_libs:2.1.5`")`n}`n"
  Set-Content $kts $c -NoNewline
}
