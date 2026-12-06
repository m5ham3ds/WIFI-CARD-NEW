package com.m5ham3d.wificard.engine

import android.util.Log

/**
 * Redacts voucher-like values before engine diagnostics reach Logcat.
 * Error messages are sanitized too; raw throwable stack traces are omitted.
 */
internal object LegacyLog {
    private const val TAG = "WiFiCardLegacyTest"
    private val tokenPattern = Regex("(?<![A-Za-z0-9])[A-Za-z0-9_-]{7,}(?![A-Za-z0-9])")

    private fun safe(value: String): String =
        tokenPattern.replace(value) { "[redacted]" }

    fun d(message: String) { Log.d(TAG, safe(message)) }
    fun i(message: String) { Log.i(TAG, safe(message)) }
    fun w(message: String) { Log.w(TAG, safe(message)) }
    fun e(message: String) { Log.e(TAG, safe(message)) }
    fun w(error: Throwable?, message: String) {
        Log.w(TAG, safe(message + (error?.message?.let { ": " + it } ?: "")))
    }
    fun e(error: Throwable?, message: String) {
        Log.e(TAG, safe(message + (error?.message?.let { ": " + it } ?: "")))
    }
}
