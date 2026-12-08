package com.rutacash.app

import android.Manifest
import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telephony.SmsManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// local_auth (huella) necesita FragmentActivity. El canal "rutacash/sms" envía el código de verificación
/// por mensaje de texto desde el chip del teléfono (no usa internet ni servidores).
class MainActivity : FlutterFragmentActivity() {
    private var pendiente: Triple<String, String, MethodChannel.Result>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Cambio del ícono de la app: habilita el alias elegido y deshabilita los demás.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rutacash/icono").setMethodCallHandler { call, result ->
            when (call.method) {
                "actual" -> {
                    val activo = ICONOS.firstOrNull { id ->
                        val e = packageManager.getComponentEnabledSetting(componente(id))
                        e == PackageManager.COMPONENT_ENABLED_STATE_ENABLED ||
                            (e == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT && id == ICONOS[0])
                    }
                    result.success(activo ?: ICONOS[0])
                }
                "cambiar" -> {
                    val id = call.argument<String>("id")
                    if (id == null || !ICONOS.contains(id)) {
                        result.error("icono", "Ícono desconocido", null)
                    } else {
                        try {
                            // Primero se habilita el nuevo y luego se apagan los demás: nunca se queda sin ícono.
                            packageManager.setComponentEnabledSetting(componente(id), PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
                            for (otro in ICONOS) if (otro != id) {
                                packageManager.setComponentEnabledSetting(componente(otro), PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("icono", e.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rutacash/sms").setMethodCallHandler { call, result ->
            if (call.method == "enviar") {
                val numero = call.argument<String>("numero")
                val texto = call.argument<String>("texto")
                if (numero == null || texto == null) {
                    result.error("argumentos", "Faltan datos", null)
                } else if (checkSelfPermission(Manifest.permission.SEND_SMS) == PackageManager.PERMISSION_GRANTED) {
                    enviar(numero, texto, result)
                } else {
                    pendiente?.third?.error("permiso", "Permiso cancelado", null)
                    pendiente = Triple(numero, texto, result)
                    requestPermissions(arrayOf(Manifest.permission.SEND_SMS), CODIGO_PERMISO)
                }
            } else if (call.method == "whatsapp") {
                val numero = call.argument<String>("numero") ?: ""
                val texto = call.argument<String>("texto") ?: ""
                val uri = android.net.Uri.parse("https://wa.me/" + numero + "?text=" + android.net.Uri.encode(texto))
                var abierto = false
                for (paquete in listOf("com.whatsapp", "com.whatsapp.w4b")) {
                    try {
                        startActivity(Intent(Intent.ACTION_VIEW, uri).setPackage(paquete))
                        abierto = true
                        break
                    } catch (_: Exception) {}
                }
                if (abierto) result.success(true) else result.error("sin_whatsapp", "WhatsApp no instalado", null)
            } else if (call.method == "correo") {
                val correo = call.argument<String>("correo")
                val asunto = call.argument<String>("asunto") ?: ""
                val texto = call.argument<String>("texto") ?: ""
                try {
                    val i = Intent(Intent.ACTION_SENDTO, android.net.Uri.parse("mailto:")).apply {
                        putExtra(Intent.EXTRA_EMAIL, arrayOf(correo))
                        putExtra(Intent.EXTRA_SUBJECT, asunto)
                        putExtra(Intent.EXTRA_TEXT, texto)
                    }
                    startActivity(i)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("sin_correo", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != CODIGO_PERMISO) return
        val p = pendiente ?: return
        pendiente = null
        if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
            enviar(p.first, p.second, p.third)
        } else {
            p.third.error("permiso", "Permiso de SMS denegado", null)
        }
    }

    private fun enviar(numero: String, texto: String, result: MethodChannel.Result) {
        val accion = "com.rutacash.app.SMS_ENVIADO_" + System.nanoTime()
        var respondido = false
        val handler = Handler(Looper.getMainLooper())
        lateinit var receptor: BroadcastReceiver
        fun terminar(bloque: () -> Unit) {
            if (respondido) return
            respondido = true
            try { unregisterReceiver(receptor) } catch (_: Exception) {}
            bloque()
        }
        receptor = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (resultCode == Activity.RESULT_OK) {
                    terminar { result.success(true) }
                } else if (resultCode == SmsManager.RESULT_ERROR_NO_SERVICE) {
                    terminar { result.error("sin_servicio", "Sin señal para enviar SMS", null) }
                } else {
                    terminar { result.error("fallo", "error $resultCode del sistema", null) }
                }
            }
        }
        try {
            val filtro = IntentFilter(accion)
            if (Build.VERSION.SDK_INT >= 33) registerReceiver(receptor, filtro, Context.RECEIVER_NOT_EXPORTED)
            else registerReceiver(receptor, filtro)
            val pi = PendingIntent.getBroadcast(
                this, 0, Intent(accion).setPackage(packageName),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            val sms: SmsManager = if (Build.VERSION.SDK_INT >= 31) getSystemService(SmsManager::class.java) else @Suppress("DEPRECATION") SmsManager.getDefault()
            val partes = sms.divideMessage(texto)
            if (partes.size > 1) {
                sms.sendMultipartTextMessage(numero, null, partes, arrayListOf(pi), null)
            } else {
                sms.sendTextMessage(numero, null, texto, pi, null)
            }
            handler.postDelayed({ terminar { result.error("tiempo", "Tiempo agotado", null) } }, 30000)
        } catch (e: Exception) {
            terminar { result.error("fallo", e.message, null) }
        }
    }

    private fun componente(id: String) = android.content.ComponentName(packageName, "com.rutacash.app.Icono_$id")

    companion object {
        private const val CODIGO_PERMISO = 7421
        private val ICONOS = listOf("neon", "fuego", "esmeralda", "oro", "moto_cian", "moto_fucsia", "ubicacion_lima", "ubicacion_roja", "velocimetro_azul", "velocimetro_dorado", "moneda_clara", "moto_clara")
    }
}
