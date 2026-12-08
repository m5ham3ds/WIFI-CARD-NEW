package com.m5ham3d.wificard

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Restores the progress notification when Android System UI dismisses it
 * while the foreground test session is still preparing or running.
 */
class LegacyTestNotificationDismissedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action == LegacyVoucherTestService.ACTION_NOTIFICATION_DISMISSED) {
            LegacyVoucherTestService.restoreNotificationIfActive()
        }
    }
}
