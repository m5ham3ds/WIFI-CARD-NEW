package com.m5ham3d.wificard

import android.app.ActivityManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.http.SslError
import android.net.wifi.WifiManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.text.SpannableString
import android.text.Spanned
import android.text.TextPaint
import android.text.style.ForegroundColorSpan
import android.util.TypedValue
import android.widget.RemoteViews
import android.os.IBinder
import android.os.PowerManager
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.View
import android.webkit.CookieManager
import android.webkit.SslErrorHandler
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import com.m5ham3d.wificard.engine.CardLifecycleState
import com.m5ham3d.wificard.engine.CardTestOutcome
import com.m5ham3d.wificard.engine.LegacyRouterProfile
import com.m5ham3d.wificard.engine.LegacyRouterHostPolicy
import com.m5ham3d.wificard.engine.MotasemTestStrategy
import com.m5ham3d.wificard.engine.PreflightSessionState
import com.m5ham3d.wificard.engine.RouterStrategyFactory
import com.m5ham3d.wificard.engine.RouterTestStrategy
import com.m5ham3d.wificard.engine.ResultCategory
import com.m5ham3d.wificard.engine.LegacyLog
import com.m5ham3d.wificard.engine.PortalTiming
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.joinAll
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.TimeoutCancellationException
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/**
 * Android-native port of the legacy captive-portal WebView engine.
 *
 * It owns WebView instances and portal navigation on Android's main thread.
 * Flutter receives only progress and masked diagnostics. A per-card callback
 * must be acknowledged by Flutter's SQLite repository before a worker can
 * cross the READY_FOR_NEXT barrier.
 */
class LegacyVoucherTestService : Service() {

    companion object {
        const val ACTION_PREPARE = "com.m5ham3d.wificard.LEGACY_TEST_PREPARE"
        const val ACTION_ABORT_PREPARATION = "com.m5ham3d.wificard.LEGACY_TEST_ABORT_PREPARATION"
        const val ACTION_START = "com.m5ham3d.wificard.LEGACY_TEST_START"
        const val ACTION_PAUSE = "com.m5ham3d.wificard.LEGACY_TEST_PAUSE"
        const val ACTION_RESUME = "com.m5ham3d.wificard.LEGACY_TEST_RESUME"
        const val ACTION_CANCEL = "com.m5ham3d.wificard.LEGACY_TEST_CANCEL"
        const val ACTION_NOTIFICATION_DISMISSED = "com.m5ham3d.wificard.LEGACY_TEST_NOTIFICATION_DISMISSED"
        const val EXTRA_PREPARE_TOTAL = "legacy_test_prepare_total"
        const val EXTRA_PREPARE_TITLE = "legacy_test_prepare_title"
        const val EXTRA_PREPARE_RUNNING = "legacy_test_prepare_running"
        const val EXTRA_PREPARE_PAUSED = "legacy_test_prepare_paused"
        const val EXTRA_PREPARE_WAITING = "legacy_test_prepare_waiting"
        const val EXTRA_PREPARE_PAUSE_ACTION = "legacy_test_prepare_pause_action"
        const val EXTRA_PREPARE_RESUME_ACTION = "legacy_test_prepare_resume_action"
        const val EXTRA_PREPARE_CANCEL_ACTION = "legacy_test_prepare_cancel_action"
        const val EXTRA_CONFIG = "legacy_test_config" // Backward compatibility for older callers.
        const val EXTRA_CONFIG_FILE_NAME = "legacy_test_config_file_name"
        const val EXTRA_START_REQUEST_ID = "legacy_test_start_request_id"
        const val CHANNEL_ID = "wifi_card_legacy_test"
        private const val NOTIFICATION_ID = 7358
        private const val CALLBACK_CHANNEL = "wifi_card/legacy_test_callbacks"
        private const val ENGINE_ID = "wifi_card_main_engine"

        @Volatile private var runningInstance: LegacyVoucherTestService? = null
        @Volatile private var eventSink: EventChannel.EventSink? = null
        @Volatile private var latestEvent: Map<String, Any?> = mapOf(
            "status" to "standby",
            "completed" to 0,
            "total" to 0,
            "success" to 0,
            "failure" to 0,
            "technical" to 0,
            "screenshotBytes" to null,
            "screenshotFrameSequence" to 0L,
            "screenshotCapturedAtMs" to 0L
        )

        fun setEventSink(sink: EventChannel.EventSink?) {
            eventSink = sink
            sink?.success(latestEvent)
        }

        /**
         * Read-only diagnostics for the background execution settings page.
         * Locks are acquired only for an active WebView session.
         */
        fun runtimeDiagnostics(): Map<String, Any> {
            val service = runningInstance
            return mapOf(
                "foregroundServiceRunning" to (service != null),
                "sessionRunning" to (service?.runJob?.isActive == true),
                "cpuWakeLockHeld" to (service?.wakeLock?.isHeld == true),
                "wifiLockHeld" to (
                    service?.operationWifiLock?.isHeld == true ||
                        service?.operationWifiLowLatencyLock?.isHeld == true
                    ),
                "sessionStatus" to (latestEvent["status"] as? String ?: "standby")
            )
        }

        fun restoreNotificationIfActive() {
            val service = runningInstance ?: return
            android.os.Handler(service.mainLooper).postDelayed({
                service.restoreActiveNotification()
            }, 250L)
        }
    }

    private data class CardTask(val index: Int, val draftId: String, val code: String)

    private data class SuccessSoundRoute(
        val usage: Int,
        val streamType: Int,
        val label: String
    )

    private data class SessionConfig(
        val sessionId: String,
        val batchId: String,
        val requestedCount: Int,
        val router: LegacyRouterProfile,
        val preloadEnabled: Boolean,
        val requestedWorkers: Int,
        val interCardDelayMs: Long,
        val pageLoadDelayMs: Long,
        val cardTestDelayMs: Long,
        val pageLoadWaitForResult: Boolean,
        val cardResultWaitForResult: Boolean,
        val screenshotDelayMs: Long,
        val vibrateOnSuccess: Boolean,
        val soundOnSuccess: Boolean,
        val labels: Map<String, String>
    )

    private data class NavigationToken(
        val generation: Long,
        val targetUrl: String,
        val completion: CompletableDeferred<Boolean>,
        @Volatile var pageStarted: Boolean = false
    )

    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val navigationGeneration = AtomicLong(1000L)
    private val wifiLossGeneration = AtomicLong(0L)
    private val paused = AtomicBoolean(false)
    private val cancelled = AtomicBoolean(false)
    private val aborted = AtomicBoolean(false)
    private val successBarrier = AtomicBoolean(false)
    private val successBarrierGeneration = AtomicLong(0L)
    private val globalRelogging = AtomicBoolean(false)
    private val processed = AtomicInteger(0)
    private val successes = AtomicInteger(0)
    private val failures = AtomicInteger(0)
    private val technical = AtomicInteger(0)
    private val navigation = ConcurrentHashMap<WebView, NavigationToken>()
    private val capturedAlerts = ConcurrentHashMap<WebView, String>()
    private val webViews = mutableListOf<WebView>()

    private var runJob: Job? = null
    private var screenshotJob: Job? = null
    private var successSoundPlayer: MediaPlayer? = null
    private var successSoundFile: File? = null
    private var successSoundAudioManager: AudioManager? = null
    private var successSoundFocusRequest: Any? = null
    private var successSoundFocusListener: AudioManager.OnAudioFocusChangeListener? = null
    private val screenshotFrameSequence = AtomicLong(0L)
    @Volatile private var latestScreenshotBytes: ByteArray? = null
    @Volatile private var latestScreenshotCapturedAtMs: Long = 0L
    private var connectivityManager: ConnectivityManager? = null
    private var networkCallback: ConnectivityManager.NetworkCallback? = null
    private val operationLockGuard = Any()
    private val publishGuard = Any()
    @Volatile private var wakeLock: PowerManager.WakeLock? = null
    @Volatile private var operationWifiLock: WifiManager.WifiLock? = null
    @Volatile private var operationWifiLowLatencyLock: WifiManager.WifiLock? = null
    private var operationLocksActive = false
    private var config: SessionConfig? = null
    private var callbackChannel: MethodChannel? = null
    private var currentLabel: String? = null
    @Volatile private var currentCardCode: String? = null
    @Volatile private var currentPreviewWebView: WebView? = null
    private var lastMessage: String? = null
    private var finalState: String = "standby"
    @Volatile private var preparingNotification = false
    @Volatile private var preparingTotal = 0
    @Volatile private var preparingLabels: Map<String, String> = emptyMap()

    override fun onCreate() {
        super.onCreate()
        runningInstance = this
        ensureNotificationChannel()
        registerWifiMonitor()
        val engine = FlutterEngineCache.getInstance().get(ENGINE_ID)
        if (engine != null) {
            callbackChannel = MethodChannel(
                engine.dartExecutor.binaryMessenger,
                CALLBACK_CHANNEL
            )
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_PREPARE -> {
                if (runJob?.isCompleted == false) return START_NOT_STICKY
                preparingNotification = true
                preparingTotal = intent.getIntExtra(EXTRA_PREPARE_TOTAL, 0).coerceIn(0, 9999)
                preparingLabels = mapOf(
                    "title" to (intent.getStringExtra(EXTRA_PREPARE_TITLE) ?: "التحقق من بطاقات Wi-Fi"),
                    "running" to (intent.getStringExtra(EXTRA_PREPARE_RUNNING) ?: "جارٍ تجهيز العملية"),
                    "paused" to (intent.getStringExtra(EXTRA_PREPARE_PAUSED) ?: "متوقف مؤقتًا"),
                    "waiting" to (intent.getStringExtra(EXTRA_PREPARE_WAITING) ?: "بانتظار Wi-Fi"),
                    "pauseAction" to (intent.getStringExtra(EXTRA_PREPARE_PAUSE_ACTION) ?: "إيقاف مؤقت"),
                    "resumeAction" to (intent.getStringExtra(EXTRA_PREPARE_RESUME_ACTION) ?: "استئناف"),
                    "cancelAction" to (intent.getStringExtra(EXTRA_PREPARE_CANCEL_ACTION) ?: "إلغاء")
                )
                try {
                    startForeground(NOTIFICATION_ID, buildNotification("starting"))
                } catch (error: Exception) {
                    preparingNotification = false
                    LegacyLog.e(error, "Unable to show the test preparation notification")
                    stopSelf(startId)
                }
            }
            ACTION_ABORT_PREPARATION -> {
                if (preparingNotification && runJob?.isCompleted != false) {
                    preparingNotification = false
                    preparingTotal = 0
                    preparingLabels = emptyMap()
                    try {
                        (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
                            .cancel(NOTIFICATION_ID)
                        stopForeground(STOP_FOREGROUND_REMOVE)
                    } catch (_: Exception) {
                    }
                    stopSelf(startId)
                }
            }
            ACTION_PAUSE -> {
                if (cancelled.get() || aborted.get()) return START_NOT_STICKY
                paused.set(true)
                publish("paused")
                updateNotification("paused")
            }
            ACTION_RESUME -> {
                if (cancelled.get() || aborted.get()) return START_NOT_STICKY
                paused.set(false)
                publish(if (isWifiConnected()) "running" else "waiting_wifi")
                updateNotification(if (isWifiConnected()) "running" else "waiting_wifi")
            }
            ACTION_CANCEL -> {
                paused.set(false)
                val activeRun = runJob
                if (activeRun != null && !activeRun.isCompleted) {
                    cancelled.set(true)
                    LegacyLog.i("Immediate coroutine cancellation requested from the foreground notification.")
                    publish("cancelling")
                    updateNotification("cancelling")
                    activeRun.cancel(
                        kotlinx.coroutines.CancellationException("User requested immediate test cancellation.")
                    )
                } else {
                    // A notification PendingIntent can outlive its service run.
                    // Never leave a stale "cancelling" notification or a service
                    // instance with no coroutine capable of completing cleanup.
                    val terminalStatus = when (finalState) {
                        "completed", "partial", "failed", "cancelled" -> finalState
                        else -> "cancelled"
                    }
                    val message = if (terminalStatus == "cancelled") {
                        "تم إلغاء جلسة الاختبار بعد توقف عامل الخدمة."
                    } else {
                        lastMessage
                    }
                    if (config != null) {
                        publish(terminalStatus, message)
                        updateNotification(terminalStatus)
                        serviceScope.launch {
                            notifyDartState(terminalStatus, message)
                            stopForeground(STOP_FOREGROUND_REMOVE)
                            stopSelf(startId)
                        }
                    } else {
                        val manager = getSystemService(Context.NOTIFICATION_SERVICE)
                            as? NotificationManager
                        manager?.cancel(NOTIFICATION_ID)
                        stopForeground(STOP_FOREGROUND_REMOVE)
                        stopSelf(startId)
                    }
                }
            }
            ACTION_START -> {
                val requestId = intent.getStringExtra(EXTRA_START_REQUEST_ID)
                if (runJob?.isCompleted == false) {
                    discardStartConfigFile(intent, requestId)
                    MainActivity.completeLegacyTestStart(
                        requestId,
                        "توجد عملية اختبار WebView نشطة بالفعل."
                    )
                    return START_NOT_STICKY
                }
                // Match the legacy TestService start boundary: do not accept an
                // operation while the device has no Wi-Fi transport. The same
                // Wi-Fi helper is also used by MainActivity and the Home screen.
                if (!isWifiConnected()) {
                    discardStartConfigFile(intent, requestId)
                    MainActivity.completeLegacyTestStart(
                        requestId,
                        "اتصل بشبكة Wi-Fi قبل بدء عملية الاختبار."
                    )
                    if (preparingNotification) {
                        preparingNotification = false
                        stopForeground(STOP_FOREGROUND_REMOVE)
                    }
                    stopSelf(startId)
                    return START_NOT_STICKY
                }
                if (!preparingNotification) {
                    preparingNotification = true
                    preparingTotal = intent.getIntExtra(EXTRA_PREPARE_TOTAL, 0).coerceIn(0, 9999)
                    try {
                        startForeground(NOTIFICATION_ID, buildNotification("starting"))
                    } catch (error: Exception) {
                        preparingNotification = false
                        LegacyLog.e(error, "Unable to promote the test service before parsing configuration")
                        MainActivity.completeLegacyTestStart(
                            requestId,
                            "تعذر إظهار إشعار بدء الاختبار في Android."
                        )
                        stopSelf(startId)
                        return START_NOT_STICKY
                    }
                }
                val raw = try {
                    val configFileName = intent.getStringExtra(EXTRA_CONFIG_FILE_NAME)
                    if (configFileName != null) {
                        val expectedFileName = "legacy_test_config_$requestId.json"
                        require(configFileName == expectedFileName) {
                            "Invalid WebView session configuration reference."
                        }
                        try {
                            File(cacheDir, configFileName).readText(Charsets.UTF_8)
                        } finally {
                            File(cacheDir, configFileName).delete()
                        }
                    } else {
                        // Retain compatibility for callers that still pass the
                        // complete JSON in the original Intent extra.
                        intent.getStringExtra(EXTRA_CONFIG)
                    }
                } catch (error: Exception) {
                    LegacyLog.e(error, "Unable to read the WebView session configuration file")
                    null
                } ?: run {
                    MainActivity.completeLegacyTestStart(
                        requestId,
                        "وصل طلب تشغيل محرك WebView من دون إعدادات العملية أو تعذر قراءة ملفها."
                    )
                    preparingNotification = false
                    stopForeground(STOP_FOREGROUND_REMOVE)
                    stopSelf(startId)
                    return START_NOT_STICKY
                }
                val parsed = try {
                    parseConfig(raw)
                } catch (error: Exception) {
                    LegacyLog.e(error, "Invalid legacy test session configuration")
                    MainActivity.completeLegacyTestStart(
                        requestId,
                        "رفض محرك WebView إعدادات الجلسة. تحقق من ملف الراوتر ودفعة البطاقات ثم أعد المحاولة."
                    )
                    preparingNotification = false
                    stopForeground(STOP_FOREGROUND_REMOVE)
                    stopSelf(startId)
                    return START_NOT_STICKY
                }
                config = parsed
                preparingNotification = false
                preparingTotal = 0
                preparingLabels = emptyMap()
                applyStrategyPreferences(parsed)
                cancelled.set(false)
                paused.set(false)
                aborted.set(false)
                processed.set(0)
                successes.set(0)
                failures.set(0)
                technical.set(0)
                currentLabel = null
                currentCardCode = null
                lastMessage = null
                finalState = "running"
                screenshotFrameSequence.set(0L)
                latestScreenshotBytes = null
                latestScreenshotCapturedAtMs = 0L
                currentPreviewWebView = null
                try {
                    startForeground(NOTIFICATION_ID, buildNotification("running"))
                } catch (error: Exception) {
                    LegacyLog.e(error, "Unable to promote the legacy test service to foreground")
                    MainActivity.completeLegacyTestStart(
                        requestId,
                        "تعذر تشغيل خدمة الاختبار في Android. تحقق من صلاحية الإشعارات ثم أعد المحاولة."
                    )
                    preparingNotification = false
                    stopForeground(STOP_FOREGROUND_REMOVE)
                    stopSelf(startId)
                    return START_NOT_STICKY
                }
                acquireOperationLocks()
                publish("running")
                runJob = serviceScope.launch {
                    runSession(parsed)
                }
                MainActivity.completeLegacyTestStart(requestId)
            }
        }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onTaskRemoved(rootIntent: Intent?) {
        if (runJob?.isCompleted == false) {
            LegacyLog.i(
                "The app task was removed from Recents; the foreground WebView session remains active."
            )
            updateNotification(finalState)
        }
        super.onTaskRemoved(rootIntent)
    }

    private fun discardStartConfigFile(intent: Intent, requestId: String?) {
        val fileName = intent.getStringExtra(EXTRA_CONFIG_FILE_NAME) ?: return
        if (requestId != null && fileName == "legacy_test_config_$requestId.json") {
            File(cacheDir, fileName).delete()
        }
    }

    private fun applyStrategyPreferences(session: SessionConfig) {
        val saved = getSharedPreferences("wifi_card_legacy_engine", Context.MODE_PRIVATE)
            .edit()
            .putString("page_load_delay", session.pageLoadDelayMs.toString())
            .putString("card_test_delay", session.cardTestDelayMs.toString())
            .putBoolean("page_load_wait_for_result", session.pageLoadWaitForResult)
            .putBoolean("card_result_wait_for_result", session.cardResultWaitForResult)
            .commit()
        if (!saved) {
            LegacyLog.w("Could not synchronize active session timing options with the portal strategies.")
        }
    }

    private fun parseConfig(raw: String): SessionConfig {
        val root = JSONObject(raw)
        val source = root.getJSONObject("router")
        val protocol = source.optString("protocol", "http").ifBlank { "http" }
        val router = LegacyRouterProfile(
            id = 0L,
            name = source.optString("name", "Router"),
            ip = source.optString("host", source.optString("ip", "")),
            protocol = protocol,
            username = source.optString("username", "admin"),
            password = source.optString("password", ""),
            passwordEnabled = source.optBoolean("passwordEnabled", false),
            strategyId = source.optString("strategyId", "generic"),
            loginPath = source.optString("loginPath", "/login"),
            usernameSelector = source.optString("usernameSelector", "input[name=username]"),
            passwordSelector = source.optString("passwordSelector", "input[name=password]"),
            submitSelector = source.optString("submitSelector", "input[type=submit]"),
            logoutSelector = source.optString("logoutSelector", "a[href*=logout]"),
            successIndicator = source.optString("successIndicator", "logout"),
            failureIndicator = source.optString("failureIndicator", "error"),
            customJs = if (source.isNull("customJs")) null else source.optString("customJs"),
            md5Salt = source.optString("md5Salt", ""),
            authType = source.optString("authType", "FORM"),
            isActive = source.optBoolean("isActive", true),
            isDefault = source.optBoolean("isDefault", false)
        )
        require(router.name.isNotBlank() && router.ip.isNotBlank()) {
            "A named router profile and host are required."
        }
        require(router.isActive) { "The selected router profile is inactive." }

        val batchId = root.optString("batchId", "").trim()
        val requestedCount = root.optInt("requestedCount", 0)
        require(batchId.isNotBlank() && requestedCount in 1..9999) {
            "The session requires a valid incremental batch and a count from 1 to 9999."
        }
        val labelsObject = root.optJSONObject("labels") ?: JSONObject()
        val labels = mapOf(
            "title" to labelsObject.optString("title", "WiFi Card"),
            "running" to labelsObject.optString("running", "Testing"),
            "paused" to labelsObject.optString("paused", "Paused"),
            "waiting" to labelsObject.optString("waiting", "Waiting for Wi-Fi"),
            "cancelling" to labelsObject.optString("cancelling", "Stopping"),
            "completed" to labelsObject.optString("completed", "Completed"),
            "pauseAction" to labelsObject.optString("pauseAction", "Pause"),
            "resumeAction" to labelsObject.optString("resumeAction", "Resume"),
            "cancelAction" to labelsObject.optString("cancelAction", "Cancel")
        )
        return SessionConfig(
            sessionId = root.getString("sessionId"),
            batchId = batchId,
            requestedCount = requestedCount,
            router = router,
            preloadEnabled = root.optBoolean("preloadEnabled", false),
            requestedWorkers = root.optInt("workerCount", 1).coerceIn(1, 3),
            interCardDelayMs = root.optLong("interCardDelayMs", 500L).coerceAtLeast(0L),
            pageLoadDelayMs = root.optLong("pageLoadDelayMs", 2000L).coerceIn(1000L, 10000L),
            cardTestDelayMs = root.optLong("cardTestDelayMs", 3000L).coerceIn(2000L, 15000L),
            pageLoadWaitForResult = root.optBoolean("pageLoadWaitForResult", true),
            cardResultWaitForResult = root.optBoolean("cardResultWaitForResult", true),
            screenshotDelayMs = root.optLong("screenshotDelayMs", 500L).coerceIn(250L, 5000L),
            vibrateOnSuccess = root.optBoolean("vibrateOnSuccess", true),
            soundOnSuccess = root.optBoolean("soundOnSuccess", true),
            labels = labels
        )
    }

    private suspend fun runSession(session: SessionConfig) {
        getSharedPreferences("wifi_card_legacy_engine", MODE_PRIVATE).edit()
            .putLong("page_load_delay", session.pageLoadDelayMs)
            .putLong("card_test_delay", session.cardTestDelayMs)
            .putBoolean("page_load_wait_for_result", session.pageLoadWaitForResult)
            .putBoolean("card_result_wait_for_result", session.cardResultWaitForResult)
            .putLong("screenshot_delay", session.screenshotDelayMs)
            .apply()
        val strategy = RouterStrategyFactory.getStrategy(session.router)
        var finalStatus = "failed"
        var errorMessage: String? = null
        try {
            notifyDartState("running", null)
            if (!awaitRunnable()) {
                finalStatus = "cancelled"
                return
            }

            // Preserve the original preloading feature: the selected number is
            // the number of ADDITIONAL WebViews, alongside the primary WebView.
            // Low-memory devices and the Motasem portal retain their safe
            // single-WebView limit.
            val additionalPages = if (session.preloadEnabled) {
                session.requestedWorkers.coerceIn(1, 3)
            } else {
                0
            }
            val requestedPoolSize = 1 + additionalPages
            val lowRam = (getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager)
                ?.isLowRamDevice == true
            val devicePoolLimit = if (lowRam) 1 else 4
            val boundedPoolSize = requestedPoolSize.coerceAtMost(devicePoolLimit)
            val poolSize = if (strategy === MotasemTestStrategy) 1 else boundedPoolSize
            if (poolSize < requestedPoolSize) {
                LegacyLog.w(
                    "Requested $requestedPoolSize WebViews, but the safe pool for this device/router is $poolSize."
                )
            }

            val primary = createWebView(session.router)
            webViews.add(primary)
            currentPreviewWebView = primary
            startScreenshotPump()
            if (!navigateAndWaitWithWifiRecovery(primary, session.router.getFullLoginUrl(), 15000L)) {
                throw IllegalStateException("تعذر تحميل صفحة دخول الراوتر الأولية")
            }
            if (!preflightWithWifiRecovery(primary, session.router, strategy)) {
                throw IllegalStateException("تعذر تأكيد تسجيل الخروج وجاهزية صفحة الدخول قبل بدء الاختبار")
            }

            // Match the original preloading behavior: create and prepare every
            // additional WebView before assigning one card to each live page.
            if (poolSize > 1) {
                for (index in 1 until poolSize) {
                    if (cancelled.get() || aborted.get()) break
                    if (!awaitRunnable()) break
                    val webView = createWebView(session.router)
                    webViews.add(webView)
                    val loaded = navigateAndWaitWithWifiRecovery(
                        webView,
                        session.router.getFullLoginUrl(),
                        15000L
                    )
                    val ready = loaded &&
                        ensureFreshLoginPageWithWifiRecovery(webView, session.router, strategy)
                    if (!ready) {
                        destroyWebView(webView)
                        webViews.remove(webView)
                        throw IllegalStateException(
                            "تعذر تجهيز صفحة WebView الإضافية رقم $index؛ أوقفت الجلسة قبل توزيع البطاقات عليها."
                        )
                    }
                }
            }
            if (webViews.isEmpty()) {
                throw IllegalStateException("لم يتم تجهيز أي نافذة WebView صالحة.")
            }

            publish("running")
            // Each WebView owns an independent worker. Card allocation is
            // serialized only for the short generate-and-persist callback, so
            // workers never wait for another WebView to finish its card.
            val cardGenerationMutex = Mutex()
            var nextCardIndex = 0

            coroutineScope {
                val workers = webViews.mapIndexed { workerId, webView ->
                    launch {
                        while (!cancelled.get() && !aborted.get()) {
                            if (!awaitRunnable()) break

                            val task = try {
                                cardGenerationMutex.lock()
                                try {
                                    if (nextCardIndex >= session.requestedCount) {
                                        null
                                    } else {
                                        val expectedIndex = nextCardIndex
                                        val generated = requestNextCard(session, expectedIndex)
                                        when {
                                            generated == null -> {
                                                if (!cancelled.get() && !aborted.get()) {
                                                    val message =
                                                        "لم يُرجع مولّد البطاقات البطاقة رقم ${expectedIndex + 1}."
                                                    errorMessage = message
                                                    abortSession(message)
                                                }
                                                null
                                            }
                                            generated.index != expectedIndex -> {
                                                val message =
                                                    "أعاد مولّد البطاقات ترتيباً غير متوقع؛ أوقفت الجلسة لحماية النتائج."
                                                errorMessage = message
                                                abortSession(message)
                                                null
                                            }
                                            else -> {
                                                // Advance only after Flutter confirms that
                                                // this exact encrypted draft was persisted.
                                                nextCardIndex++
                                                generated
                                            }
                                        }
                                    }
                                } finally {
                                    cardGenerationMutex.unlock()
                                }
                            } catch (error: Exception) {
                                if (error is kotlinx.coroutines.CancellationException &&
                                    !currentCoroutineContext().isActive
                                ) {
                                    throw error
                                }
                                val message =
                                    "تعذر إنشاء البطاقة التالية وحفظها قبل الاختبار: " +
                                        (error.message ?: error.javaClass.simpleName)
                                errorMessage = message
                                abortSession(message)
                                null
                            }

                            if (task == null) break
                            if (!awaitRunnable()) break

                            LegacyLog.d(
                                "WebView worker $workerId received card ${task.index + 1}; " +
                                    "other WebView workers continue independently."
                            )
                            processCard(task, workerId, webView, session, strategy)
                        }
                    }
                }
                workers.joinAll()
            }

            // A worker may stop only after cancellation, an abort, or exhausting
            // the shared card sequence. Never report a clean finish with a gap.
            if (!cancelled.get() && !aborted.get() &&
                processed.get() != session.requestedCount
            ) {
                val message =
                    "انتهت عمال WebView قبل حفظ نتائج جميع البطاقات المطلوبة؛ أوقفت الجلسة لحماية ترتيب النتائج."
                errorMessage = message
                abortSession(message)
            }

            finalStatus = when {
                aborted.get() -> "failed"
                cancelled.get() -> "cancelled"
                processed.get() == session.requestedCount -> "completed"
                processed.get() > 0 -> "partial"
                else -> "failed"
            }
            if (finalStatus == "failed" && errorMessage == null) {
                errorMessage = lastMessage ?: "تعذر استكمال حاجز جاهزية صفحة الراوتر."
            }
        } catch (error: Exception) {
            if (error is kotlinx.coroutines.CancellationException) {
                finalStatus = if (cancelled.get()) "cancelled" else "failed"
                errorMessage = if (cancelled.get()) {
                    "تم إيقاف الاختبار عند نقطة آمنة؛ لم تُعاد البطاقة الجاري تنفيذها."
                } else {
                    "انقطع تنفيذ خدمة الاختبار."
                }
            } else {
                errorMessage = error.message ?: "تعذر تشغيل محرك الاختبار."
                finalStatus = if (cancelled.get()) "cancelled" else "failed"
                LegacyLog.e(error, "Legacy test session stopped")
            }
        } finally {
            withContext(NonCancellable) {
                screenshotJob?.cancel()
                screenshotJob = null
                finalState = finalStatus
                val label = when (finalStatus) {
                    "completed" -> "completed"
                    "cancelled" -> "cancelled"
                    "partial" -> "partial"
                    else -> "failed"
                }
                publish(label, errorMessage)
                updateNotification(label)
                // Stop browser work and release radio/CPU locks before waiting
                // for the optional Flutter database acknowledgement.
                releaseWebViews()
                releaseOperationLocks()
                notifyDartState(finalStatus, errorMessage)
                delay(900L)
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            }
        }
    }

    private suspend fun processCard(
        task: CardTask,
        workerId: Int,
        webView: WebView,
        session: SessionConfig,
        strategy: RouterTestStrategy
    ) {
        var attempt = 0
        while (!cancelled.get() && !aborted.get()) {
            if (!awaitRunnable()) return
            if (!awaitBarrierRelease()) return
            var lifecycleState = CardLifecycleState.QUEUED
            lifecycleState = CardLifecycleState.NAVIGATING

            val readinessGeneration = wifiLossGeneration.get()
            val pageReady = ensureFreshLoginPageWithWifiRecovery(webView, session.router, strategy)
            if (!pageReady) {
                if (wifiLossGeneration.get() != readinessGeneration || !isWifiConnected()) {
                    publish("waiting_wifi", "انقطع Wi-Fi أثناء تجهيز صفحة الدخول؛ ستبقى البطاقة الحالية لإعادة المحاولة.")
                    if (!awaitRunnable()) return
                    attempt++
                    if (attempt > 20) {
                        abortSession("تجاوزت استعادة صفحة الدخول حد المحاولات الآمن.")
                        return
                    }
                    continue
                }

                // The current card has not reached the portal form yet. This is
                // not a card test result and must never be counted or persisted as
                // a completed attempt. Stop with this exact card still pending.
                LegacyLog.w("Card ${task.index + 1} was not injected because the login page was not ready; preserving it as pending.")
                abortSession("تعذر تأكيد جاهزية صفحة الدخول؛ البطاقة الحالية لم تُحقن ولم تُسجل كمجرّبة، وتوقفت الجلسة عندها.")
                return
            }

            lifecycleState = CardLifecycleState.LOGIN_PAGE_READY
            val successGenerationAtStart = successBarrierGeneration.get()
            val wifiGenerationAtStart = wifiLossGeneration.get()
            val startedAt = SystemClock.elapsedRealtime()
            // The legacy TestService cleared each WebView's captured alert
            // before beginning a new card attempt so a delayed dialog from the
            // preceding card could not influence this card's result classification.
            capturedAlerts.remove(webView)
            currentPreviewWebView = webView
            currentLabel = "Card " + (task.index + 1) + " / " + session.requestedCount
            currentCardCode = task.code
            publish("running")
            updateNotification("running")

            lifecycleState = CardLifecycleState.SUBMITTING
            lifecycleState = CardLifecycleState.WAITING_RESULT
            val successClaimedByThisAttempt = AtomicBoolean(false)
            var outcome = try {
                strategy.testCardWithDetails(
                    card = task.code,
                    router = session.router,
                    webView = webView,
                    evaluateJsSafely = { script -> evaluateJsSafely(webView, script) },
                    pauseCondition = {
                        if (!awaitRunnable()) throw kotlinx.coroutines.CancellationException("Legacy test cancelled")
                    },
                    isPreloaded = workerId > 0,
                    onRequiresGlobalRelogin = {
                        if (!performGlobalRelogin(webView, session.router, strategy)) {
                            abortSession("تعذر استعادة جلسة الراوتر وإعادة تهيئة نوافذ الاختبار.")
                        }
                    },
                    isBlockedBySuccess = { successBarrier.get() },
                    capturedAlert = { capturedAlerts.remove(webView) ?: "" },
                    onCardSuccessDetected = {
                        if (successBarrier.compareAndSet(false, true)) {
                            successClaimedByThisAttempt.set(true)
                            successBarrierGeneration.incrementAndGet()
                            LegacyLog.d("A WebView confirmed success; pausing other workers for result persistence and portal reset.")
                        }
                    }
                )
            } catch (error: kotlinx.coroutines.CancellationException) {
                // Cancellation has three distinct meanings in the old engine:
                // a real job/user cancellation, a WebView timeout, or an interrupted
                // Wi-Fi attempt. Only a real job cancellation may terminate this worker.
                currentCoroutineContext().ensureActive()
                when {
                    wifiLossGeneration.get() != wifiGenerationAtStart || !isWifiConnected() ->
                        CardTestOutcome.networkError(
                            message = "انقطع اتصال Wi-Fi أثناء اختبار البطاقة؛ ستتم إعادة المحاولة",
                            durationMs = 0L
                        )
                    error is TimeoutCancellationException ->
                        CardTestOutcome.timeout(
                            message = "انتهت مهلة الاستجابة أثناء اختبار البطاقة؛ لم يتم تخطي البطاقة",
                            durationMs = 0L
                        )
                    else -> throw error
                }
            } catch (error: Exception) {
                CardTestOutcome.engineError(
                    message = "خطأ في محرك صفحة الراوتر: " + (error.message ?: "unknown"),
                    durationMs = SystemClock.elapsedRealtime() - startedAt
                )
            }

            if (aborted.get()) return
            outcome = outcome.copy(durationMs = SystemClock.elapsedRealtime() - startedAt)
            if (successClaimedByThisAttempt.get() && !outcome.isSuccess) {
                successBarrier.set(false)
                abortSession("رصدت صفحة WebView إشارة نجاح لكن تعذر تثبيت نتيجة نجاح مؤكدة؛ أوقفت الجلسة لمنع متابعة العمال بنتيجة غير موثوقة.")
                return
            }
            val successWasCommittedDuringAttempt =
                successBarrierGeneration.get() != successGenerationAtStart
            if (successWasCommittedDuringAttempt && !outcome.isSuccess) {
                if (!awaitBarrierRelease()) return
                if (!ensureFreshLoginPageWithWifiRecovery(webView, session.router, strategy)) {
                    abortSession("تعذر استعادة صفحة الدخول بعد مقاطعة البطاقة بسبب نجاح عامل آخر.")
                    return
                }
                attempt++
                if (attempt > 20) {
                    abortSession("تجاوزت إعادة محاولة البطاقة بعد حاجز النجاح الحد الآمن.")
                    return
                }
                continue
            }
            val wifiWasInterrupted = wifiLossGeneration.get() != wifiGenerationAtStart ||
                !isWifiConnected()

            // A non-success outcome is provisional when Wi-Fi changed during the attempt.
            // First inspect whether the router accepted the credential before the link dropped.
            if (!outcome.isSuccess && wifiWasInterrupted) {
                publish("waiting_wifi", "انقطع Wi-Fi أثناء الاختبار؛ يجري فحص حالة الراوتر قبل إعادة البطاقة.")
                if (!awaitRunnable()) return

                val recoveredState = strategy.detectPreflightState(session.router, webView) { script ->
                    evaluateJsSafely(webView, script)
                }
                if (recoveredState == PreflightSessionState.ACTIVE_SESSION) {
                    outcome = CardTestOutcome.success(
                        message = "تم تأكيد جلسة الراوتر بعد عودة Wi-Fi؛ اعتُمدت البطاقة الحالية نجاحاً مستعاداً.",
                        durationMs = outcome.durationMs,
                        successReason = "RECONCILED_ACTIVE_SESSION_AFTER_WIFI_RECOVERY"
                    )
                } else {
                    if (!ensureFreshLoginPageWithWifiRecovery(webView, session.router, strategy)) {
                        abortSession("تعذر استعادة صفحة الدخول بعد فحص حالة الراوتر عند عودة Wi-Fi.")
                        return
                    }
                    lifecycleState = CardLifecycleState.RETRY_CURRENT_CARD
                    attempt++
                    if (attempt > 20) {
                        lifecycleState = CardLifecycleState.FAILED_BARRIER
                        abortSession("تجاوزت إعادة محاولة البطاقة الحالية الحد الآمن بعد انقطاع Wi-Fi.")
                        return
                    }
                    continue
                }
            }

            // A timeout, network error, or engine error is never an authoritative
            // card result, regardless of the user's selected wait mode. In timed
            // mode this means stopping at the current card when its configured
            // observation window expires; do not persist it as tested, increment
            // progress, or let the worker request the next card.
            if (outcome.category in setOf(
                    ResultCategory.TIMEOUT,
                    ResultCategory.NETWORK_ERROR,
                    ResultCategory.ENGINE_ERROR
                )
            ) {
                LegacyLog.w("Card ${task.index + 1} has no confirmed terminal portal result; it remains pending.")
                abortSession(
                    "لم تظهر نتيجة نهائية مؤكدة للبطاقة الحالية؛ بقيت غير محسومة ولم تُحتسب كمجرّبة. توقفت الجلسة عندها دون الانتقال للبطاقة التالية."
                )
                return
            }

            // A success claims the shared portal lifecycle barrier atomically. Other workers
            // that were interrupted by this success must retry their SAME card, not record
            // the strategy's interruption response as a card failure.
            var ownsSuccessBarrier = successClaimedByThisAttempt.get()
            if (outcome.isSuccess) {
                if (!ownsSuccessBarrier) {
                    ownsSuccessBarrier = successBarrier.compareAndSet(false, true)
                    if (ownsSuccessBarrier) successBarrierGeneration.incrementAndGet()
                }
                if (!ownsSuccessBarrier) {
                    if (!awaitBarrierRelease()) return
                    if (!ensureFreshLoginPageWithWifiRecovery(webView, session.router, strategy)) {
                        abortSession("تعذر استعادة صفحة الدخول بعد مقاطعة البطاقة بواسطة نجاح عامل آخر.")
                        return
                    }
                    attempt++
                    if (attempt > 20) {
                        abortSession("تجاوزت إعادة محاولة البطاقة بعد مقاطعة نجاح عامل آخر الحد الآمن.")
                        return
                    }
                    continue
                }
            } else if (successBarrier.get() ||
                globalRelogging.get() ||
                outcome.message.contains("مقاطعة بنجاح")
            ) {
                if (!awaitBarrierRelease()) return
                if (!ensureFreshLoginPageWithWifiRecovery(webView, session.router, strategy)) {
                    abortSession("تعذر استعادة صفحة الدخول بعد مقاطعة البطاقة بسبب نجاح بطاقة أخرى.")
                    return
                }
                attempt++
                if (attempt > 20) {
                    abortSession("تجاوزت إعادة محاولة البطاقة المقاطعة الحد الآمن.")
                    return
                }
                continue
            }

            lifecycleState = when (outcome.category) {
                ResultCategory.SUCCESS -> CardLifecycleState.SUCCESS
                ResultCategory.FAILURE -> CardLifecycleState.FAILURE
                ResultCategory.TIMEOUT -> CardLifecycleState.TIMEOUT
                ResultCategory.NETWORK_ERROR -> CardLifecycleState.NETWORK_ERROR
                ResultCategory.ENGINE_ERROR -> CardLifecycleState.ENGINE_ERROR
            }
            if (!persistResult(task, outcome, session)) {
                if (ownsSuccessBarrier) successBarrier.set(false)
                abortSession("تعذر حفظ نتيجة البطاقة في قاعدة البيانات؛ أوقفت الجلسة قبل الانتقال إلى البطاقة التالية.")
                return
            }

            // Progress and counters move only after the per-card SQLite result was acknowledged.
            processed.incrementAndGet()
            when (outcome.category) {
                ResultCategory.SUCCESS -> successes.incrementAndGet()
                ResultCategory.FAILURE -> failures.incrementAndGet()
                ResultCategory.TIMEOUT,
                ResultCategory.NETWORK_ERROR,
                ResultCategory.ENGINE_ERROR -> technical.incrementAndGet()
            }
            publish("running")
            updateNotification("running")
            if (outcome.isSuccess) playSuccessFeedback(session)

            if (outcome.isSuccess && !outcome.isTwoDevicesSuccess) {
                // Keep other workers blocked until logout and a fresh login page are verified.
                lifecycleState = CardLifecycleState.LOGOUT_REQUESTED
                if (!performLogoutAndWaitWithWifiRecovery(webView, session.router, strategy)) {
                    aborted.set(true)
                    lastMessage = "تم حفظ النجاح، لكن تعذر تأكيد تسجيل الخروج وإعادة صفحة الدخول."
                    publish("failed", lastMessage)
                    lifecycleState = CardLifecycleState.FAILED_BARRIER
                    successBarrier.set(false)
                    return
                }
                lifecycleState = CardLifecycleState.LOGOUT_CONFIRMED
            }

            lifecycleState = CardLifecycleState.RESETTING
            if (!ensureFreshLoginPageWithWifiRecovery(webView, session.router, strategy)) {
                aborted.set(true)
                lastMessage = "تعذر تأكيد صفحة دخول جديدة بعد البطاقة؛ لم يتم تشغيل البطاقة التالية."
                publish("failed", lastMessage)
                lifecycleState = CardLifecycleState.FAILED_BARRIER
                successBarrier.set(false)
                return
            }

            lifecycleState = CardLifecycleState.READY_FOR_NEXT
            if (lifecycleState != CardLifecycleState.READY_FOR_NEXT) {
                abortSession("فشل حاجز جاهزية البطاقة؛ لم يتم استهلاك البطاقة التالية.")
                successBarrier.set(false)
                return
            }
            if (ownsSuccessBarrier) successBarrier.set(false)
            if (session.interCardDelayMs > 0L) delay(session.interCardDelayMs)
            break
        }
    }

    private suspend fun awaitBarrierRelease(): Boolean {
        while (!cancelled.get() && !aborted.get() &&
            (successBarrier.get() || globalRelogging.get())
        ) {
            delay(200L)
        }
        return !cancelled.get() && !aborted.get()
    }

    private fun abortSession(message: String) {
        aborted.set(true)
        lastMessage = message
        publish("failed", message)
        updateNotification("failed")
    }

    private suspend fun performGlobalRelogin(
        triggerWebView: WebView,
        router: LegacyRouterProfile,
        strategy: RouterTestStrategy
    ): Boolean {
        if (!globalRelogging.compareAndSet(false, true)) {
            while (globalRelogging.get() && !cancelled.get() && !aborted.get()) {
                delay(200L)
            }
            return !cancelled.get() && !aborted.get()
        }

        successBarrier.set(true)
        var ready = false
        try {
            if (strategy === MotasemTestStrategy) {
                // Motasem's session/status page has a portal-specific logout transition.
                ready = preflightWithWifiRecovery(triggerWebView, router, strategy)
            } else {
                val dispatched = strategy.executePortalLogout(router, triggerWebView) { script ->
                    evaluateJsSafely(triggerWebView, script)
                }
                if (!dispatched) {
                    // The legacy implementation attempted logout, waited for the portal
                    // transition, and then rebuilt each worker's login page even when the
                    // strategy could not positively report the dispatch.
                    LegacyLog.w("Portal-specific global logout dispatch was not confirmed; rebuilding every worker login page.")
                }
                delay(2000L)
                val views = webViews.toList()
                for (view in views) {
                    if (!awaitRunnable()) return false
                    if (!navigateAndWaitWithWifiRecovery(view, router.getFullLoginUrl(), 15000L)) return false
                }
                for (view in views) {
                    if (!awaitRunnable()) return false
                    if (!ensureFreshLoginPageWithWifiRecovery(view, router, strategy)) return false
                }
                delay(500L)
                ready = true
            }
            return ready
        } finally {
            successBarrier.set(false)
            globalRelogging.set(false)
        }
    }

    private suspend fun requestNextCard(
        session: SessionConfig,
        index: Int
    ): CardTask? {
        val channel = callbackChannel
            ?: throw IllegalStateException("Flutter card generator callback is unavailable.")
        return withTimeout(30_000L) {
            suspendCancellableCoroutine { continuation ->
                try {
                    channel.invokeMethod(
                        "nextCard",
                        mapOf(
                            "sessionId" to session.sessionId,
                            "batchId" to session.batchId,
                            "index" to index
                        ),
                        object : MethodChannel.Result {
                            override fun success(result: Any?) {
                                if (!continuation.isActive) return
                                if (result == null) {
                                    continuation.resume(null)
                                    return
                                }
                                val values = result as? Map<*, *>
                                val cardIndex = (values?.get("index") as? Number)?.toInt()
                                val draftId = values?.get("draftId") as? String
                                val code = values?.get("code") as? String
                                if (cardIndex == null || draftId.isNullOrBlank() || code.isNullOrBlank()) {
                                    continuation.resumeWithException(
                                        IllegalStateException("Flutter returned an incomplete card draft.")
                                    )
                                } else {
                                    continuation.resume(CardTask(cardIndex, draftId, code))
                                }
                            }

                            override fun error(code: String, message: String?, details: Any?) {
                                if (continuation.isActive) {
                                    continuation.resumeWithException(
                                        IllegalStateException(message ?: code)
                                    )
                                }
                            }

                            override fun notImplemented() {
                                if (continuation.isActive) {
                                    continuation.resumeWithException(
                                        IllegalStateException("The incremental card generator is not implemented.")
                                    )
                                }
                            }
                        }
                    )
                } catch (error: Exception) {
                    if (continuation.isActive) continuation.resumeWithException(error)
                }
            }
        }
    }

    private suspend fun persistResult(
        task: CardTask,
        outcome: CardTestOutcome,
        session: SessionConfig
    ): Boolean {
        val channel = callbackChannel ?: return false
        return try {
            withTimeout(30000L) {
                suspendCancellableCoroutine { continuation ->
                    channel.invokeMethod(
                        "recordResult",
                        mapOf(
                            "sessionId" to session.sessionId,
                            "draftId" to task.draftId,
                            "index" to task.index,
                            "state" to outcome.state,
                            "category" to outcome.category.name,
                            "subReason" to outcome.subReason.code,
                            "message" to outcome.message,
                            "durationMs" to outcome.durationMs,
                            "isSuccess" to outcome.isSuccess,
                            "isTwoDevicesSuccess" to outcome.isTwoDevicesSuccess,
                            "successReason" to outcome.successReason
                        ),
                        object : MethodChannel.Result {
                            override fun success(result: Any?) {
                                if (continuation.isActive) continuation.resume(result == true)
                            }
                            override fun error(code: String, message: String?, details: Any?) {
                                if (continuation.isActive) continuation.resume(false)
                            }
                            override fun notImplemented() {
                                if (continuation.isActive) continuation.resume(false)
                            }
                        }
                    )
                }
            }
        } catch (_: Exception) {
            false
        }
    }

    private suspend fun notifyDartState(state: String, message: String?) {
        val channel = callbackChannel ?: return
        try {
            withTimeout(10000L) {
                suspendCancellableCoroutine<Unit> { continuation ->
                    channel.invokeMethod(
                        "updateState",
                        mapOf(
                            "sessionId" to (config?.sessionId ?: ""),
                            "state" to state,
                            "message" to (message ?: "")
                        ),
                        object : MethodChannel.Result {
                            override fun success(result: Any?) { if (continuation.isActive) continuation.resume(Unit) }
                            override fun error(code: String, message: String?, details: Any?) { if (continuation.isActive) continuation.resume(Unit) }
                            override fun notImplemented() { if (continuation.isActive) continuation.resume(Unit) }
                        }
                    )
                }
            }
        } catch (_: Exception) {
            LegacyLog.w("Unable to persist the latest test-session state.")
        }
    }

    private suspend fun preflightWithWifiRecovery(
        webView: WebView,
        router: LegacyRouterProfile,
        strategy: RouterTestStrategy
    ): Boolean {
        while (!cancelled.get() && !aborted.get()) {
            val generationBefore = wifiLossGeneration.get()
            val wasDisconnected = !isWifiConnected()
            if (!awaitRunnable()) return false
            if (preflight(webView, router, strategy)) return true
            val interrupted = wasDisconnected ||
                wifiLossGeneration.get() != generationBefore || !isWifiConnected()
            if (!interrupted && config?.pageLoadWaitForResult == true) {
                publish("running", "ينتظر المحرك تأكيد جاهزية صفحة الراوتر قبل بدء البطاقات.")
                if (!awaitRunnable()) return false
                delay(500L)
                continue
            }
            if (!interrupted) return false
            publish("waiting_wifi", "انقطع Wi-Fi أثناء التحقق الأولي؛ ستُستأنف تهيئة البوابة قبل بدء البطاقات.")
            if (!awaitRunnable()) return false
            delay(500L)
        }
        return false
    }

    private suspend fun preflight(
        webView: WebView,
        router: LegacyRouterProfile,
        strategy: RouterTestStrategy
    ): Boolean {
        var lastState = PreflightSessionState.UNKNOWN_PAGE
        var attempt = 0
        while (config?.pageLoadWaitForResult == true || attempt < 3) {
            attempt++
            if (!awaitRunnable()) return false
            if (webView.url.isNullOrBlank() || webView.url == "about:blank") {
                if (!navigateAndWaitWithWifiRecovery(webView, router.getFullLoginUrl(), 15000L)) {
                    lastState = PreflightSessionState.NETWORK_ERROR
                    delay(450L)
                    continue
                }
            }
            lastState = strategy.detectPreflightState(router, webView) { script ->
                evaluateJsSafely(webView, script)
            }
            when (lastState) {
                PreflightSessionState.LOGIN_PAGE_READY -> return true
                PreflightSessionState.ACTIVE_SESSION -> {
                    if (!performLogoutAndWaitWithWifiRecovery(webView, router, strategy)) {
                        delay(500L)
                        continue
                    }
                    return true
                }
                PreflightSessionState.LOGOUT_IN_PROGRESS -> {
                    if (strategy === MotasemTestStrategy &&
                        advanceMotasemLogoutLanding(webView, router, strategy)
                    ) return true
                    delay(400L)
                }
                PreflightSessionState.REDIRECTING -> {
                    val redirectStart = SystemClock.elapsedRealtime()
                    while (config?.pageLoadWaitForResult == true ||
                        SystemClock.elapsedRealtime() - redirectStart < 7000L
                    ) {
                        if (!awaitRunnable()) return false
                        delay(300L)
                        lastState = strategy.detectPreflightState(router, webView) { script ->
                            evaluateJsSafely(webView, script)
                        }
                        if (lastState != PreflightSessionState.REDIRECTING) break
                    }
                    if (lastState == PreflightSessionState.LOGIN_PAGE_READY) return true
                    if (lastState == PreflightSessionState.ACTIVE_SESSION &&
                        performLogoutAndWaitWithWifiRecovery(webView, router, strategy)
                    ) return true
                }
                PreflightSessionState.NETWORK_ERROR -> {
                    if (!awaitRunnable()) return false
                    navigateAndWaitWithWifiRecovery(webView, router.getFullLoginUrl(), 15000L)
                    delay(500L)
                }
                PreflightSessionState.UNKNOWN_PAGE -> {
                    // Do not overwrite a loaded Motasem status/redirect page: it can be
                    // the evidence required to complete its portal-specific logout flow.
                    if (strategy === MotasemTestStrategy && !webView.url.isNullOrBlank()) {
                        delay(400L)
                    } else {
                        navigateAndWaitWithWifiRecovery(webView, router.getFullLoginUrl(), 15000L)
                        delay(400L)
                    }
                }
            }
        }
        LegacyLog.w("Router preflight did not reach a confirmed login page. state=" + lastState.name)
        return false
    }

    private suspend fun performLogoutAndWaitWithWifiRecovery(
        webView: WebView,
        router: LegacyRouterProfile,
        strategy: RouterTestStrategy
    ): Boolean {
        while (!cancelled.get() && !aborted.get()) {
            val generationBefore = wifiLossGeneration.get()
            val wasDisconnected = !isWifiConnected()
            if (!awaitRunnable()) return false
            // A Wi-Fi interruption may have completed logout on the router even
            // though the original WebView callback was lost. Reconcile portal state
            // before dispatching a second logout request.
            val currentState = strategy.detectPreflightState(router, webView) { script ->
                evaluateJsSafely(webView, script)
            }
            if (currentState == PreflightSessionState.LOGIN_PAGE_READY) return true
            if (currentState == PreflightSessionState.LOGOUT_IN_PROGRESS &&
                strategy === MotasemTestStrategy &&
                advanceMotasemLogoutLanding(webView, router, strategy)
            ) return true
            if (performLogoutAndWait(webView, router, strategy)) return true
            val interrupted = wasDisconnected ||
                wifiLossGeneration.get() != generationBefore || !isWifiConnected()
            if (!interrupted && config?.pageLoadWaitForResult == true) {
                publish("running", "ينتظر المحرك تأكيد تسجيل الخروج وإعادة صفحة الدخول.")
                if (!awaitRunnable()) return false
                delay(400L)
                continue
            }
            if (!interrupted) return false
            publish("waiting_wifi", "انقطع Wi-Fi أثناء تسجيل الخروج؛ ستُستأنف خطوة إنهاء الجلسة الحالية.")
            if (!awaitRunnable()) return false
            delay(500L)
        }
        return false
    }

    private suspend fun performLogoutAndWait(
        webView: WebView,
        router: LegacyRouterProfile,
        strategy: RouterTestStrategy
    ): Boolean {
        if (!awaitRunnable()) return false
        val dispatched = strategy.executePortalLogout(router, webView) { script ->
            evaluateJsSafely(webView, script)
        }
        if (!dispatched) {
            if (strategy === MotasemTestStrategy &&
                advanceMotasemLogoutLanding(webView, router, strategy)
            ) return true
            return false
        }
        val started = SystemClock.elapsedRealtime()
        while (config?.pageLoadWaitForResult == true ||
            SystemClock.elapsedRealtime() - started < 12000L
        ) {
            if (!awaitRunnable()) return false
            val state = strategy.detectPreflightState(router, webView) { script ->
                evaluateJsSafely(webView, script)
            }
            when (state) {
                PreflightSessionState.LOGIN_PAGE_READY -> return true
                PreflightSessionState.LOGOUT_IN_PROGRESS -> {
                    if (strategy === MotasemTestStrategy &&
                        advanceMotasemLogoutLanding(webView, router, strategy)
                    ) return true
                }
                PreflightSessionState.NETWORK_ERROR -> {
                    if (!awaitRunnable()) return false
                    navigateAndWaitWithWifiRecovery(webView, router.getFullLoginUrl(), 12000L)
                }
                else -> Unit
            }
            delay(300L)
        }
        return false
    }

    private suspend fun advanceMotasemLogoutLanding(
        webView: WebView,
        router: LegacyRouterProfile,
        strategy: RouterTestStrategy
    ): Boolean {
        val result = evaluateJsSafely(
            webView,
            """
            (function() {
              try {
                var text = (document.body && document.body.innerText) ? document.body.innerText : '';
                var lower = text.toLowerCase();
                var landing = lower.indexOf('للدخول الى الشبكة مرة اخرى') !== -1 ||
                  lower.indexOf('للدخول إلى الشبكة مرة أخرى') !== -1 ||
                  lower.indexOf('يرجى الضغط على تسجيل الدخول بالاسفل') !== -1 ||
                  lower.indexOf('يرجى الضغط على تسجيل الدخول بالأسفل') !== -1;
                if (!landing) return 'not_landing';
                var form = document.querySelector('form[name="login"]');
                if (!form) return 'missing_form';
                var visible = form.querySelector('input[name="username"]:not([type="hidden"]), #username');
                if (visible) return 'credentials_present';
                var action = (form.action || form.getAttribute('action') || '').toLowerCase();
                if (action.indexOf('/login') === -1) return 'unverified_action';
                HTMLFormElement.prototype.submit.call(form);
                return 'submitted';
              } catch (error) { return 'error'; }
            })();
            """.trimIndent()
        )
        if (result != "submitted") return false
        val started = SystemClock.elapsedRealtime()
        while (config?.pageLoadWaitForResult == true ||
            SystemClock.elapsedRealtime() - started < 8000L
        ) {
            if (!awaitRunnable()) return false
            if (strategy.detectPreflightState(router, webView) { script ->
                evaluateJsSafely(webView, script)
            } == PreflightSessionState.LOGIN_PAGE_READY) return true
            delay(250L)
        }
        return false
    }

    private suspend fun navigateAndWaitWithWifiRecovery(
        webView: WebView,
        url: String,
        timeoutMs: Long
    ): Boolean {
        while (!cancelled.get() && !aborted.get()) {
            val generationBefore = wifiLossGeneration.get()
            val wasDisconnected = !isWifiConnected()
            if (!awaitRunnable()) return false
            val effectiveTimeout = if (config?.pageLoadWaitForResult == true) null else timeoutMs
            if (navigateAndWait(webView, url, effectiveTimeout)) return true
            val interrupted = wasDisconnected ||
                wifiLossGeneration.get() != generationBefore || !isWifiConnected()
            if (!interrupted && config?.pageLoadWaitForResult != true) return false
            if (!interrupted) {
                publish("running", "ينتظر المحرك اكتمال تحميل صفحة الراوتر دون حقن البطاقة.")
            } else {
                publish("waiting_wifi", "انقطع Wi-Fi أثناء تحميل صفحة الراوتر؛ ستُعاد محاولة التحميل بعد استعادة الاتصال.")
            }
            if (!awaitRunnable()) return false
            delay(350L)
        }
        return false
    }

    private suspend fun ensureFreshLoginPageWithWifiRecovery(
        webView: WebView,
        router: LegacyRouterProfile,
        strategy: RouterTestStrategy
    ): Boolean {
        while (!cancelled.get() && !aborted.get()) {
            val generationBefore = wifiLossGeneration.get()
            val wasDisconnected = !isWifiConnected()
            if (!awaitRunnable()) return false
            if (ensureFreshLoginPage(webView, router, strategy)) return true
            val interrupted = wasDisconnected ||
                wifiLossGeneration.get() != generationBefore || !isWifiConnected()
            if (!interrupted && config?.pageLoadWaitForResult == true) {
                publish("running", "ينتظر المحرك تأكيد صفحة الدخول الجديدة قبل بدء البطاقة التالية.")
                if (!awaitRunnable()) return false
                delay(400L)
                continue
            }
            if (!interrupted) return false
            publish("waiting_wifi", "انقطع Wi-Fi أثناء تجهيز صفحة الدخول؛ ستبقى البطاقة الحالية بانتظار الاستعادة.")
            if (!awaitRunnable()) return false
            delay(350L)
        }
        return false
    }

    private suspend fun ensureFreshLoginPage(
        webView: WebView,
        router: LegacyRouterProfile,
        strategy: RouterTestStrategy
    ): Boolean {
        if (!awaitRunnable()) return false
        val configuredPageWaitMs = config?.pageLoadDelayMs ?: 2000L
        val maxWaitMs = maxOf(4000L, PortalTiming.pageReadyTimeout(configuredPageWaitMs))
        val resultDriven = config?.pageLoadWaitForResult == true
        val state = strategy.detectPreflightState(router, webView) { script ->
            evaluateJsSafely(webView, script)
        }
        if (state == PreflightSessionState.ACTIVE_SESSION) {
            return performLogoutAndWait(webView, router, strategy)
        }
        if (state == PreflightSessionState.LOGOUT_IN_PROGRESS &&
            strategy === MotasemTestStrategy
        ) {
            return advanceMotasemLogoutLanding(webView, router, strategy)
        }

        if (!strategy.verifyFreshLoginPage(router, webView) { script ->
            evaluateJsSafely(webView, script)
        }) {
            if (!navigateAndWaitWithWifiRecovery(webView, router.getFullLoginUrl(), maxWaitMs)) return false
        }
        evaluateJsSafely(
            webView,
            """
            (function() {
              try {
                var fields = document.querySelectorAll(
                  'input[type="text"], input[type="password"], #username, #uname, #password'
                );
                for (var i = 0; i < fields.length; i++) fields[i].value = '';
                var notices = document.querySelectorAll('.alert, .alert-danger, .alert-error, .alert-back, .alert1, .alert2, .alert3, #danger, #error, .error-message, .error-msg, .error:not(input):not(form):not(button), [role="alert"]');
                for (var j = 0; j < notices.length; j++) {
                    notices[j].textContent = '';
                    notices[j].style.display = 'none';
                    notices[j].setAttribute('aria-hidden', 'true');
                }
                return 'cleaned';
              } catch (error) { return 'cleanup_error'; }
            })();
            """.trimIndent()
        )
        val started = SystemClock.elapsedRealtime()
        while (resultDriven || SystemClock.elapsedRealtime() - started < maxWaitMs) {
            if (!awaitRunnable()) return false
            if (strategy.verifyFreshLoginPage(router, webView) { script ->
                evaluateJsSafely(webView, script)
            }) return true
            delay(150L)
        }
        return !resultDriven && strategy.verifyFreshLoginPage(router, webView) { script ->
            evaluateJsSafely(webView, script)
        }
    }

    private suspend fun awaitRunnable(): Boolean {
        while (!cancelled.get() && !aborted.get()) {
            if (paused.get()) {
                if (finalState != "paused") {
                    publish("paused")
                    updateNotification("paused")
                }
                delay(250L)
                continue
            }
            if (!isWifiConnected()) {
                val waitingMessage =
                    "اتصال Wi-Fi غير متاح؛ ستبقى البطاقة الحالية محفوظة لإعادة المحاولة."
                if (finalState != "waiting_wifi" || lastMessage != waitingMessage) {
                    publish("waiting_wifi", waitingMessage)
                    updateNotification("waiting")
                }
                delay(500L)
                continue
            }
            if (finalState != "running" || lastMessage != null) {
                // Emit recovery only on a real transition. Strategies poll this
                // gate frequently; repeated duplicate events/notification updates
                // must not compete with the live WebView frame stream.
                lastMessage = null
                publish("running")
                updateNotification("running")
            }
            return true
        }
        return false
    }

    /**
     * Mirrors WIFI-CARD-TEST's captive-portal connectivity policy: prefer
     * Android's active route, then allow a visible Wi-Fi transport before
     * INTERNET/VALIDATED capability exists on a captive portal network.
     */
    private fun isWifiConnected(): Boolean {
        return try {
            val manager = connectivityManager
                ?: getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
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

    private fun registerWifiMonitor() {
        connectivityManager = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        val manager = connectivityManager ?: return
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onLost(network: Network) {
                if (cancelled.get() || aborted.get()) return
                val wifiAvailable = isWifiConnected()
                if (!wifiAvailable) {
                    wifiLossGeneration.incrementAndGet()
                }
                syncOperationWifiLock(wifiAvailable)
                publish(
                    if (wifiAvailable) "running" else "waiting_wifi",
                    if (wifiAvailable) null else "انقطع اتصال Wi-Fi؛ لن تُسجل نتيجة سلبية مؤقتة."
                )
            }
            override fun onAvailable(network: Network) {
                if (cancelled.get() || aborted.get()) return
                syncOperationWifiLock(isWifiConnected())
                publish(if (isWifiConnected() && !paused.get()) "running" else if (paused.get()) "paused" else "waiting_wifi")
            }
            override fun onCapabilitiesChanged(network: Network, capabilities: NetworkCapabilities) {
                if (cancelled.get() || aborted.get()) return
                val wifiAvailable = capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                    isWifiConnected()
                syncOperationWifiLock(wifiAvailable)
                publish(
                    if (paused.get()) "paused" else if (wifiAvailable) "running" else "waiting_wifi",
                    if (wifiAvailable) null else "انقطع اتصال Wi-Fi؛ لن تُسجل نتيجة سلبية مؤقتة."
                )
            }
        }
        networkCallback = callback
        try {
            manager.registerDefaultNetworkCallback(callback)
        } catch (error: Exception) {
            LegacyLog.w("Wi-Fi network callback unavailable; engine will poll connectivity.")
            networkCallback = null
        }
    }

    /**
     * Mirrors the original foreground-test resource policy: keep the CPU awake
     * and maintain Wi-Fi radio performance only while a Wi-Fi route is present.
     */
    private fun acquireOperationLocks() {
        synchronized(operationLockGuard) {
            operationLocksActive = true
            try {
                val manager = getSystemService(Context.POWER_SERVICE) as? PowerManager
                if (wakeLock?.isHeld != true && manager != null) {
                    wakeLock = manager.newWakeLock(
                        PowerManager.PARTIAL_WAKE_LOCK,
                        "$packageName:LegacyVoucherTestCpu"
                    ).apply {
                        setReferenceCounted(false)
                        acquire()
                    }
                }
            } catch (error: Exception) {
                LegacyLog.w("CPU wake lock unavailable; session continues without it.")
            }
        }
        syncOperationWifiLock(isWifiConnected())
    }

    private fun syncOperationWifiLock(wifiConnected: Boolean) {
        synchronized(operationLockGuard) {
            if (!operationLocksActive) return
            if (!wifiConnected) {
                try {
                    operationWifiLowLatencyLock?.let { if (it.isHeld) it.release() }
                } catch (error: Exception) {
                    LegacyLog.w("Could not release low-latency Wi-Fi lock after route loss.")
                } finally {
                    operationWifiLowLatencyLock = null
                }
                try {
                    operationWifiLock?.let { if (it.isHeld) it.release() }
                } catch (error: Exception) {
                    LegacyLog.w("Could not release high-performance Wi-Fi lock after route loss.")
                } finally {
                    operationWifiLock = null
                }
                return
            }

            val manager = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
                ?: return
            if (operationWifiLock?.isHeld != true) {
                try {
                    @Suppress("DEPRECATION")
                    operationWifiLock = manager.createWifiLock(
                        WifiManager.WIFI_MODE_FULL_HIGH_PERF,
                        "$packageName:LegacyVoucherTestWifiHighPerf"
                    ).apply {
                        setReferenceCounted(false)
                        acquire()
                    }
                } catch (error: Exception) {
                    LegacyLog.w("High-performance Wi-Fi lock unavailable; continuing with Android defaults.")
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                operationWifiLowLatencyLock?.isHeld != true
            ) {
                try {
                    operationWifiLowLatencyLock = manager.createWifiLock(
                        WifiManager.WIFI_MODE_FULL_LOW_LATENCY,
                        "$packageName:LegacyVoucherTestWifiLowLatency"
                    ).apply {
                        setReferenceCounted(false)
                        acquire()
                    }
                } catch (error: Exception) {
                    LegacyLog.w("Low-latency Wi-Fi lock unavailable; continuing with Android defaults.")
                }
            }
        }
    }

    private fun releaseOperationLocks() {
        synchronized(operationLockGuard) {
            operationLocksActive = false
            try {
                operationWifiLowLatencyLock?.let { if (it.isHeld) it.release() }
            } catch (error: Exception) {
                LegacyLog.w("Could not release low-latency Wi-Fi lock.")
            } finally {
                operationWifiLowLatencyLock = null
            }
            try {
                operationWifiLock?.let { if (it.isHeld) it.release() }
            } catch (error: Exception) {
                LegacyLog.w("Could not release high-performance Wi-Fi lock.")
            } finally {
                operationWifiLock = null
            }
            try {
                wakeLock?.let { if (it.isHeld) it.release() }
            } catch (error: Exception) {
                LegacyLog.w("Could not release CPU wake lock.")
            } finally {
                wakeLock = null
            }
        }
    }

    private fun createWebView(router: LegacyRouterProfile): WebView {
        val view = WebView(this)
        view.setBackgroundColor(Color.WHITE)
        view.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            databaseEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            javaScriptCanOpenWindowsAutomatically = false
            setSupportMultipleWindows(false)
            cacheMode = WebSettings.LOAD_NO_CACHE
            mixedContentMode = WebSettings.MIXED_CONTENT_ALWAYS_ALLOW
            userAgentString = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36"
            loadsImagesAutomatically = true
        }
        CookieManager.getInstance().setAcceptCookie(true)
        if (Build.VERSION.SDK_INT >= 21) CookieManager.getInstance().setAcceptThirdPartyCookies(view, true)

        view.webChromeClient = object : WebChromeClient() {
            override fun onJsAlert(
                view: WebView?,
                url: String?,
                message: String?,
                result: android.webkit.JsResult?
            ): Boolean {
                if (view != null && !message.isNullOrBlank()) capturedAlerts[view] = message
                result?.confirm()
                return true
            }
        }
        view.webViewClient = object : WebViewClient() {
            override fun onPageStarted(view: WebView?, url: String?, favicon: Bitmap?) {
                super.onPageStarted(view, url, favicon)
                if (view != null && !url.isNullOrBlank()) {
                    val token = navigation[view]
                    if (token != null) {
                        val callbackUrl = url.substringBefore("#").trimEnd('/')
                        val requestedUrl = token.targetUrl.substringBefore("#").trimEnd('/')
                        if (callbackUrl.equals(requestedUrl, ignoreCase = true)) {
                            token.pageStarted = true
                        }
                    }
                }
            }

            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                if (view != null) {
                    // Restore the old portal recovery behavior for genuine Chromium
                    // network-error documents which expose a Reload/Retry control.
                    val autoReloadJs = """
                        (function() {
                            var title = (document.title || '').toLowerCase();
                            var isNetError = title.indexOf('webpage not available') !== -1 ||
                                document.getElementById('main-frame-error') !== null ||
                                document.querySelector('.neterror') !== null;
                            if (!isNetError) return false;
                            var controls = document.querySelectorAll('button, a, input[type="button"]');
                            for (var i = 0; i < controls.length; i++) {
                                var text = (controls[i].innerText || controls[i].value || '').toLowerCase();
                                if (text.indexOf('retry') !== -1 || text.indexOf('reload') !== -1 ||
                                    text.indexOf('إعادة تحميل') !== -1 || text.indexOf('تحديث') !== -1) {
                                    controls[i].click();
                                    return true;
                                }
                            }
                            return false;
                        })();
                    """.trimIndent()
                    view.evaluateJavascript(autoReloadJs, null)
                }
                if (view != null && !url.isNullOrBlank()) {
                    val callbackUrl = url
                    val currentUrl = view.url.orEmpty()
                    val token = navigation[view]
                    if (callbackUrl == currentUrl && token != null &&
                        token.pageStarted && token.completion.isActive
                    ) {
                        token.completion.complete(true)
                    }
                }
            }

            override fun shouldOverrideUrlLoading(
                view: WebView?,
                request: WebResourceRequest?
            ): Boolean {
                val scheme = request?.url?.scheme?.lowercase() ?: return true
                return scheme != "http" && scheme != "https" && scheme != "about"
            }

            override fun onReceivedError(
                view: WebView?,
                request: WebResourceRequest?,
                error: WebResourceError?
            ) {
                super.onReceivedError(view, request, error)
                if (view != null && request?.isForMainFrame == true) {
                    if (error?.errorCode == WebViewClient.ERROR_UNKNOWN ||
                        error?.description?.contains("net::ERR_ABORTED", ignoreCase = true) == true
                    ) return
                    val callbackUrl = request.url?.toString().orEmpty()
                    val currentUrl = view.url.orEmpty()
                    if (callbackUrl.isBlank() || callbackUrl == currentUrl) {
                        navigation[view]?.completion?.complete(false)
                    }
                }
            }

            override fun onReceivedSslError(
                view: WebView?,
                handler: SslErrorHandler?,
                error: SslError?
            ) {
                val failingUrl = error?.url ?: view?.url.orEmpty()
                if (LegacyRouterHostPolicy.isPrivateNetworkOrRouterHost(
                        failingUrl,
                        router.ip
                    )
                ) {
                    LegacyLog.w("Proceeding with an SSL certificate error on the configured local router host.")
                    handler?.proceed()
                } else {
                    LegacyLog.e("Rejected an SSL certificate error from a non-local or unconfigured host.")
                    handler?.cancel()
                }
            }
        }
        // Use the real device viewport, matching the legacy service. A fixed
        // 480x800 viewport changes CSS breakpoints and can hide/shift login fields.
        val metrics = resources.displayMetrics
        val viewportWidth = metrics.widthPixels.coerceAtLeast(1)
        val viewportHeight = metrics.heightPixels.coerceAtLeast(1)
        view.visibility = View.VISIBLE
        view.measure(
            View.MeasureSpec.makeMeasureSpec(viewportWidth, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(viewportHeight, View.MeasureSpec.EXACTLY)
        )
        view.layout(0, 0, viewportWidth, viewportHeight)
        return view
    }

    private suspend fun navigateAndWait(webView: WebView, url: String, timeoutMs: Long?): Boolean {
        return withContext(Dispatchers.Main.immediate) {
            val token = NavigationToken(
                generation = navigationGeneration.incrementAndGet(),
                targetUrl = url,
                completion = CompletableDeferred()
            )
            val previous = navigation.put(webView, token)
            previous?.completion?.complete(false)
            try {
                webView.stopLoading()
                webView.loadUrl(url)
                if (timeoutMs == null) {
                    while (!token.completion.isCompleted) {
                        if (!awaitRunnable()) return@withContext false
                        delay(100L)
                    }
                    token.completion.await()
                } else {
                    withTimeout(timeoutMs) { token.completion.await() }
                }
            } catch (_: TimeoutCancellationException) {
                false
            } catch (_: Exception) {
                false
            } finally {
                navigation.remove(webView, token)
            }
        }
    }

    private suspend fun evaluateJsSafely(webView: WebView, script: String): String {
        return withContext(Dispatchers.Main.immediate) {
            try {
                withTimeout(9000L) {
                    suspendCancellableCoroutine { continuation ->
                        webView.evaluateJavascript(script) { raw ->
                            if (continuation.isActive) {
                                val decoded = try {
                                    JSONTokener(raw ?: "null").nextValue()
                                } catch (_: Exception) {
                                    raw ?: ""
                                }
                                continuation.resume(
                                    when (decoded) {
                                        null -> ""
                                        else -> decoded.toString()
                                    }
                                )
                            }
                        }
                    }
                }
            } catch (_: Exception) {
                "engine_error"
            }
        }
    }

    private fun startScreenshotPump() {
        screenshotJob?.cancel()
        screenshotJob = serviceScope.launch {
            while (isActive && !cancelled.get() && !aborted.get()) {
                val view = currentPreviewWebView ?: webViews.firstOrNull()
                if (view != null) {
                    val bytes = capturePreviewFrame(view)
                    if (bytes != null && bytes.isNotEmpty()) {
                        screenshotFrameSequence.incrementAndGet()
                        publish(
                            if (paused.get()) "paused" else if (isWifiConnected()) "running" else "waiting_wifi",
                            screenshot = bytes
                        )
                    }
                }
                delay(config?.screenshotDelayMs ?: 500L)
            }
        }
    }

    /**
     * Captures the same off-screen WebView used by the legacy TestService. Drawing
     * and layout access stay on Android's main thread; JPEG compression is moved
     * off the UI thread so a 500 ms preview cadence does not stall the WebView.
     */
    private suspend fun capturePreviewFrame(view: WebView): ByteArray? {
        val bitmap = withContext(Dispatchers.Main.immediate) {
            try {
                val sourceWidth = view.width
                val sourceHeight = view.height
                if (sourceWidth <= 0 || sourceHeight <= 0) return@withContext null

                // Keep the legacy 360 px down-scaled portrait ratio instead of
                // squeezing a tall phone viewport into a fixed 600 px image.
                val targetWidth = 360
                val scale = targetWidth.toFloat() / sourceWidth.toFloat()
                val targetHeight = (sourceHeight * scale).toInt().coerceIn(1, 800)
                val frame = Bitmap.createBitmap(
                    targetWidth,
                    targetHeight,
                    Bitmap.Config.RGB_565
                )
                val canvas = Canvas(frame)
                canvas.scale(scale, scale)
                view.draw(canvas)
                frame
            } catch (error: Exception) {
                LegacyLog.w("Could not capture the current WebView frame: ${error.message ?: "unknown"}")
                null
            }
        } ?: return null

        return try {
            withContext(Dispatchers.IO) {
                ByteArrayOutputStream(32 * 1024).use { output ->
                    if (bitmap.compress(Bitmap.CompressFormat.JPEG, 52, output)) {
                        output.toByteArray()
                    } else {
                        null
                    }
                }
            }
        } catch (_: Exception) {
            null
        } finally {
            try {
                bitmap.recycle()
            } catch (_: Exception) {
            }
        }
    }

    private fun publish(
        status: String,
        message: String? = null,
        screenshot: ByteArray? = null
    ) {
        val snapshot = synchronized(publishGuard) {
            // Reject late active-state updates after cancellation/abort. The
            // lock serializes concurrent callbacks with the cancellation event.
            if ((cancelled.get() || aborted.get()) &&
                status in setOf("running", "paused", "waiting", "waiting_wifi")
            ) return

            if (!message.isNullOrBlank()) lastMessage = message
            if (screenshot != null) {
                latestScreenshotBytes = screenshot
                latestScreenshotCapturedAtMs = System.currentTimeMillis()
            }
            finalState = status
            mapOf<String, Any?>(
                "sessionId" to (config?.sessionId ?: ""),
                "status" to status,
                "total" to (config?.requestedCount ?: 0),
                "completed" to processed.get(),
                "success" to successes.get(),
                "failure" to failures.get(),
                "technical" to technical.get(),
                "currentCard" to (currentLabel ?: ""),
                "message" to (message ?: lastMessage ?: ""),
                "screenshotBytes" to (screenshot ?: latestScreenshotBytes),
                "screenshotFrameSequence" to screenshotFrameSequence.get(),
                "screenshotCapturedAtMs" to latestScreenshotCapturedAtMs
            ).also { latestEvent = it }
        }
        android.os.Handler(mainLooper).post {
            // Discard an event that was overtaken while waiting in the main
            // looper queue; it must not overwrite a newer cancelling/terminal state.
            if (latestEvent !== snapshot) return@post
            eventSink?.success(snapshot)
        }
    }

    private fun playSuccessFeedback(session: SessionConfig) {
        if (session.vibrateOnSuccess) {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val manager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                    manager?.defaultVibrator?.vibrate(
                        VibrationEffect.createOneShot(350L, VibrationEffect.DEFAULT_AMPLITUDE)
                    )
                } else {
                    @Suppress("DEPRECATION")
                    val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        vibrator?.vibrate(
                            VibrationEffect.createOneShot(350L, VibrationEffect.DEFAULT_AMPLITUDE)
                        )
                    } else {
                        @Suppress("DEPRECATION")
                        vibrator?.vibrate(350L)
                    }
                }
            } catch (_: Exception) {
                LegacyLog.w("Success vibration is unavailable.")
            }
        }
        if (session.soundOnSuccess) playSuccessMediaSound()
    }

    /**
     * Selects the Android audio usage from the channels the user has left audible.
     *
     * Media remains the preferred channel, including while the phone is in
     * vibrate/silent ringer mode. In normal ringer mode only, notification and
     * ringtone usages are safe fallbacks when media volume is muted.
     */
    private fun resolveSuccessSoundRoute(audioManager: AudioManager): SuccessSoundRoute? {
        fun streamIsAudible(streamType: Int): Boolean = try {
            audioManager.getStreamVolume(streamType) > 0 &&
                !audioManager.isStreamMute(streamType)
        } catch (_: Exception) {
            false
        }

        val mediaIsAudible = streamIsAudible(AudioManager.STREAM_MUSIC)
        val ringerMode = try {
            audioManager.ringerMode
        } catch (_: Exception) {
            AudioManager.RINGER_MODE_NORMAL
        }

        if (mediaIsAudible) {
            return SuccessSoundRoute(
                AudioAttributes.USAGE_MEDIA,
                AudioManager.STREAM_MUSIC,
                "media"
            )
        }

        // Do not bypass an explicit silent/vibrate choice by falling back to
        // notification or ringtone streams. Those streams are intentionally
        // suppressed by the system in these modes.
        if (ringerMode != AudioManager.RINGER_MODE_NORMAL) {
            return null
        }

        if (streamIsAudible(AudioManager.STREAM_NOTIFICATION)) {
            return SuccessSoundRoute(
                AudioAttributes.USAGE_NOTIFICATION_EVENT,
                AudioManager.STREAM_NOTIFICATION,
                "notification"
            )
        }

        if (streamIsAudible(AudioManager.STREAM_RING)) {
            return SuccessSoundRoute(
                AudioAttributes.USAGE_NOTIFICATION_RINGTONE,
                AudioManager.STREAM_RING,
                "ringtone"
            )
        }

        return null
    }

    private fun requestSuccessSoundAudioFocus(
        audioManager: AudioManager,
        route: SuccessSoundRoute,
        audioAttributes: AudioAttributes
    ): Boolean {
        val listener = AudioManager.OnAudioFocusChangeListener { focusChange ->
            if (focusChange == AudioManager.AUDIOFOCUS_LOSS ||
                focusChange == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT
            ) {
                // This is a short confirmation tone, so do not resume it late
                // after a call or another higher-priority audio session ends.
                val activePlayer = successSoundPlayer
                if (activePlayer != null) {
                    releaseSuccessMediaSound(activePlayer)
                } else {
                    releaseSuccessSoundAudioFocus()
                }
            }
        }

        successSoundAudioManager = audioManager
        successSoundFocusListener = listener

        val granted = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val request = AudioFocusRequest.Builder(
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
                )
                    .setAudioAttributes(audioAttributes)
                    .setOnAudioFocusChangeListener(listener, android.os.Handler(mainLooper))
                    .setWillPauseWhenDucked(false)
                    .build()
                successSoundFocusRequest = request
                audioManager.requestAudioFocus(request) ==
                    AudioManager.AUDIOFOCUS_REQUEST_GRANTED
            } else {
                @Suppress("DEPRECATION")
                audioManager.requestAudioFocus(
                    listener,
                    route.streamType,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
                ) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
            }
        } catch (_: Exception) {
            false
        }

        if (!granted) {
            LegacyLog.w("Android did not grant audio focus for the success tone.")
            releaseSuccessSoundAudioFocus()
        }
        return granted
    }

    private fun playSuccessMediaSound() {
        if (android.os.Looper.myLooper() != android.os.Looper.getMainLooper()) {
            android.os.Handler(mainLooper).post { playSuccessMediaSound() }
            return
        }

        releaseSuccessMediaSound()
        val soundFile = File(cacheDir, "sound-notification.mp3")
        try {
            val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                ?: throw IllegalStateException("Android audio service is unavailable.")
            val route = resolveSuccessSoundRoute(audioManager)
            if (route == null) {
                LegacyLog.i(
                    "Success tone skipped: media volume is muted and the current ringer mode " +
                        "does not permit notification/ringtone fallback."
                )
                return
            }

            val audioAttributes = AudioAttributes.Builder()
                .setUsage(route.usage)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()

            if (!requestSuccessSoundAudioFocus(audioManager, route, audioAttributes)) {
                return
            }

            assets.open("sound-notification.mp3").use { input ->
                soundFile.outputStream().use { output -> input.copyTo(output) }
            }

            val player = MediaPlayer()
            successSoundPlayer = player
            successSoundFile = soundFile
            player.setAudioAttributes(audioAttributes)
            player.setOnPreparedListener { preparedPlayer ->
                if (successSoundPlayer === preparedPlayer && !cancelled.get()) {
                    try {
                        preparedPlayer.start()
                        LegacyLog.i("Success tone started through the ${route.label} audio channel.")
                    } catch (_: Exception) {
                        LegacyLog.w("Could not start the success tone.")
                        releaseSuccessMediaSound(preparedPlayer)
                    }
                } else {
                    releaseSuccessMediaSound(preparedPlayer)
                }
            }
            player.setOnCompletionListener { completedPlayer ->
                releaseSuccessMediaSound(completedPlayer)
            }
            player.setOnErrorListener { failedPlayer, what, extra ->
                LegacyLog.w("Success tone playback failed ($what/$extra).")
                releaseSuccessMediaSound(failedPlayer)
                true
            }
            player.setDataSource(soundFile.absolutePath)
            player.prepareAsync()
        } catch (_: Exception) {
            LegacyLog.w(
                "Success tone is unavailable. Verify android/app/src/main/assets/sound-notification.mp3."
            )
            releaseSuccessMediaSound()
            soundFile.delete()
        }
    }

    private fun releaseSuccessSoundAudioFocus() {
        val audioManager = successSoundAudioManager
        val request = successSoundFocusRequest
        val listener = successSoundFocusListener

        try {
            if (audioManager != null) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    if (request is AudioFocusRequest) audioManager.abandonAudioFocusRequest(request)
                } else if (listener != null) {
                    @Suppress("DEPRECATION")
                    audioManager.abandonAudioFocus(listener)
                }
            }
        } catch (_: Exception) {
        }

        successSoundAudioManager = null
        successSoundFocusRequest = null
        successSoundFocusListener = null
    }

    private fun releaseSuccessMediaSound(expectedPlayer: MediaPlayer? = null) {
        val currentPlayer = successSoundPlayer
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

        successSoundPlayer = null
        try {
            currentPlayer?.setOnPreparedListener(null)
            currentPlayer?.setOnCompletionListener(null)
            currentPlayer?.setOnErrorListener(null)
            currentPlayer?.release()
        } catch (_: Exception) {
        }
        successSoundFile?.delete()
        successSoundFile = null
        releaseSuccessSoundAudioFocus()
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                manager.createNotificationChannel(
                    NotificationChannel(
                        CHANNEL_ID,
                        "WiFi Card test session",
                        NotificationManager.IMPORTANCE_HIGH
                    ).apply {
                        description = "Immediate progress alerts for an active Wi-Fi Card test"
                        setShowBadge(false)
                        setSound(null, null)
                        enableVibration(false)
                    }
                )
            }
        }
    }

    private fun buildNotification(state: String): Notification {
        val session = config
        val labels = session?.labels ?: preparingLabels
        val selectedCount = session?.requestedCount ?: preparingTotal
        val completedCount = processed.get().coerceIn(0, selectedCount)
        val successCount = successes.get()
        val failureCount = failures.get()
        val percentage = if (selectedCount > 0) completedCount * 100 / selectedCount else 0
        val cardCode = currentCardCode
            ?.replace('\n', ' ')
            ?.replace('\r', ' ')
            ?.takeIf { it.isNotBlank() }
            ?: "—"

        // Each counter occupies its own RemoteViews TextView. A wider P value
        // therefore cannot push the S or F values off the end of the same line.
        val cardLabel = if (session == null && preparingNotification) {
            labels["running"] ?: "جارٍ تجهيز العملية"
        } else {
            "CC: $cardCode"
        }
        val processedLabel = "P: $selectedCount/$completedCount"
        val successLabel = "S: $successCount"
        val failureLabel = "F: $failureCount"
        val totalWeight = 5.35f
        val processedTextSize = fitNotificationCounterTextSize(processedLabel, 1.45f, totalWeight)
        val successTextSize = fitNotificationCounterTextSize(successLabel, 1f, totalWeight)
        val failureTextSize = fitNotificationCounterTextSize(failureLabel, 1f, totalWeight)

        val paused = state == "paused" || state == "waiting" || state == "waiting_wifi"
        val pauseAction = if (paused) ACTION_RESUME else ACTION_PAUSE
        val pauseLabel = if (paused) {
            labels["resumeAction"] ?: "استئناف"
        } else {
            labels["pauseAction"] ?: "إيقاف مؤقت"
        }
        val cancelLabel = labels["cancelAction"] ?: "إلغاء"
        val title = labels["title"] ?: "التحقق من بطاقات Wi-Fi"

        val compactView = RemoteViews(packageName, R.layout.notification_legacy_test_collapsed).apply {
            setTextViewText(R.id.legacy_test_notification_card, cardLabel)
            setTextViewText(R.id.legacy_test_notification_processed, processedLabel)
            setTextViewText(
                R.id.legacy_test_notification_success,
                coloredNotificationCounter(successLabel, "S:", Color.rgb(46, 160, 67))
            )
            setTextViewText(
                R.id.legacy_test_notification_failure,
                coloredNotificationCounter(failureLabel, "F:", Color.rgb(220, 53, 69))
            )
            setTextViewTextSize(R.id.legacy_test_notification_processed, TypedValue.COMPLEX_UNIT_SP, processedTextSize)
            setTextViewTextSize(R.id.legacy_test_notification_success, TypedValue.COMPLEX_UNIT_SP, successTextSize)
            setTextViewTextSize(R.id.legacy_test_notification_failure, TypedValue.COMPLEX_UNIT_SP, failureTextSize)
            setProgressBar(R.id.legacy_test_notification_progress, 100, percentage, false)
            setTextViewText(R.id.legacy_test_notification_percentage, "$percentage%")
        }
        val expandedView = RemoteViews(packageName, R.layout.notification_legacy_test_expanded).apply {
            setTextViewText(R.id.legacy_test_notification_title, title)
            setTextViewText(R.id.legacy_test_notification_card, cardLabel)
            setTextViewText(R.id.legacy_test_notification_processed, processedLabel)
            setTextViewText(
                R.id.legacy_test_notification_success,
                coloredNotificationCounter(successLabel, "S:", Color.rgb(46, 160, 67))
            )
            setTextViewText(
                R.id.legacy_test_notification_failure,
                coloredNotificationCounter(failureLabel, "F:", Color.rgb(220, 53, 69))
            )
            setTextViewTextSize(R.id.legacy_test_notification_processed, TypedValue.COMPLEX_UNIT_SP, processedTextSize)
            setTextViewTextSize(R.id.legacy_test_notification_success, TypedValue.COMPLEX_UNIT_SP, successTextSize)
            setTextViewTextSize(R.id.legacy_test_notification_failure, TypedValue.COMPLEX_UNIT_SP, failureTextSize)
            setProgressBar(R.id.legacy_test_notification_progress, 100, percentage, false)
            setTextViewText(R.id.legacy_test_notification_percentage, "$percentage%")
            if (session != null && state != "cancelling") {
                setTextViewText(R.id.legacy_test_notification_pause, pauseLabel)
                setTextViewText(R.id.legacy_test_notification_cancel, cancelLabel)
                setViewVisibility(R.id.legacy_test_notification_pause, View.VISIBLE)
                setViewVisibility(R.id.legacy_test_notification_cancel, View.VISIBLE)
                setOnClickPendingIntent(
                    R.id.legacy_test_notification_pause,
                    servicePendingIntent(pauseAction, 7359)
                )
                setOnClickPendingIntent(
                    R.id.legacy_test_notification_cancel,
                    servicePendingIntent(ACTION_CANCEL, 7360)
                )
            } else {
                setViewVisibility(R.id.legacy_test_notification_pause, View.GONE)
                setViewVisibility(R.id.legacy_test_notification_cancel, View.GONE)
            }
        }

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setSmallIcon(android.R.drawable.stat_sys_upload_done)
            .setContentTitle(null)
            .setContentText(null)
            .setCustomContentView(compactView)
            .setCustomBigContentView(expandedView)
            .setContentIntent(openLegacyTestPagePendingIntent())
            .setDeleteIntent(
                if (state !in setOf("completed", "cancelled", "failed", "partial")) {
                    notificationDismissedPendingIntent()
                } else {
                    null
                }
            )
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setOngoing(state !in setOf("completed", "cancelled", "failed", "partial"))
            .setOnlyAlertOnce(true)
            .setPriority(Notification.PRIORITY_HIGH)
            .build()
    }

    private fun fitNotificationCounterTextSize(
        value: String,
        fieldWeight: Float,
        totalWeight: Float
    ): Float {
        val metrics = resources.displayMetrics
        val density = metrics.density
        // Reserve SystemUI icon and outer insets before estimating this field's
        // share. Each P/S/F value is measured independently within its own cell.
        val safeContentWidth = (
            metrics.widthPixels - 112f * density
        ).coerceAtLeast(160f * density)
        val fieldWidth = (
            safeContentWidth * fieldWeight / totalWeight - 6f * density
        ).coerceAtLeast(24f * density)

        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Typeface.MONOSPACE
        }
        var sizeSp = 12f
        while (sizeSp >= 6f) {
            paint.textSize = TypedValue.applyDimension(
                TypedValue.COMPLEX_UNIT_SP,
                sizeSp,
                metrics
            )
            if (paint.measureText(value) <= fieldWidth) return sizeSp
            sizeSp -= 0.25f
        }
        return 6f
    }

    private fun coloredNotificationCounter(
        value: String,
        prefix: String,
        color: Int
    ): CharSequence {
        val styled = SpannableString(value)
        val index = value.indexOf(prefix)
        if (index >= 0) {
            styled.setSpan(
                ForegroundColorSpan(color),
                index,
                index + 1,
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE
            )
        }
        return styled
    }

    private fun openLegacyTestPagePendingIntent(): PendingIntent {
        val intent = Intent(this, NotificationEntryActivity::class.java).apply {
            action = MainActivity.ACTION_OPEN_LEGACY_TEST_NOTIFICATION
            // A Flutter-free Android router returns the already-running app task
            // to the foreground rather than instantiating another Flutter host.
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val flags = if (Build.VERSION.SDK_INT >= 23) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getActivity(this, 7361, intent, flags)
    }

    private fun notificationDismissedPendingIntent(): PendingIntent {
        val intent = Intent(this, LegacyTestNotificationDismissedReceiver::class.java).apply {
            action = ACTION_NOTIFICATION_DISMISSED
        }
        val flags = if (Build.VERSION.SDK_INT >= 23) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getBroadcast(this, 7362, intent, flags)
    }

    private fun restoreActiveNotification() {
        val terminal = finalState in setOf("completed", "partial", "failed", "cancelled")
        val activeSession = runJob?.isCompleted == false
        if (!preparingNotification && (!activeSession || terminal)) return
        val state = if (preparingNotification) "starting" else finalState
        try {
            startForeground(NOTIFICATION_ID, buildNotification(state))
        } catch (error: Exception) {
            LegacyLog.e(error, "Unable to restore the active test notification")
        }
    }

    private fun servicePendingIntent(action: String, requestCode: Int): PendingIntent {
        val intent = Intent(this, LegacyVoucherTestService::class.java).apply {
            this.action = action
        }
        val flags = if (Build.VERSION.SDK_INT >= 23) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getService(this, requestCode, intent, flags)
    }

    private fun updateNotification(state: String) {
        try {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(NOTIFICATION_ID, buildNotification(state))
        } catch (_: Exception) {
        }
    }

    private fun destroyWebView(webView: WebView) {
        navigation.remove(webView)?.completion?.complete(false)
        capturedAlerts.remove(webView)
        try {
            webView.stopLoading()
            webView.loadUrl("about:blank")
            webView.clearHistory()
            webView.removeAllViews()
            webView.destroy()
        } catch (_: Exception) {
        }
    }

    private fun releaseWebViews() {
        if (android.os.Looper.myLooper() == android.os.Looper.getMainLooper()) {
            webViews.toList().forEach { destroyWebView(it) }
            webViews.clear()
            currentPreviewWebView = null
        } else {
            android.os.Handler(mainLooper).post {
                webViews.toList().forEach { destroyWebView(it) }
                webViews.clear()
                currentPreviewWebView = null
            }
        }
    }

    override fun onDestroy() {
        if (runningInstance === this) runningInstance = null
        preparingNotification = false
        runJob?.cancel()
        screenshotJob?.cancel()
        serviceScope.cancel()
        val manager = connectivityManager
        val callback = networkCallback
        if (manager != null && callback != null) {
            try { manager.unregisterNetworkCallback(callback) } catch (_: Exception) {}
        }
        networkCallback = null
        releaseWebViews()
        releaseOperationLocks()
        releaseSuccessMediaSound()
        super.onDestroy()
    }
}
