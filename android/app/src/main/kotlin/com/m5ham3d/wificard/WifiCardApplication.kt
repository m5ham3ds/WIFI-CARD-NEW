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
                true
            } catch (_: Throwable) {
                false
            }

            if (launched) {
                // Give Android time to dispatch the isolated recovery Activity,
                // then terminate only the crashed application process.
                try {
                    Thread.sleep(350L)
                } catch (_: InterruptedException) {
                    Thread.currentThread().interrupt()
                }
                Process.killProcess(Process.myPid())
                kotlin.system.exitProcess(10)
            } else {
                terminateProcess(previousHandler, thread, throwable)
            }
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
            appendLine("App version: ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})")
            appendLine("Android: ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
            appendLine("Device: ${Build.MANUFACTURER} ${Build.MODEL}")
            appendLine("Error: ${throwable.javaClass.name}: ${throwable.message}")
            appendLine()
            append(stack)
        }.let(::sanitizeReport).take(256 * 1024)
    }

    private fun persistCrashReport(report: String) {
        val file = File(filesDir, CRASH_REPORT_FILE)
        FileOutputStream(file, false).use { output ->
            output.write(report.toByteArray(Charsets.UTF_8))
            output.fd.sync()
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

            preferences.edit()
                .putLong(KEY_LAST_REPORTED_EXIT, previousCrash.timestamp)
                .apply()
        } catch (_: Exception) {
            // Crash detection must never prevent Android from launching the app.
        }
    }

    private fun currentProcessName(): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) return getProcessName()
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
        const val CRASH_REPORT_FILE = "wifi_card_crash_report.txt"
        const val CRASH_PREFERENCES_FILE = "wifi_card_crash_preferences"
        private const val KEY_LAST_REPORTED_EXIT = "last_reported_exit_timestamp"
        private val handlingCrash = AtomicBoolean(false)
    }
}
