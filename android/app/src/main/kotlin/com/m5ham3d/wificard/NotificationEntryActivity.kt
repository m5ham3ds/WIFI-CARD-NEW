package com.m5ham3d.wificard

import android.app.Activity
import android.app.ActivityManager
import android.content.Intent
import android.os.Bundle
import android.util.Log
import java.io.File
import java.io.FileOutputStream

/**
 * Notification trampoline that deliberately does not host Flutter.
 *
 * It returns the existing MainActivity task to the foreground. Starting
 * MainActivity directly from a notification can create a second FlutterFragment
 * host while the previous Activity still owns its internal FlutterEngine.
 */
class NotificationEntryActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (intent?.action != MainActivity.ACTION_OPEN_LEGACY_TEST_NOTIFICATION) {
            finish()
            return
        }

        persistPendingNavigation()

        val existingTask = findExistingAppTask()
        if (existingTask != null) {
            try {
                // Reorder the existing task only. Never instantiate MainActivity
                // while its FlutterFragment may still be attached in the process.
                existingTask.moveToFront()
            } catch (error: Exception) {
                Log.e(TAG, "Could not move the existing app task to the foreground.", error)
            }
            finish()
            return
        }

        if (isMainActivityProcessAlive()) {
            // A live Flutter host without a visible task is not safe to duplicate.
            // Leave the one-shot navigation marker for the next normal app resume.
            Log.e(TAG, "MainActivity process is alive but its task is unavailable; avoiding a second Flutter host.")
            finish()
            return
        }

        // No prior Flutter host exists, so a normal cold launch is safe.
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        if (launchIntent != null) {
            launchIntent.addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
            )
            startActivity(launchIntent)
        } else {
            Log.e(TAG, "The launcher intent is unavailable.")
        }
        finish()
    }

    private fun persistPendingNavigation() {
        try {
            FileOutputStream(
                File(filesDir, MainActivity.PENDING_LEGACY_TEST_NAVIGATION_FILE),
                false
            ).use { output ->
                output.write("open_legacy_test".toByteArray(Charsets.UTF_8))
                output.fd.sync()
            }
        } catch (error: Exception) {
            Log.e(TAG, "Could not persist the notification navigation request.", error)
        }
    }

    private fun findExistingAppTask(): ActivityManager.AppTask? {
        val manager = getSystemService(ACTIVITY_SERVICE) as ActivityManager
        val mainActivity = MainActivity::class.java.name
        val crashGate = CrashGateActivity::class.java.name
        return manager.appTasks.firstOrNull { task ->
            val info = task.taskInfo
            info.baseActivity?.className == mainActivity ||
                info.topActivity?.className == mainActivity ||
                info.baseActivity?.className == crashGate ||
                info.topActivity?.className == crashGate
        }
    }

    private fun isMainActivityProcessAlive(): Boolean {
        val activePid = try {
            File(filesDir, MainActivity.MAIN_ACTIVITY_ACTIVE_FILE)
                .takeIf { it.isFile }
                ?.readText(Charsets.UTF_8)
                ?.trim()
                ?.toIntOrNull()
        } catch (_: Exception) {
            null
        } ?: return false

        val manager = getSystemService(ACTIVITY_SERVICE) as ActivityManager
        return manager.runningAppProcesses?.any { process ->
            process.pid == activePid && process.processName == packageName
        } == true
    }

    companion object {
        private const val TAG = "WiFiCardNotificationEntry"
    }
}
