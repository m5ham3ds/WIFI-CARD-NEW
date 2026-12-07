package com.m5ham3d.wificard

import android.app.ActivityManager
import android.app.Application
import android.app.ApplicationExitInfo
import android.os.Build
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class WifiCardApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        recoverPreviousProcessCrash()
        val previousHandler = Thread.getDefaultUncaughtExceptionHandler()

        Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
            try {
                val stack = StringWriter().also { writer ->
                    throwable.printStackTrace(PrintWriter(writer))
                }.toString()
                val timestamp = SimpleDateFormat(
                    "yyyy-MM-dd HH:mm:ss.SSS",
                    Locale.US
                ).format(Date())
                val report = buildString {
                    appendLine("WiFi Card native crash report")
                    appendLine("Captured: $timestamp")
                    appendLine("Thread: ${thread.name}")
                    appendLine("Error: ${throwable.javaClass.name}: ${throwable.message}")
                    appendLine()
                    append(stack)
                }.take(256 * 1024)
                File(filesDir, CRASH_REPORT_FILE).writeText(report, Charsets.UTF_8)
            } catch (_: Throwable) {
                // Never allow crash-report persistence to replace the original crash.
            }

            if (previousHandler != null) {
                previousHandler.uncaughtException(thread, throwable)
            } else {
                android.os.Process.killProcess(android.os.Process.myPid())
                kotlin.system.exitProcess(10)
            }
        }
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
                            ApplicationExitInfo.REASON_ANR
                        )
                }
                .maxByOrNull { it.timestamp }
                ?: return

            val reportFile = File(filesDir, CRASH_REPORT_FILE)
            if (!reportFile.exists()) {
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
                }.take(256 * 1024)
                reportFile.writeText(report, Charsets.UTF_8)
            }

            preferences.edit()
                .putLong(KEY_LAST_REPORTED_EXIT, previousCrash.timestamp)
                .apply()
        } catch (_: Exception) {
            // Crash detection must never prevent Android from launching the app.
        }
    }

    companion object {
        const val CRASH_REPORT_FILE = "wifi_card_crash_report.txt"
        const val CRASH_PREFERENCES_FILE = "wifi_card_crash_preferences"
        private const val KEY_LAST_REPORTED_EXIT = "last_reported_exit_timestamp"
    }
}
