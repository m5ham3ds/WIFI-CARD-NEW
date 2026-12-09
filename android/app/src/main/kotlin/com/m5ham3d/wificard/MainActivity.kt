package com.m5ham3d.wificard

import android.Manifest
import android.app.KeyguardManager
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.View
import android.view.ViewGroup
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.util.UUID
import java.util.concurrent.TimeUnit
import java.util.concurrent.ConcurrentHashMap

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val ENGINE_ID = "wifi_card_main_engine"
        const val MAIN_ACTIVITY_ACTIVE_FILE = "wifi_card_main_activity_active.txt"
        const val PENDING_LEGACY_TEST_NAVIGATION_FILE = "wifi_card_pending_legacy_test_navigation.txt"
        private const val CRASH_RESTART_REQUEST_FILE = "wifi_card_crash_restart_request.txt"
        private const val CRASH_RESTART_ACK_FILE = "wifi_card_crash_restart_ack.txt"
        private const val LEGACY_START_ACK_TIMEOUT_MS = 12_000L
        private val mainHandler = Handler(Looper.getMainLooper())
        private val pendingLegacyStartResults =
            ConcurrentHashMap<String, MethodChannel.Result>()
        private val pendingLegacyStartTimeouts =
            ConcurrentHashMap<String, Runnable>()

        /**
         * Complete the Flutter start call only after Android has parsed the run
         * configuration and promoted the service to foreground mode.
         */
        fun completeLegacyTestStart(requestId: String?, errorMessage: String? = null) {
            val id = requestId?.takeIf { it.isNotBlank() } ?: return
            val pending = pendingLegacyStartResults.remove(id) ?: return
            pendingLegacyStartTimeouts.remove(id)?.let(mainHandler::removeCallbacks)
            if (errorMessage == null) {
                pending.success(true)
            } else {
                pending.error("legacy_test_start_failed", errorMessage, null)
            }
        }
        private const val NETWORK_CHANNEL = "wifi_card/network"
        private const val NETWORK_EVENTS = "wifi_card/network_events"
        private const val BACKGROUND_EXECUTION_CHANNEL = "wifi_card/background_execution"
        private const val FOREGROUND_CHANNEL = "wifi_card/foreground"
        private const val FOREGROUND_EVENTS = "wifi_card/foreground_events"
        private const val LEGACY_TEST_CHANNEL = "wifi_card/legacy_test"
        private const val LEGACY_TEST_EVENTS = "wifi_card/legacy_test_events"
        private const val LEGACY_TEST_NAVIGATION_EVENTS = "wifi_card/legacy_test_navigation"
        private const val LEGACY_TEST_NAVIGATION_CONTROL = "wifi_card/legacy_test_navigation_control"
        const val ACTION_OPEN_LEGACY_TEST_NOTIFICATION = "com.m5ham3d.wificard.OPEN_LEGACY_TEST_NOTIFICATION"
        private const val APP_LOCK_BIOMETRIC_CHANNEL = "wifi_card/app_lock_biometrics"
        private const val CRASH_SUPPORT_CHANNEL = "wifi_card/crash_support"
        private const val NOTIFICATION_PERMISSION_REQUEST = 7350
    }

    private var pendingNotificationPermissionResult: MethodChannel.Result? = null
    private var pendingNotificationPermissionChannelId = "wifi_card_verification"
    private var configuredChannelsEngine: FlutterEngine? = null
    private var wifiNetworkCallback: ConnectivityManager.NetworkCallback? = null
    private var wifiEventSink: EventChannel.EventSink? = null
    private var appLockBiometricPrompt: BiometricPrompt? = null
    private var pendingAppLockBiometricResult: MethodChannel.Result? = null
    private var appLockBiometricFailures = 0
    private var legacyTestNavigationSink: EventChannel.EventSink? = null
    private var pendingLegacyTestNavigation = false
    private var successSoundPreviewPlayer: MediaPlayer? = null
    private var successSoundPreviewFile: File? = null
    private var successSoundPreviewAudioManager: AudioManager? = null
    private var successSoundPreviewFocusRequest: Any? = null
    private var successSoundPreviewFocusListener: AudioManager.OnAudioFocusChangeListener? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        markMainActivityActive()
        dispatchLegacyTestNotificationIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        dispatchLegacyTestNotificationIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        consumePendingLegacyTestNavigation()
    }

    private fun consumePendingLegacyTestNavigation() {
        val marker = File(filesDir, PENDING_LEGACY_TEST_NAVIGATION_FILE)
        if (!marker.isFile) return
        try {
            // Delete before publishing so a repeated lifecycle callback cannot
            // dispatch the same notification navigation more than once.
            if (!marker.delete() && marker.exists()) return
            pendingLegacyTestNavigation = true
            flushLegacyTestNavigation()
        } catch (error: Exception) {
            android.util.Log.w("WiFiCard", "Could not consume notification navigation request.", error)
        }
    }

    private fun markMainActivityActive() {
        try {
            FileOutputStream(File(filesDir, MAIN_ACTIVITY_ACTIVE_FILE), false).use { output ->
                output.write(android.os.Process.myPid().toString().toByteArray(Charsets.UTF_8))
                output.fd.sync()
            }
        } catch (error: Exception) {
            android.util.Log.w("WiFiCard", "Could not mark MainActivity as active.", error)
        }
    }

    /**
     * Called only after FragmentActivity.onDestroy() has detached FlutterFragment.
     * The native recovery process waits for this token before starting a new host.
     */
    private fun acknowledgeCrashRestartAfterFragmentDetach(removeActiveMarker: Boolean) {
        try {
            if (removeActiveMarker) {
                File(filesDir, MAIN_ACTIVITY_ACTIVE_FILE).delete()
            }
            val requestFile = File(filesDir, CRASH_RESTART_REQUEST_FILE)
            val token = requestFile.takeIf { it.isFile }
                ?.readText(Charsets.UTF_8)
                ?.trim()
                .orEmpty()
            if (token.isBlank()) return

            FileOutputStream(File(filesDir, CRASH_RESTART_ACK_FILE), false).use { output ->
                output.write(token.toByteArray(Charsets.UTF_8))
                output.fd.sync()
            }
        } catch (error: Exception) {
            android.util.Log.e("WiFiCard", "Could not acknowledge Flutter host teardown.", error)
        }
    }

    private fun dispatchLegacyTestNotificationIntent(openIntent: Intent?) {
        if (openIntent?.action != ACTION_OPEN_LEGACY_TEST_NOTIFICATION) return
        openIntent.action = null
        pendingLegacyTestNavigation = true
        flushLegacyTestNavigation()
    }

    private fun flushLegacyTestNavigation() {
        val sink = legacyTestNavigationSink ?: return
        if (!pendingLegacyTestNavigation) return
        pendingLegacyTestNavigation = false
        sink.success("open_legacy_test")
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        val cache = FlutterEngineCache.getInstance()
        cache.get(ENGINE_ID)?.let { cached ->
            configureAppChannels(cached)
            return cached
        }

        val engine = FlutterEngine(context)
        // The foreground test service uses this engine's Dart messenger for
        // incremental card generation and result persistence.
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
            CRASH_SUPPORT_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "readCrashReport" -> {
                    result.success(crashReportFile().takeIf { it.isFile }?.readText(Charsets.UTF_8))
                }
                "writeCrashReport" -> {
                    try {
                        val report = call.arguments as? String
                            ?: throw IllegalArgumentException("Missing crash report.")
                        crashReportFile().writeText(report.take(256 * 1024), Charsets.UTF_8)
                        result.success(true)
                    } catch (error: Exception) {
                        result.error("crash_report_write_failed", error.message, null)
                    }
                }
                "readUiPreferences" -> {
                    val preferences = getSharedPreferences(
                        WifiCardApplication.CRASH_PREFERENCES_FILE,
                        Context.MODE_PRIVATE
                    )
                    result.success(
                        mapOf(
                            "locale" to (preferences.getString("locale", "system") ?: "system"),
                            "theme" to (preferences.getString("theme", "system") ?: "system"),
                            "accent" to (preferences.getString("accent", "blue") ?: "blue")
                        )
                    )
                }
                "saveUiPreferences" -> {
                    val values = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                    val locale = (values["locale"] as? String)
                        ?.takeIf { it in setOf("system", "ar", "en") } ?: "system"
                    val theme = (values["theme"] as? String)
                        ?.takeIf { it in setOf("system", "light", "dark") } ?: "system"
                    val accent = (values["accent"] as? String)
                        ?.takeIf { it in setOf("red", "blue", "purple", "yellow", "green") } ?: "blue"
                    getSharedPreferences(
                        WifiCardApplication.CRASH_PREFERENCES_FILE,
                        Context.MODE_PRIVATE
                    ).edit()
                        .putString("locale", locale)
                        .putString("theme", theme)
                        .putString("accent", accent)
                        .apply()
                    result.success(true)
                }
                "collectLogcat" -> collectCrashLogs(result)
                "showCrashRecovery" -> {
                    try {
                        val report = call.arguments as? String
                            ?: throw IllegalArgumentException("Missing crash report.")
                        WifiCardApplication.persistCrashReport(this, report)
                        if (!CrashRecoveryActivity.launch(this)) {
                            throw IllegalStateException(
                                "Android could not start the isolated recovery Activity."
                            )
                        }
                        // The running foreground service keeps its reference to
                        // this engine's messenger. Remove only the cache entry: the
                        // existing Activity remains the sole UI host until recovery
                        // brings its task back instead of launching another Activity.
                        FlutterEngineCache.getInstance().remove(ENGINE_ID)
                        result.success(true)
                        // Preserve the app task in Recents while the isolated recovery
                        // Activity is shown in its own excluded task.
                        moveTaskToBack(true)
                    } catch (error: Exception) {
                        result.error("crash_recovery_launch_failed", error.message, null)
                    }
                }
                "restartApp" -> restartApplication(result)
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            APP_LOCK_BIOMETRIC_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "authenticate" -> authenticateAppLockBiometric(call.arguments, result)
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NETWORK_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "isWifiConnected" -> result.success(isWifiConnected())
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NETWORK_EVENTS
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                startWifiMonitoring(events)
            }

            override fun onCancel(arguments: Any?) {
                stopWifiMonitoring()
            }
        })

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BACKGROUND_EXECUTION_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getStatus" -> {
                    try {
                        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
                        val optimizationSupported = Build.VERSION.SDK_INT >= Build.VERSION_CODES.M
                        val status = hashMapOf<String, Any>(
                            "batteryOptimizationApplicable" to optimizationSupported,
                            "ignoringBatteryOptimizations" to (
                                !optimizationSupported ||
                                    powerManager.isIgnoringBatteryOptimizations(packageName)
                                ),
                            "powerSaveMode" to powerManager.isPowerSaveMode,
                            "manufacturer" to Build.MANUFACTURER,
                            "brand" to Build.BRAND,
                            "model" to Build.MODEL,
                            "sdkInt" to Build.VERSION.SDK_INT
                        )
                        status.putAll(LegacyVoucherTestService.runtimeDiagnostics())
                        result.success(status)
                    } catch (error: Exception) {
                        result.error(
                            "background_status_failed",
                            error.message ?: "Could not read background execution status.",
                            null
                        )
                    }
                }
                "openBatteryOptimizationSettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                        result.success(true)
                    } catch (error: Exception) {
                        result.error(
                            "battery_settings_unavailable",
                            error.message ?: "Battery optimization settings are unavailable.",
                            null
                        )
                    }
                }
                "openAppSettings" -> {
                    try {
                        startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName")
                            )
                        )
                        result.success(true)
                    } catch (error: Exception) {
                        result.error(
                            "app_settings_unavailable",
                            error.message ?: "App settings are unavailable.",
                            null
                        )
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            FOREGROUND_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "ensureNotificationPermission" -> ensureNotificationPermission(result)
                "ensureLegacyTestNotificationPermission" -> ensureNotificationPermission(
                    result,
                    LegacyVoucherTestService.CHANNEL_ID
                )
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

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LEGACY_TEST_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "previewSuccessSound" -> previewSuccessSound(result)
                "prepare" -> startLegacyTestPreparation(call.arguments, result)
                "abortPreparation" -> sendLegacyTestCommand(
                    LegacyVoucherTestService.ACTION_ABORT_PREPARATION,
                    result
                )
                "start" -> {
                    if (!notificationsEnabled(LegacyVoucherTestService.CHANNEL_ID)) {
                        result.success(false)
                    } else {
                        var requestId: String? = null
                        var configFileName: String? = null
                        try {
                            val values = call.arguments as? Map<*, *>
                                ?: throw IllegalArgumentException("Missing legacy session configuration.")
                            val jsonValues = values.entries.associate { it.key.toString() to it.value }
                            val rawConfig = JSONObject(jsonValues).toString()
                            val id = UUID.randomUUID().toString()
                            requestId = id
                            val fileName = "legacy_test_config_$id.json"
                            configFileName = fileName
                            File(cacheDir, fileName).writeText(rawConfig, Charsets.UTF_8)
                            val timeout = Runnable {
                                completeLegacyTestStart(
                                    id,
                                    "انتهت مهلة انتظار قبول خدمة اختبار WebView لإعدادات العملية."
                                )
                            }
                            pendingLegacyStartResults[id] = result
                            pendingLegacyStartTimeouts[id] = timeout
                            mainHandler.postDelayed(timeout, LEGACY_START_ACK_TIMEOUT_MS)

                            val intent = Intent(this, LegacyVoucherTestService::class.java).apply {
                                action = LegacyVoucherTestService.ACTION_START
                                putExtra(LegacyVoucherTestService.EXTRA_CONFIG_FILE_NAME, fileName)
                                putExtra(LegacyVoucherTestService.EXTRA_START_REQUEST_ID, id)
                                putExtra(
                                    LegacyVoucherTestService.EXTRA_PREPARE_TOTAL,
                                    (values["requestedCount"] as? Number)?.toInt() ?: 0
                                )
                            }
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                startForegroundService(intent)
                            } else {
                                startService(intent)
                            }
                        } catch (error: Exception) {
                            configFileName?.let { File(cacheDir, it).delete() }
                            val safeMessage = "تعذر إرسال طلب تشغيل محرك WebView إلى Android."
                            if (requestId != null) {
                                completeLegacyTestStart(requestId, safeMessage)
                            } else {
                                result.error("legacy_test_start_failed", safeMessage, null)
                            }
                        }
                    }
                }
                "pause" -> sendLegacyTestCommand(LegacyVoucherTestService.ACTION_PAUSE, result)
                "resume" -> sendLegacyTestCommand(LegacyVoucherTestService.ACTION_RESUME, result)
                "cancel" -> sendLegacyTestCommand(LegacyVoucherTestService.ACTION_CANCEL, result)
                "stop" -> {
                    stopService(Intent(this, LegacyVoucherTestService::class.java))
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LEGACY_TEST_EVENTS
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                LegacyVoucherTestService.setEventSink(events)
            }

            override fun onCancel(arguments: Any?) {
                LegacyVoucherTestService.setEventSink(null)
            }
        })

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LEGACY_TEST_NAVIGATION_EVENTS
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                legacyTestNavigationSink = events
                flushLegacyTestNavigation()
            }

            override fun onCancel(arguments: Any?) {
                legacyTestNavigationSink = null
            }
        })

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LEGACY_TEST_NAVIGATION_CONTROL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "consumePending" -> {
                    val pending = pendingLegacyTestNavigation
                    pendingLegacyTestNavigation = false
                    result.success(pending)
                }
                else -> result.notImplemented()
            }
        }

    }


    private fun crashReportFile(): File =
        File(filesDir, WifiCardApplication.CRASH_REPORT_FILE)

    private fun collectCrashLogs(result: MethodChannel.Result) {
        Thread {
            val report = try {
                crashReportFile().takeIf { it.isFile }?.readText(Charsets.UTF_8).orEmpty()
            } catch (_: Exception) {
                ""
            }
            val logcat = try {
                val process = ProcessBuilder(
                    "logcat", "-d", "-v", "threadtime", "-t", "1500"
                ).redirectErrorStream(true).start()
                val output = process.inputStream.bufferedReader().use { it.readText() }
                process.waitFor(6, TimeUnit.SECONDS)
                WifiCardApplication.sanitizeCrashReport(output).takeLast(500 * 1024)
            } catch (error: Exception) {
                "Logcat collection unavailable: ${error.javaClass.simpleName}: ${error.message}"
            }
            val combined = buildString {
                appendLine("========== WIFI CARD CRASH REPORT ==========")
                appendLine(report.ifBlank { "No persisted crash report was available." })
                appendLine()
                appendLine("========== ANDROID LOGCAT (last 1500 lines) ==========")
                append(logcat.ifBlank { "No Logcat output was returned by Android." })
            }.takeLast(600 * 1024)
            mainHandler.post { result.success(combined) }
        }.start()
    }

    private fun restartApplication(result: MethodChannel.Result) {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        if (launchIntent == null) {
            result.error("restart_intent_unavailable", "The app launch activity is unavailable.", null)
            return
        }

        val reportBeforeRestart = try {
            crashReportFile().takeIf { it.isFile }?.readText(Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }

        try {
            // Each MainActivity owns a distinct FlutterEngine. The previous
            // engine is never shared with a second Activity during restart.
            crashReportFile().delete()
            launchIntent.addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
            )
            startActivity(launchIntent)
            result.success(true)
            finish()
        } catch (error: Exception) {
            if (reportBeforeRestart != null) {
                try {
                    WifiCardApplication.persistCrashReport(this, reportBeforeRestart)
                } catch (_: Exception) {
                    // Keep the original restart error as the primary failure.
                }
            }
            result.error("restart_failed", error.message, null)
        }
    }

    /**
     * Android reports each rejected fingerprint/face scan through
     * onAuthenticationFailed while keeping the system prompt open. This is
     * the reliable place to enforce a true three-scan fallback.
     */
    private fun authenticateAppLockBiometric(
        arguments: Any?,
        result: MethodChannel.Result
    ) {
        if (pendingAppLockBiometricResult != null) {
            result.error(
                "biometric_in_progress",
                "Biometric authentication is already active.",
                null
            )
            return
        }

        val values = arguments as? Map<*, *> ?: emptyMap<Any, Any>()
        val hasPin = values["hasPin"] as? Boolean ?: true
        val supportsDeviceCredential =
            !hasPin && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R
        val allowedAuthenticators = if (supportsDeviceCredential) {
            BiometricManager.Authenticators.BIOMETRIC_WEAK or
                BiometricManager.Authenticators.DEVICE_CREDENTIAL
        } else {
            BiometricManager.Authenticators.BIOMETRIC_WEAK
        }
        val availability = BiometricManager.from(this).canAuthenticate(
            allowedAuthenticators
        )
        val deviceCredentialAvailable = if (!hasPin) {
            val keyguard = getSystemService(KEYGUARD_SERVICE) as KeyguardManager
            keyguard.isDeviceSecure
        } else {
            false
        }
        if (availability != BiometricManager.BIOMETRIC_SUCCESS &&
            !deviceCredentialAvailable
        ) {
            result.success(
                mapOf(
                    "status" to "unavailable",
                    "failedAttempts" to appLockBiometricFailures
                )
            )
            return
        }

        val reason = (values["localizedReason"] as? String)
            ?.takeIf { it.isNotBlank() }
            ?: "Authenticate to unlock WiFi Card."
        val fallbackLabel = (values["fallbackLabel"] as? String)
            ?.takeIf { it.isNotBlank() }
            ?: "Use app PIN"
        val previousFailures = (values["failedAttempts"] as? Number)
            ?.toInt()
            ?.coerceIn(0, 2) ?: 0

        appLockBiometricFailures = previousFailures
        pendingAppLockBiometricResult = result

        val callback = object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(
                authenticationResult: BiometricPrompt.AuthenticationResult
            ) {
                appLockBiometricFailures = 0
                finishAppLockBiometric("success", 0)
            }

            override fun onAuthenticationFailed() {
                appLockBiometricFailures += 1
                if (hasPin && appLockBiometricFailures >= 3) {
                    val prompt = appLockBiometricPrompt
                    finishAppLockBiometric("pin_required", 3)
                    prompt?.cancelAuthentication()
                }
            }

            override fun onAuthenticationError(
                errorCode: Int,
                errString: CharSequence
            ) {
                when (errorCode) {
                    BiometricPrompt.ERROR_NEGATIVE_BUTTON,
                    BiometricPrompt.ERROR_USER_CANCELED,
                    BiometricPrompt.ERROR_CANCELED -> {
                        finishAppLockBiometric(
                            "cancelled",
                            appLockBiometricFailures
                        )
                    }
                    BiometricPrompt.ERROR_LOCKOUT,
                    BiometricPrompt.ERROR_LOCKOUT_PERMANENT -> {
                        finishAppLockBiometric(
                            if (hasPin) "pin_required" else "failed",
                            appLockBiometricFailures
                        )
                    }
                    BiometricPrompt.ERROR_HW_NOT_PRESENT,
                    BiometricPrompt.ERROR_HW_UNAVAILABLE,
                    BiometricPrompt.ERROR_NO_BIOMETRICS,
                    BiometricPrompt.ERROR_NO_DEVICE_CREDENTIAL -> {
                        finishAppLockBiometric(
                            "unavailable",
                            appLockBiometricFailures
                        )
                    }
                    else -> {
                        finishAppLockBiometric(
                            "unavailable",
                            appLockBiometricFailures
                        )
                    }
                }
            }
        }

        val prompt = BiometricPrompt(
            this,
            ContextCompat.getMainExecutor(this),
            callback
        )
        appLockBiometricPrompt = prompt

        try {
            val promptInfoBuilder = BiometricPrompt.PromptInfo.Builder()
                .setTitle("WiFi Card")
                .setSubtitle(reason)
            if (supportsDeviceCredential) {
                promptInfoBuilder.setAllowedAuthenticators(allowedAuthenticators)
            } else if (!hasPin) {
                @Suppress("DEPRECATION")
                promptInfoBuilder.setDeviceCredentialAllowed(true)
            } else {
                promptInfoBuilder
                    .setAllowedAuthenticators(allowedAuthenticators)
                    .setNegativeButtonText(fallbackLabel)
            }
            prompt.authenticate(promptInfoBuilder.build())
        } catch (_: Exception) {
            finishAppLockBiometric(
                "unavailable",
                appLockBiometricFailures
            )
        }
    }

    private fun finishAppLockBiometric(status: String, failures: Int) {
        val pending = pendingAppLockBiometricResult ?: return
        pendingAppLockBiometricResult = null
        appLockBiometricPrompt = null
        pending.success(
            mapOf(
                "status" to status,
                "failedAttempts" to failures.coerceIn(0, 3)
            )
        )
    }

    private fun startLegacyTestPreparation(
        arguments: Any?,
        result: MethodChannel.Result
    ) {
        if (!notificationsEnabled(LegacyVoucherTestService.CHANNEL_ID)) {
            result.success(false)
            return
        }
        val values = arguments as? Map<*, *> ?: emptyMap<Any, Any>()
        val labels = values["labels"] as? Map<*, *> ?: emptyMap<Any, Any>()
        fun label(key: String, fallback: String): String =
            labels[key] as? String ?: fallback
        val intent = Intent(this, LegacyVoucherTestService::class.java).apply {
            action = LegacyVoucherTestService.ACTION_PREPARE
            putExtra(
                LegacyVoucherTestService.EXTRA_PREPARE_TOTAL,
                ((values["total"] as? Number)?.toInt() ?: 0).coerceIn(0, 9999)
            )
            putExtra(LegacyVoucherTestService.EXTRA_PREPARE_TITLE, label("title", "التحقق من بطاقات Wi-Fi"))
            putExtra(LegacyVoucherTestService.EXTRA_PREPARE_RUNNING, label("running", "جارٍ تجهيز العملية"))
            putExtra(LegacyVoucherTestService.EXTRA_PREPARE_PAUSED, label("paused", "متوقف مؤقتًا"))
            putExtra(LegacyVoucherTestService.EXTRA_PREPARE_WAITING, label("waiting", "بانتظار Wi-Fi"))
            putExtra(LegacyVoucherTestService.EXTRA_PREPARE_PAUSE_ACTION, label("pauseAction", "إيقاف مؤقت"))
            putExtra(LegacyVoucherTestService.EXTRA_PREPARE_RESUME_ACTION, label("resumeAction", "استئناف"))
            putExtra(LegacyVoucherTestService.EXTRA_PREPARE_CANCEL_ACTION, label("cancelAction", "إلغاء"))
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
            result.success(true)
        } catch (error: Exception) {
            result.error(
                "legacy_test_prepare_failed",
                error.message ?: "Could not start the test preparation notification.",
                null
            )
        }
    }

    private fun sendLegacyTestCommand(
        action: String,
        result: MethodChannel.Result
    ) {
        try {
            startService(
                Intent(this, LegacyVoucherTestService::class.java).apply {
                    this.action = action
                }
            )
            result.success(true)
        } catch (error: Exception) {
            result.error(
                "legacy_test_command_failed",
                error.message ?: "Could not send a command to the legacy test engine.",
                null
            )
        }
    }

    private fun ensureNotificationPermission(
        result: MethodChannel.Result,
        channelId: String = "wifi_card_verification"
    ) {
        if (Build.VERSION.SDK_INT < 33 ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(notificationsEnabled(channelId))
            return
        }

        if (pendingNotificationPermissionResult != null) {
            result.error("permission_in_progress", "Notification permission request is already active.", null)
            return
        }

        pendingNotificationPermissionResult = result
        pendingNotificationPermissionChannelId = channelId
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            NOTIFICATION_PERMISSION_REQUEST
        )
    }

    private fun notificationsEnabled(channelId: String = "wifi_card_verification"): Boolean {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!manager.areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = manager.getNotificationChannel(channelId)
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
                notificationsEnabled(pendingNotificationPermissionChannelId)
            pendingNotificationPermissionResult?.success(granted)
            pendingNotificationPermissionResult = null
            pendingNotificationPermissionChannelId = "wifi_card_verification"
        }
    }

    private fun previewSuccessSound(result: MethodChannel.Result) {
        releaseSuccessSoundPreview()
        var responseDelivered = false
        fun respondUnavailable() {
            if (!responseDelivered) {
                responseDelivered = true
                result.success(false)
            }
        }
        fun respondFailure(message: String) {
            if (!responseDelivered) {
                responseDelivered = true
                result.error("success_sound_preview_failed", message, null)
            }
        }

        try {
            val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                ?: run {
                    respondUnavailable()
                    return
                }

            fun streamIsAudible(streamType: Int): Boolean = try {
                audioManager.getStreamVolume(streamType) > 0 &&
                    !audioManager.isStreamMute(streamType)
            } catch (_: Exception) {
                false
            }

            val ringerMode = try {
                audioManager.ringerMode
            } catch (_: Exception) {
                AudioManager.RINGER_MODE_NORMAL
            }
            val route = when {
                streamIsAudible(AudioManager.STREAM_MUSIC) ->
                    Triple(
                        AudioAttributes.USAGE_MEDIA,
                        AudioManager.STREAM_MUSIC,
                        "media"
                    )
                ringerMode != AudioManager.RINGER_MODE_NORMAL -> null
                streamIsAudible(AudioManager.STREAM_NOTIFICATION) ->
                    Triple(
                        AudioAttributes.USAGE_NOTIFICATION_EVENT,
                        AudioManager.STREAM_NOTIFICATION,
                        "notification"
                    )
                streamIsAudible(AudioManager.STREAM_RING) ->
                    Triple(
                        AudioAttributes.USAGE_NOTIFICATION_RINGTONE,
                        AudioManager.STREAM_RING,
                        "ringtone"
                    )
                else -> null
            } ?: run {
                respondUnavailable()
                return
            }

            val attributes = AudioAttributes.Builder()
                .setUsage(route.first)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val focusListener = AudioManager.OnAudioFocusChangeListener { focusChange ->
                if (focusChange == AudioManager.AUDIOFOCUS_LOSS ||
                    focusChange == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT
                ) {
                    respondUnavailable()
                    releaseSuccessSoundPreview()
                }
            }
            successSoundPreviewAudioManager = audioManager
            successSoundPreviewFocusListener = focusListener
            val focusGranted = try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    val focusRequest = AudioFocusRequest.Builder(
                        AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
                    )
                        .setAudioAttributes(attributes)
                        .setOnAudioFocusChangeListener(focusListener, Handler(mainLooper))
                        .setWillPauseWhenDucked(false)
                        .build()
                    successSoundPreviewFocusRequest = focusRequest
                    audioManager.requestAudioFocus(focusRequest) ==
                        AudioManager.AUDIOFOCUS_REQUEST_GRANTED
                } else {
                    @Suppress("DEPRECATION")
                    audioManager.requestAudioFocus(
                        focusListener,
                        route.second,
                        AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
                    ) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
                }
            } catch (_: Exception) {
                false
            }
            if (!focusGranted) {
                releaseSuccessSoundPreview()
                respondUnavailable()
                return
            }

            val soundFile = File(cacheDir, "sound-notification-preview.mp3")
            assets.open("sound-notification.mp3").use { input ->
                soundFile.outputStream().use { output -> input.copyTo(output) }
            }
            val player = MediaPlayer()
            successSoundPreviewPlayer = player
            successSoundPreviewFile = soundFile
            player.setAudioAttributes(attributes)
            player.setOnPreparedListener { preparedPlayer ->
                if (successSoundPreviewPlayer === preparedPlayer) {
                    try {
                        preparedPlayer.start()
                        if (!responseDelivered) {
                            responseDelivered = true
                            result.success(true)
                        }
                    } catch (_: Exception) {
                        releaseSuccessSoundPreview(preparedPlayer)
                        respondFailure("Android could not start the success sound preview.")
                    }
                } else {
                    preparedPlayer.release()
                }
            }
            player.setOnCompletionListener { completedPlayer ->
                releaseSuccessSoundPreview(completedPlayer)
            }
            player.setOnErrorListener { failedPlayer, what, extra ->
                android.util.Log.w(
                    "WiFiCard",
                    "Success sound preview failed ($what/$extra)."
                )
                releaseSuccessSoundPreview(failedPlayer)
                respondFailure("Android could not play the success sound preview.")
                true
            }
            player.setDataSource(soundFile.absolutePath)
            player.prepareAsync()
        } catch (_: Exception) {
            releaseSuccessSoundPreview()
            respondFailure("The success sound preview is unavailable.")
        }
    }

    private fun releaseSuccessSoundPreview(expectedPlayer: MediaPlayer? = null) {
        val currentPlayer = successSoundPreviewPlayer
        if (expectedPlayer != null && currentPlayer !== expectedPlayer) {
            try {
                expectedPlayer.setOnPreparedListener(null)
                expectedPlayer.setOnCompletionListener(null)
                expectedPlayer.setOnErrorListener(null)
                expectedPlayer.release()
            } catch (_: Exception) {
            }
            return
        }

        successSoundPreviewPlayer = null
        try {
            currentPlayer?.setOnPreparedListener(null)
            currentPlayer?.setOnCompletionListener(null)
            currentPlayer?.setOnErrorListener(null)
            currentPlayer?.release()
        } catch (_: Exception) {
        }
        successSoundPreviewFile?.delete()
        successSoundPreviewFile = null

        val audioManager = successSoundPreviewAudioManager
        val focusRequest = successSoundPreviewFocusRequest
        val focusListener = successSoundPreviewFocusListener
        try {
            if (audioManager != null) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    if (focusRequest is AudioFocusRequest) {
                        audioManager.abandonAudioFocusRequest(focusRequest)
                    }
                } else if (focusListener != null) {
                    @Suppress("DEPRECATION")
                    audioManager.abandonAudioFocus(focusListener)
                }
            }
        } catch (_: Exception) {
        }
        successSoundPreviewAudioManager = null
        successSoundPreviewFocusRequest = null
        successSoundPreviewFocusListener = null
    }

    /**
     * Wi-Fi transport is separate from Internet validation: captive portals
     * can be reached before Android marks the network as Internet-validated.
     */
    private fun isWifiConnected(): Boolean {
        return try {
            val manager = getSystemService(Context.CONNECTIVITY_SERVICE)
                as? ConnectivityManager ?: return false
            val active = manager.activeNetwork
            if (active != null &&
                manager.getNetworkCapabilities(active)
                    ?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
            ) return true

            manager.allNetworks.any { network ->
                manager.getNetworkCapabilities(network)
                    ?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
            }
        } catch (_: SecurityException) {
            false
        } catch (_: RuntimeException) {
            false
        }
    }

    private fun startWifiMonitoring(events: EventChannel.EventSink?) {
        stopWifiMonitoring()
        wifiEventSink = events
        val manager = getSystemService(Context.CONNECTIVITY_SERVICE)
            as? ConnectivityManager
        if (manager == null) {
            publishWifiStatus()
            return
        }

        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) = publishWifiStatus()
            override fun onLost(network: Network) = publishWifiStatus()
            override fun onCapabilitiesChanged(
                network: Network,
                networkCapabilities: NetworkCapabilities
            ) = publishWifiStatus()
            override fun onUnavailable() = publishWifiStatus()
        }

        try {
            val request = NetworkRequest.Builder()
                .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                .build()
            manager.registerNetworkCallback(request, callback)
            wifiNetworkCallback = callback
        } catch (_: SecurityException) {
            wifiNetworkCallback = null
        } catch (_: RuntimeException) {
            wifiNetworkCallback = null
        }
        publishWifiStatus()
    }

    private fun publishWifiStatus() {
        val connected = isWifiConnected()
        runOnUiThread { wifiEventSink?.success(connected) }
    }

    private fun stopWifiMonitoring() {
        val callback = wifiNetworkCallback
        wifiNetworkCallback = null
        if (callback != null) {
            try {
                val manager = getSystemService(Context.CONNECTIVITY_SERVICE)
                    as? ConnectivityManager
                manager?.unregisterNetworkCallback(callback)
            } catch (_: IllegalArgumentException) {
                // Android may already have removed this callback.
            } catch (_: SecurityException) {
                // Further status updates are unavailable without permission.
            }
        }
        wifiEventSink = null
    }

    private fun findHostedFlutterView(view: View): FlutterView? {
        if (view is FlutterView) return view
        if (view is ViewGroup) {
            for (index in 0 until view.childCount) {
                findHostedFlutterView(view.getChildAt(index))?.let { return it }
            }
        }
        return null
    }

    /**
     * Detach the hosted view before Android tears down its window. The engine
     * itself stays alive for LegacyVoucherTestService callbacks; task recovery
     * must resume this Activity rather than attach that engine to a second one.
     */
    private fun detachFlutterViewBeforeActivityTeardown() {
        val flutterView = try {
            findHostedFlutterView(window.decorView)
        } catch (error: Exception) {
            android.util.Log.w("WiFiCard", "Could not locate FlutterView during Activity teardown.", error)
            null
        } ?: return

        try {
            flutterView.detachFromFlutterEngine()
        } catch (error: Exception) {
            android.util.Log.w("WiFiCard", "Could not detach FlutterView before Activity teardown.", error)
        }

        flutterView.visibility = View.GONE
        (flutterView.parent as? ViewGroup)?.removeView(flutterView)
    }

    override fun onDestroy() {
        val changingConfigurations = isChangingConfigurations
        stopWifiMonitoring()
        releaseSuccessSoundPreview()
        detachFlutterViewBeforeActivityTeardown()
        super.onDestroy()
        acknowledgeCrashRestartAfterFragmentDetach(
            removeActiveMarker = !changingConfigurations
        )
    }

}
