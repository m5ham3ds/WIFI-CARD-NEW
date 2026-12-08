package com.m5ham3d.wificard

import android.app.ActivityManager
import android.app.Application
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import android.os.Process
import java.io.File
import java.io.FileOutputStream
import java.io.PrintWriter
import java.io.StringWriter
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean

class WifiCardApplication : Application() {
    override fun onCreate() {
        super.onCreate()

        // The recovery UI lives in :crash. Never initialize the main-process
        // crash detector/handler again inside that isolated process.
        if (currentProcessName().endsWith(":crash")) return

        recoverPreviousProcessCrash()
        val previousHandler = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
            if (!handlingCrash.compareAndSet(false, true)) {
                terminateProcess(previousHandler, thread, throwable)
                return@setDefaultUncaughtExceptionHandler
            }

            val launched = try {
                val report = buildNativeCrashReport(thread, throwable)
                persistCrashReport(report)
                CrashRecoveryActivity.launch(this)
            } catch (_: Throwable) {
                false
            }

            // The native crash UI runs in :crash. This process is about to
            // terminate, so remove MainActivity's active marker before the user
            // later requests a restart from the separate recovery process.
            try {
                File(filesDir, MAIN_ACTIVITY_ACTIVE_FILE).delete()
            } catch (markerError: Exception) {
                android.util.Log.w(
                    "WiFiCard",
                    "Could not clear the MainActivity marker during crash shutdown.",
                    markerError
                )
            }

            if (launched) {
                // launch() returns true only after the isolated recovery Activity
                // has reached onResume and acknowledged that it is visible.
                // The main Flutter process can now be terminated immediately.
                Process.killProcess(Process.myPid())
                kotlin.system.exitProcess(10)
            } else {
                terminateProcess(previousHandler, thread, throwable)
            }
        }
    }


    private fun appVersionInfo(): String {
        return try {
            val packageInfo = packageManager.getPackageInfo(packageName, 0)
            val versionCode = androidx.core.content.pm.PackageInfoCompat.getLongVersionCode(packageInfo)
            (packageInfo.versionName ?: "unknown") + " (" + versionCode + ")"
        } catch (_: Exception) {
            "unknown"
        }
    }

    private fun buildNativeCrashReport(thread: Thread, throwable: Throwable): String {
        val stack = StringWriter().also { writer ->
            throwable.printStackTrace(PrintWriter(writer))
        }.toString()
        val timestamp = SimpleDateFormat(
            "yyyy-MM-dd HH:mm:ss.SSS",
            Locale.US
        ).format(Date())
        return buildString {
            appendLine("WiFi Card native crash report")
            appendLine("Captured: $timestamp")
            appendLine("Thread: ${thread.name}")
            appendLine("App version: " + appVersionInfo())
            appendLine("Android: ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
            appendLine("Device: ${Build.MANUFACTURER} ${Build.MODEL}")
            appendLine("Error: ${throwable.javaClass.name}: ${throwable.message}")
            appendLine()
            append(stack)
        }.let(::sanitizeReport).take(256 * 1024)
    }

    private fun persistCrashReport(report: String) {
        persistCrashReport(this, report)
    }

    private fun recoverPreviousProcessCrash() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        try {
            val preferences = getSharedPreferences(CRASH_PREFERENCES_FILE, MODE_PRIVATE)
            val lastReportedTimestamp = preferences.getLong(KEY_LAST_REPORTED_EXIT, 0L)
            val manager = getSystemService(ACTIVITY_SERVICE) as? ActivityManager ?: return
            val previousCrash = manager
                .getHistoricalProcessExitReasons(packageName, 0, 10)
                .filter { info ->
                    info.timestamp > lastReportedTimestamp &&
                        info.reason in setOf(
                            ApplicationExitInfo.REASON_CRASH,
                            ApplicationExitInfo.REASON_CRASH_NATIVE,
                            ApplicationExitInfo.REASON_ANR,
                            ApplicationExitInfo.REASON_INITIALIZATION_FAILURE
                        )
                }
                .maxByOrNull { it.timestamp }
                ?: return

            val reportFile = File(filesDir, CRASH_REPORT_FILE)
            if (!reportFile.exists() || reportFile.length() == 0L) {
                val nativeTrace = try {
                    previousCrash.traceInputStream
                        ?.bufferedReader(Charsets.UTF_8)
                        ?.use { it.readText().take(120 * 1024) }
                        .orEmpty()
                } catch (_: Exception) {
                    ""
                }
                val reason = when (previousCrash.reason) {
                    ApplicationExitInfo.REASON_CRASH_NATIVE -> "Native crash"
                    ApplicationExitInfo.REASON_ANR -> "Application not responding (ANR)"
                    else -> "Uncaught application crash"
                }
                val report = buildString {
                    appendLine("WiFi Card previous process failure")
                    appendLine("Captured: ${previousCrash.timestamp}")
                    appendLine("Process: ${previousCrash.processName}")
                    appendLine("Reason: $reason")
                    appendLine("Exit status: ${previousCrash.status}")
                    appendLine("Description: ${previousCrash.description}")
                    if (nativeTrace.isNotBlank()) {
                        appendLine()
                        appendLine("Native crash trace:")
                        append(nativeTrace)
                    }
                }.let(::sanitizeReport).take(256 * 1024)
                persistCrashReport(report)
            }

            val markerAfterRecovery = preferences.getLong(KEY_LAST_REPORTED_EXIT, 0L)
            if (previousCrash.timestamp > markerAfterRecovery) {
                preferences.edit()
                    .putLong(KEY_LAST_REPORTED_EXIT, previousCrash.timestamp)
                    .commit()
            }
        } catch (_: Exception) {
            // Crash detection must never prevent Android from launching the app.
        }
    }

    private fun currentProcessName(): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) return Application.getProcessName()
        val pid = Process.myPid()
        val manager = getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        return manager?.runningAppProcesses
            ?.firstOrNull { it.pid == pid }
            ?.processName ?: packageName
    }

    private fun terminateProcess(
        previousHandler: Thread.UncaughtExceptionHandler?,
        thread: Thread,
        throwable: Throwable
    ) {
        if (previousHandler != null) {
            previousHandler.uncaughtException(thread, throwable)
        } else {
            Process.killProcess(Process.myPid())
            kotlin.system.exitProcess(10)
        }
    }

    private fun sanitizeReport(value: String): String {
        var safe = value
        val sensitiveValue = Regex(
            """(?i)\b(password|passwd|pwd|token|secret|api[_-]?key|authorization)\b\s*[:=]\s*([^\s,;'"&>]+)"""
        )
        safe = sensitiveValue.replace(safe) { "${it.groupValues[1]}=***" }
        val urlCredentials = Regex(
            """(?i)([?&](?:username|user|password|passwd|pwd|token|pin|card|cardcode)=)([^&\s]+)"""
        )
        safe = urlCredentials.replace(safe) { "${it.groupValues[1]}***" }
        return safe
    }

    companion object {
        const val MAIN_ACTIVITY_ACTIVE_FILE = "wifi_card_main_activity_active.txt"
        const val CRASH_REPORT_FILE = "wifi_card_crash_report.txt"
        const val CRASH_PREFERENCES_FILE = "wifi_card_crash_preferences"
        private const val KEY_LAST_REPORTED_EXIT = "last_reported_exit_timestamp"
        private val handlingCrash = AtomicBoolean(false)

        /**
         * Shared synchronous persistence for Java/Kotlin and Flutter failures.
         * The small timestamp guard prevents the just-handled process exit from
         * being rediscovered as a second crash after the user restarts the app.
         */
        fun persistCrashReport(context: Context, report: String) {
            val safeReport = sanitizeCrashReport(report).take(256 * 1024)
            val file = File(context.filesDir, CRASH_REPORT_FILE)
            FileOutputStream(file, false).use { output ->
                output.write(safeReport.toByteArray(Charsets.UTF_8))
                output.fd.sync()
            }
            context.getSharedPreferences(CRASH_PREFERENCES_FILE, Context.MODE_PRIVATE)
                .edit()
                .putLong(KEY_LAST_REPORTED_EXIT, System.currentTimeMillis() + 5_000L)
                .commit()
        }

        fun sanitizeCrashReport(value: String): String {
            var safe = value
            val secret = Regex(
                """(?i)\b(password|passwd|pwd|pass|secret|token|salt|md5_salt|api[_-]?key|authorization)\b\s*[:=]\s*([^\s,;'"&>]+)"""
            )
            safe = secret.replace(safe) { "${it.groupValues[1]}=***" }

            val identity = Regex(
                """(?i)\b(card|cardcode|card_code|cardval|card_val|user|username|uname|pin)\b\s*[:=]\s*([^\s,;'"&>]+)"""
            )
            safe = identity.replace(safe) { "${it.groupValues[1]}=***" }

            val urlValues = Regex(
                """(?i)([?&](?:username|uname|password|passwd|pwd|pin|card|cardcode|card_code|token)=)([^&\s]+)"""
            )
            safe = urlValues.replace(safe) { "${it.groupValues[1]}***" }

            safe = Regex("""(?i)hexMD5\s*\([^)]*\)""")
                .replace(safe, "hexMD5(***)")
            return safe
        }
    }
}
