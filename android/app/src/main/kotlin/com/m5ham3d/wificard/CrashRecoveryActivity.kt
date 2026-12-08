package com.m5ham3d.wificard

import android.app.Activity
import android.app.ActivityManager
import android.app.PendingIntent
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.SystemClock
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import java.io.File
import java.io.FileOutputStream
import java.util.Locale
import java.util.UUID
import java.util.concurrent.TimeUnit
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat

/**
 * Standalone Android recovery screen. This Activity runs in :crash and never
 * attaches to, initializes, or calls into a FlutterEngine.
 */
class CrashRecoveryActivity : Activity() {
    private var reportText = ""
    private var restartInProgress = false
    private var dark = true
    private var accent = Color.rgb(25, 118, 210)
    private var accentKey = "blue"

    override fun attachBaseContext(newBase: Context) {
        val language = newBase
            .getSharedPreferences(WifiCardApplication.CRASH_PREFERENCES_FILE, Context.MODE_PRIVATE)
            .getString("locale", "system") ?: "system"
        val selectedLocale = when (language) {
            "ar" -> Locale("ar")
            "en" -> Locale("en")
            else -> null
        }
        if (selectedLocale == null) {
            super.attachBaseContext(newBase)
        } else {
            val configuration = Configuration(newBase.resources.configuration)
            configuration.setLocale(selectedLocale)
            configuration.setLayoutDirection(selectedLocale)
            super.attachBaseContext(newBase.createConfigurationContext(configuration))
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        val preferences = getSharedPreferences(
            WifiCardApplication.CRASH_PREFERENCES_FILE,
            Context.MODE_PRIVATE
        )
        val themeMode = preferences.getString("theme", "system") ?: "system"
        dark = when (themeMode) {
            "dark" -> true
            "light" -> false
            else -> (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
                Configuration.UI_MODE_NIGHT_YES
        }
        accentKey = preferences.getString("accent", "blue") ?: "blue"
        accent = accentColor(accentKey)

        setTheme(
            if (dark) android.R.style.Theme_Material_NoActionBar
            else android.R.style.Theme_Material_Light_NoActionBar
        )
        super.onCreate(savedInstanceState)

        // Native equivalent of SafeArea: keep this Flutter-free Activity clear of
        // status bars, navigation bars, and display cutouts on every phone size.
        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.statusBarColor = if (dark) Color.rgb(6, 7, 11) else Color.rgb(241, 245, 249)
        window.navigationBarColor = if (dark) Color.rgb(6, 7, 11) else Color.rgb(241, 245, 249)
        if (!dark) {
            window.decorView.systemUiVisibility =
                View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR or View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
        }
        window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)

        reportText = readReport()
        renderScreen()
    }

    override fun onResume() {
        super.onResume()
        acknowledgeVisibleLaunch(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        reportText = readReport()
        renderScreen()
        acknowledgeVisibleLaunch(intent)
    }

    private fun readReport(): String {
        return try {
            File(filesDir, WifiCardApplication.CRASH_REPORT_FILE)
                .takeIf { it.isFile }?.readText(Charsets.UTF_8).orEmpty()
        } catch (_: Exception) {
            ""
        }.ifBlank {
            text(
                "لم يتم العثور على تقرير الانهيار المحفوظ.",
                "No saved crash report was found."
            )
        }
    }

    private fun acknowledgeVisibleLaunch(requestIntent: Intent?) {
        val token = requestIntent?.getStringExtra(EXTRA_LAUNCH_TOKEN)
            ?.takeIf { it.isNotBlank() } ?: return
        try {
            FileOutputStream(File(filesDir, VISIBLE_ACK_FILE), false).use { output ->
                output.write(token.toByteArray(Charsets.UTF_8))
                output.fd.sync()
            }
        } catch (error: Exception) {
            android.util.Log.w("WiFiCardRecovery", "Could not acknowledge recovery visibility", error)
        }
    }

    /**
     * The crashing process waits for this Activity to reach onResume before it
     * exits. A file handshake works across Android processes, unlike relying on
     * in-memory SharedPreferences caches or an arbitrary fixed delay.
     *
     * A PendingIntent retry is used if direct activity dispatch is delayed or
     * blocked while Android is unwinding the crashed foreground Activity.
     */
    private fun renderScreen() {
        val pageBackground = if (dark) Color.rgb(6, 7, 11) else Color.rgb(241, 245, 249)
        val surface = if (dark) Color.rgb(14, 19, 31) else Color.WHITE
        val raisedSurface = if (dark) Color.rgb(10, 15, 26) else Color.rgb(248, 250, 252)
        val surfaceBorder = if (dark) Color.rgb(30, 40, 60) else Color.rgb(203, 213, 225)
        val primaryText = if (dark) Color.WHITE else Color.rgb(15, 23, 42)
        val secondaryText = if (dark) Color.rgb(148, 163, 184) else Color.rgb(71, 85, 105)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(pageBackground)
            layoutDirection = View.LAYOUT_DIRECTION_LOCALE
            setPadding(0, 0, 0, 0)
            clipToPadding = false
        }
        val pagePadding = dp(16)
        ViewCompat.setOnApplyWindowInsetsListener(root) { view, insets ->
            val safeInsets = insets.getInsets(
                WindowInsetsCompat.Type.systemBars() or
                    WindowInsetsCompat.Type.displayCutout()
            )
            view.setPadding(
                pagePadding + safeInsets.left,
                pagePadding + safeInsets.top,
                pagePadding + safeInsets.right,
                pagePadding + safeInsets.bottom
            )
            insets
        }

        // Mirrors the legacy CrashScreenCompose summary card and its spacing.
        val summaryCard = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(16), dp(16), dp(16))
            setBackground(rounded(surface, surfaceBorder, 12))
        }

        val summaryRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_LOCALE
        }
        val warningIcon = TextView(this).apply {
            text = "⚠️"
            textSize = 28f
            gravity = Gravity.CENTER
            setTextColor(accent)
            typeface = Typeface.DEFAULT_BOLD
        }
        summaryRow.addView(warningIcon, LinearLayout.LayoutParams(dp(42), dp(42)))

        val titleColumn = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val heading = label(
            text("تعذّر تشغيل التطبيق بصورة طبيعية", "The app encountered an unexpected error"),
            18f,
            primaryText,
            true
        ).apply { gravity = Gravity.START }
        val capturedAt = reportText.lineSequence()
            .firstOrNull { it.trim().startsWith("Captured:") }
            ?.substringAfter("Captured:")
            ?.trim()
            .orEmpty()
        val subtitle = if (capturedAt.isNotBlank()) {
            text("وقت الانهيار: " + capturedAt, "Crash time: " + capturedAt)
        } else {
            text(
                "تم حفظ معلومات تشخيصية عن المشكلة.",
                "Diagnostic information about the failure has been saved."
            )
        }
        titleColumn.addView(heading)
        titleColumn.addView(spacer(3))
        titleColumn.addView(label(subtitle, 12f, secondaryText, false).apply {
            gravity = Gravity.START
        })
        summaryRow.addView(
            titleColumn,
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        )
        summaryCard.addView(summaryRow)

        val exception = exceptionSummary()
        if (exception.first.isNotBlank()) {
            summaryCard.addView(spacer(10))
            summaryCard.addView(
                label(
                    text("نوع الخطأ: " + exception.first, "Exception: " + exception.first),
                    13f,
                    accent,
                    true
                ).apply { gravity = Gravity.START }
            )
        }
        if (exception.second.isNotBlank()) {
            summaryCard.addView(spacer(3))
            summaryCard.addView(
                label(exception.second, 12f, secondaryText, false).apply {
                    gravity = Gravity.START
                    maxLines = 3
                    ellipsize = android.text.TextUtils.TruncateAt.END
                }
            )
        }
        root.addView(summaryCard, matchWidth())

        root.addView(spacer(12))
        root.addView(
            label(
                text("تفاصيل الخطأ والسجلات التقنية", "Error details and technical logs"),
                13f,
                secondaryText,
                true
            ).apply {
                gravity = Gravity.START
                setPadding(dp(4), dp(2), dp(4), dp(6))
            },
            matchWidth()
        )

        val detailsScroll = ScrollView(this).apply {
            isFillViewport = false
            setBackground(rounded(raisedSurface, surfaceBorder, 8))
            setPadding(dp(12), dp(12), dp(12), dp(12))
            clipToPadding = false
        }
        val detailsText = TextView(this).apply {
            text = reportText
            textSize = 11f
            setTextColor(primaryText)
            typeface = Typeface.MONOSPACE
            setTextIsSelectable(true)
            textDirection = View.TEXT_DIRECTION_LTR
            setLineSpacing(dp(4).toFloat(), 1f)
            gravity = Gravity.START
        }
        detailsScroll.addView(
            detailsText,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT
            )
        )
        root.addView(
            detailsScroll,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
        )

        root.addView(spacer(16))
        val actions = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            layoutDirection = View.LAYOUT_DIRECTION_LOCALE
        }
        val copyButton = actionButton(
            text("نسخ سجلات Logcat", "Copy Logcat logs"),
            surface,
            surfaceBorder,
            primaryText
        ) { copyLogs() }
        val restartButton = actionButton(
            text("إعادة فتح البرنامج", "Restart app"),
            accent,
            accent,
            if (accentKey == "yellow") Color.rgb(15, 23, 42) else Color.WHITE
        ) { restartApplication() }

        val copyParams = LinearLayout.LayoutParams(0, dp(48), 1f).apply {
            marginEnd = dp(6)
        }
        val restartParams = LinearLayout.LayoutParams(0, dp(48), 1f).apply {
            marginStart = dp(6)
        }
        actions.addView(copyButton, copyParams)
        actions.addView(restartButton, restartParams)
        root.addView(actions, matchWidth())

        setContentView(root)
        ViewCompat.requestApplyInsets(root)
    }

    private fun exceptionSummary(): Pair<String, String> {
        val errorLine = reportText.lineSequence()
            .firstOrNull { it.trim().startsWith("Error:") }
            ?: return "" to ""
        val detail = errorLine.substringAfter("Error:").trim()
        val separator = detail.indexOf(':')
        return if (separator > 0) {
            detail.substring(0, separator).trim() to detail.substring(separator + 1).trim()
        } else {
            detail to ""
        }
    }

    private fun copyLogs() {
        Toast.makeText(
            this,
            text("جارٍ جمع سجلات Logcat…", "Collecting Logcat logs…"),
            Toast.LENGTH_SHORT
        ).show()

        Thread {
            val logcat = try {
                val process = ProcessBuilder(
                    "logcat", "-d", "-v", "threadtime", "-t", "1500"
                ).redirectErrorStream(true).start()
                val output = process.inputStream.bufferedReader().use { it.readText() }
                if (!process.waitFor(3, TimeUnit.SECONDS)) process.destroyForcibly()
                output.takeLast(500 * 1024)
            } catch (error: Exception) {
                "Logcat unavailable: " + error.javaClass.simpleName + ": " + (error.message ?: "")
            }

            val combined = buildString {
                appendLine("========== WIFI CARD CRASH REPORT ==========")
                appendLine(reportText)
                appendLine()
                appendLine("========== ANDROID LOGCAT (last 1500 lines) ==========")
                append(WifiCardApplication.sanitizeCrashReport(logcat))
            }.takeLast(600 * 1024)

            runOnUiThread {
                try {
                    val clipboard = getSystemService(CLIPBOARD_SERVICE) as ClipboardManager
                    clipboard.setPrimaryClip(
                        ClipData.newPlainText("WiFi Card crash logs", combined)
                    )
                    Toast.makeText(
                        this,
                        text("تم نسخ سجلات التشخيص", "Diagnostic logs copied"),
                        Toast.LENGTH_LONG
                    ).show()
                } catch (_: Exception) {
                    Toast.makeText(
                        this,
                        text("تعذر نسخ السجلات", "Could not copy logs"),
                        Toast.LENGTH_LONG
                    ).show()
                }
            }
        }.start()
    }

    private fun restartApplication() {
        if (restartInProgress) return
        restartInProgress = true

        val reportFile = File(filesDir, WifiCardApplication.CRASH_REPORT_FILE)
        val savedReport = try {
            reportFile.takeIf { it.isFile }?.readText(Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }

        Toast.makeText(
            this,
            text("جارٍ إنهاء واجهة Flutter السابقة بأمان…", "Safely closing the previous Flutter screen…"),
            Toast.LENGTH_SHORT
        ).show()

        Thread {
            val requestFile = File(filesDir, CRASH_RESTART_REQUEST_FILE)
            val ackFile = File(filesDir, CRASH_RESTART_ACK_FILE)
            val activeFile = File(filesDir, MAIN_ACTIVITY_ACTIVE_FILE)

            try {
                val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                val activePid = try {
                    activeFile.takeIf { it.isFile }?.readText(Charsets.UTF_8)?.trim()?.toIntOrNull()
                } catch (_: Exception) {
                    null
                }
                val activeMainProcess = activePid != null &&
                    activityManager.runningAppProcesses?.any { process ->
                        process.pid == activePid && process.processName == packageName
                    } == true

                val mainActivityName = MainActivity::class.java.name
                val gateActivityName = CrashGateActivity::class.java.name
                val existingAppTask = activityManager.appTasks.firstOrNull { appTask ->
                    val taskInfo = appTask.taskInfo
                    val baseName = taskInfo.baseActivity?.className
                    val topName = taskInfo.topActivity?.className
                    baseName == mainActivityName ||
                        topName == mainActivityName ||
                        baseName == gateActivityName ||
                        topName == gateActivityName
                }

                if (activeMainProcess && existingAppTask == null) {
                    throw IllegalStateException(
                        "Android reports an active Flutter host but did not expose its task for safe restart."
                    )
                }

                if (existingAppTask != null) {
                    val restartToken = if (activeMainProcess) UUID.randomUUID().toString() else null
                    if (restartToken != null) {
                        ackFile.delete()
                        FileOutputStream(requestFile, false).use { output ->
                            output.write(restartToken.toByteArray(Charsets.UTF_8))
                            output.fd.sync()
                        }
                    }

                    // Remove the old task first. Do not launch another Flutter
                    // Activity until the previous FragmentManager has detached it.
                    existingAppTask.finishAndRemoveTask()

                    if (restartToken != null &&
                        !waitForMainActivityDetach(ackFile, restartToken, 10_000L)
                    ) {
                        throw IllegalStateException(
                            "The previous Flutter screen did not confirm that it detached safely."
                        )
                    }
                }

                // The old task is gone (or the main process had already died).
                // Clearing the report lets CrashGateActivity start the real app.
                reportFile.delete()
                requestFile.delete()
                ackFile.delete()
                activeFile.delete()

                val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
                    ?: throw IllegalStateException("App launch activity is unavailable.")
                launchIntent.addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP
                )
                startActivity(launchIntent)
                runOnUiThread { finish() }
            } catch (error: Exception) {
                if (!savedReport.isNullOrBlank()) {
                    try {
                        reportFile.writeText(savedReport, Charsets.UTF_8)
                    } catch (_: Exception) {
                        // Keep the original restart failure as the primary error.
                    }
                }
                requestFile.delete()
                ackFile.delete()
                runOnUiThread {
                    restartInProgress = false
                    Toast.makeText(
                        this,
                        text(
                            "تعذرت إعادة تشغيل التطبيق بأمان: " + (error.message ?: ""),
                            "Safe restart failed: " + (error.message ?: "")
                        ),
                        Toast.LENGTH_LONG
                    ).show()
                }
            }
        }.start()
    }

    private fun waitForMainActivityDetach(
        ackFile: File,
        token: String,
        timeoutMs: Long
    ): Boolean {
        val deadline = SystemClock.uptimeMillis() + timeoutMs
        while (SystemClock.uptimeMillis() < deadline) {
            val acknowledged = try {
                ackFile.isFile && ackFile.readText(Charsets.UTF_8).trim() == token
            } catch (_: Exception) {
                false
            }
            if (acknowledged) return true
            SystemClock.sleep(40L)
        }
        return try {
            ackFile.isFile && ackFile.readText(Charsets.UTF_8).trim() == token
        } catch (_: Exception) {
            false
        }
    }

    private fun actionButton(
        title: String,
        fill: Int,
        stroke: Int,
        foreground: Int,
        onClick: () -> Unit
    ) = Button(this).apply {
        text = title
        isAllCaps = false
        textSize = 14f
        typeface = Typeface.DEFAULT_BOLD
        setTextColor(foreground)
        setPadding(dp(8), 0, dp(8), 0)
        setBackground(rounded(fill, stroke, 8))
        setOnClickListener { onClick() }
    }

    private fun accentColor(key: String): Int = when (key) {
        "red" -> Color.rgb(229, 57, 53)
        "purple" -> Color.rgb(94, 53, 177)
        "yellow" -> Color.rgb(251, 192, 45)
        "green" -> Color.rgb(46, 125, 50)
        else -> Color.rgb(25, 118, 210)
    }

    private fun text(arabic: String, english: String): String =
        if (resources.configuration.locales[0].language == "ar") arabic else english

    private fun rounded(fill: Int, stroke: Int, radiusDp: Int) =
        GradientDrawable().apply {
            setColor(fill)
            cornerRadius = dp(radiusDp).toFloat()
            setStroke(dp(1), stroke)
        }

    private fun label(value: String, size: Float, color: Int, bold: Boolean) =
        TextView(this).apply {
            text = value
            textSize = size
            setTextColor(color)
            if (bold) typeface = Typeface.DEFAULT_BOLD
        }

    private fun spacer(heightDp: Int) = View(this).apply {
        layoutParams = LinearLayout.LayoutParams(1, dp(heightDp))
    }

    private fun matchWidth() = LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT
    )

    private fun dp(value: Int): Int =
        (value * resources.displayMetrics.density + 0.5f).toInt()

    companion object {
        private const val EXTRA_LAUNCH_TOKEN = "wifi_card_recovery_launch_token"
        private const val VISIBLE_ACK_FILE = "wifi_card_recovery_visible_ack.txt"
        private const val MAIN_ACTIVITY_ACTIVE_FILE = "wifi_card_main_activity_active.txt"
        private const val CRASH_RESTART_REQUEST_FILE = "wifi_card_crash_restart_request.txt"
        private const val CRASH_RESTART_ACK_FILE = "wifi_card_crash_restart_ack.txt"

        /**
         * Start the isolated screen and wait until Android has actually resumed
         * it. This is stronger than treating startActivity() returning as proof
         * that the user can already see the recovery UI.
         */
        fun launch(context: Context, waitUntilVisible: Boolean = true): Boolean {
            val token = UUID.randomUUID().toString()
            val intent = Intent(context, CrashRecoveryActivity::class.java).apply {
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TASK or
                        Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS
                )
                putExtra(EXTRA_LAUNCH_TOKEN, token)
            }

            val startedDirectly = try {
                context.startActivity(intent)
                true
            } catch (error: Throwable) {
                android.util.Log.w("WiFiCardRecovery", "Direct recovery launch failed", error)
                false
            }

            if (!waitUntilVisible) return startedDirectly
            if (startedDirectly && waitForVisibility(context, token, 2_500L)) return true

            return try {
                val pendingIntent = PendingIntent.getActivity(
                    context,
                    token.hashCode(),
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                pendingIntent.send()
                waitForVisibility(context, token, 3_500L)
            } catch (error: Throwable) {
                android.util.Log.e("WiFiCardRecovery", "PendingIntent recovery launch failed", error)
                false
            }
        }

        private fun waitForVisibility(context: Context, token: String, timeoutMs: Long): Boolean {
            val ackFile = File(context.filesDir, VISIBLE_ACK_FILE)
            val deadline = SystemClock.uptimeMillis() + timeoutMs
            while (SystemClock.uptimeMillis() < deadline) {
                val visible = try {
                    ackFile.isFile && ackFile.readText(Charsets.UTF_8) == token
                } catch (_: Exception) {
                    false
                }
                if (visible) return true
                SystemClock.sleep(40L)
            }
            return try {
                ackFile.isFile && ackFile.readText(Charsets.UTF_8) == token
            } catch (_: Exception) {
                false
            }
        }
    }
}