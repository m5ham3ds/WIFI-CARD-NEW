package com.m5ham3d.wificard

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val ENGINE_ID = "wifi_card_main_engine"
        private const val NETWORK_CHANNEL = "wifi_card/network"
        private const val FOREGROUND_CHANNEL = "wifi_card/foreground"
        private const val FOREGROUND_EVENTS = "wifi_card/foreground_events"
        private const val NOTIFICATION_PERMISSION_REQUEST = 7350
    }

    private var pendingNotificationPermissionResult: MethodChannel.Result? = null
    private var configuredChannelsEngine: FlutterEngine? = null

    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        val cache = FlutterEngineCache.getInstance()
        cache.get(ENGINE_ID)?.let { cached ->
            configureAppChannels(cached)
            return cached
        }

        val engine = FlutterEngine(context)
        // A host-provided/cached engine is not started automatically by
        // FlutterActivity. Register our native channels first, then launch
        // Dart exactly once before placing the engine in the cache.
        configureAppChannels(engine)
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint.createDefault()
        )
        cache.put(ENGINE_ID, engine)
        return engine
    }

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        configureAppChannels(flutterEngine)
    }

    private fun configureAppChannels(flutterEngine: FlutterEngine) {
        if (configuredChannelsEngine === flutterEngine) return
        configuredChannelsEngine = flutterEngine

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NETWORK_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "isWifiConnected" -> result.success(isWifiConnected())
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            FOREGROUND_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "ensureNotificationPermission" -> ensureNotificationPermission(result)
                "start" -> startVerificationForeground(call.arguments, result)
                "update" -> {
                    val values = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                    result.success(VerificationForegroundService.updateIfRunning(values))
                }
                "stop" -> {
                    stopService(Intent(this, VerificationForegroundService::class.java))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            FOREGROUND_EVENTS
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                VerificationForegroundService.setCommandSink(events)
                VerificationForegroundService.flushPendingCommand(this@MainActivity)
            }

            override fun onCancel(arguments: Any?) {
                VerificationForegroundService.setCommandSink(null)
            }
        })
    }

    private fun ensureNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(notificationsEnabled())
            return
        }

        if (pendingNotificationPermissionResult != null) {
            result.error("permission_in_progress", "Notification permission request is already active.", null)
            return
        }

        pendingNotificationPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            NOTIFICATION_PERMISSION_REQUEST
        )
    }

    private fun notificationsEnabled(): Boolean {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!manager.areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = manager.getNotificationChannel("wifi_card_verification")
            if (channel != null && channel.importance == NotificationManager.IMPORTANCE_NONE) {
                return false
            }
        }
        return true
    }

    private fun startVerificationForeground(
        arguments: Any?,
        result: MethodChannel.Result
    ) {
        if (!notificationsEnabled()) {
            result.success(false)
            return
        }

        val values = arguments as? Map<*, *> ?: emptyMap<Any, Any>()
        val intent = Intent(this, VerificationForegroundService::class.java).apply {
            action = VerificationForegroundService.ACTION_START
            putExtra(VerificationForegroundService.EXTRA_SESSION_ID, values["sessionId"] as? String)
            putExtra(VerificationForegroundService.EXTRA_TOTAL_ITEMS, (values["totalItems"] as? Number)?.toInt() ?: 0)
            putExtra("title", values["title"] as? String)
            putExtra("runningText", values["runningText"] as? String)
            putExtra("pausedText", values["pausedText"] as? String)
            putExtra("waitingText", values["waitingText"] as? String)
            putExtra("cancellingText", values["cancellingText"] as? String)
            putExtra("completedText", values["completedText"] as? String)
            putExtra("interruptedText", values["interruptedText"] as? String)
            putExtra("interruptedBody", values["interruptedBody"] as? String)
            putExtra("pauseAction", values["pauseAction"] as? String)
            putExtra("resumeAction", values["resumeAction"] as? String)
            putExtra("cancelAction", values["cancelAction"] as? String)
            putExtra("dismissAction", values["dismissAction"] as? String)
        }

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
            result.success(true)
        } catch (error: Exception) {
            result.error("foreground_start_failed", error.message ?: "Foreground service could not start.", null)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED &&
                notificationsEnabled()
            pendingNotificationPermissionResult?.success(granted)
            pendingNotificationPermissionResult = null
        }
    }

    @Suppress("DEPRECATION")
    private fun isWifiConnected(): Boolean {
        val manager =
            getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val wifi = manager.getNetworkInfo(ConnectivityManager.TYPE_WIFI)
        return wifi?.isConnected == true
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE
        )
    }
}
