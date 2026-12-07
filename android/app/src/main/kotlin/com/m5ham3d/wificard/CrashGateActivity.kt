package com.m5ham3d.wificard

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import java.io.File

/**
 * Plain Android entry gate. It runs before Flutter is initialized, so a
 * pending crash report can be displayed without creating a FlutterEngine.
 */
class CrashGateActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val reportFile = File(filesDir, WifiCardApplication.CRASH_REPORT_FILE)
        val hasPendingReport = reportFile.isFile && reportFile.length() > 0L

        if (hasPendingReport) {
            if (!CrashRecoveryActivity.launch(this)) {
                openMainActivity()
            }
        } else {
            openMainActivity()
        }
        finish()
    }

    private fun openMainActivity() {
        startActivity(
            Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            }
        )
    }
}
