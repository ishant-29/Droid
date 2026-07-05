package com.example.droid

import android.content.Context
import android.content.Intent
import android.net.wifi.WifiManager
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.droid/foreground_service"
    private val MULTICAST_CHANNEL = "com.example.droid/multicast"

    private var multicastLock: WifiManager.MulticastLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MULTICAST_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "acquire" -> {
                    if (multicastLock == null) {
                        val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                        multicastLock = wifi.createMulticastLock("droid-mdns").apply {
                            setReferenceCounted(false)
                            acquire()
                        }
                    }
                    result.success(true)
                }
                "release" -> {
                    multicastLock?.let { if (it.isHeld) it.release() }
                    multicastLock = null
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "startService" -> {
                    val intent = Intent(this, TransferForegroundService::class.java).apply {
                        action = TransferForegroundService.ACTION_START
                    }
                    ContextCompat.startForegroundService(this, intent)
                    result.success(true)
                }
                "updateService" -> {
                    val status = call.argument<String>("status") ?: "Transferring..."
                    val intent = Intent(this, TransferForegroundService::class.java).apply {
                        action = TransferForegroundService.ACTION_UPDATE
                        putExtra("status", status)
                    }
                    ContextCompat.startForegroundService(this, intent)
                    result.success(true)
                }
                "stopService" -> {
                    val intent = Intent(this, TransferForegroundService::class.java).apply {
                        action = TransferForegroundService.ACTION_STOP
                    }
                    startService(intent)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
