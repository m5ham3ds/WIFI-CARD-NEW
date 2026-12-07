package com.m5ham3d.wificard

import android.app.Application
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class WifiCardApplication : Application() {
    override fun onCreate() {
        super.onCreate()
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

    companion object {
        const val CRASH_REPORT_FILE = "wifi_card_crash_report.txt"
        const val CRASH_PREFERENCES_FILE = "wifi_card_crash_preferences"
    }
}
