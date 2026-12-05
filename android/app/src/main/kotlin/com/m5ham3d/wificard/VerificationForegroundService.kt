package com.m5ham3d.wificard

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import io.flutter.plugin.common.EventChannel

class VerificationForegroundService : Service() {
    companion object {
        const val ACTION_START = "com.m5ham3d.wificard.VERIFICATION_START"
        const val ACTION_PAUSE = "com.m5ham3d.wificard.VERIFICATION_PAUSE"
        const val ACTION_RESUME = "com.m5ham3d.wificard.VERIFICATION_RESUME"
        const val ACTION_CANCEL = "com.m5ham3d.wificard.VERIFICATION_CANCEL"
        const val ACTION_STOP = "com.m5ham3d.wificard.VERIFICATION_STOP"

        const val EXTRA_SESSION_ID = "session_id"
        const val EXTRA_TOTAL_ITEMS = "total_items"

        private const val CHANNEL_ID = "wifi_card_verification"
        private const val CHANNEL_NAME = "Verification session"
        private const val NOTIFICATION_ID = 7341
        private const val PREFS = "wifi_card_foreground_session"
        private const val KEY_PENDING_COMMAND = "pending_command"
        private const val KEY_SESSION_ID = "session_id"
        private const val KEY_TITLE = "title"
        private const val KEY_STATUS = "status"
        private const val KEY_COMPLETED = "completed"
        private const val KEY_TOTAL = "total"
        private const val KEY_INTERRUPTED_BODY = "interruptedBody"
        private const val KEY_PAUSED_TEXT = "pausedText"
        private const val KEY_WAITING_TEXT = "waitingText"
        private const val KEY_RUNNING_TEXT = "runningText"
        private const val KEY_CANCELLING_TEXT = "cancellingText"
        private const val KEY_COMPLETED_TEXT = "completedText"
        private const val KEY_INTERRUPTED_TEXT = "interruptedText"
        private const val KEY_PAUSE_ACTION = "pauseAction"
        private const val KEY_RESUME_ACTION = "resumeAction"
        private const val KEY_CANCEL_ACTION = "cancelAction"
        private const val KEY_DISMISS_ACTION = "dismissAction"

        @Volatile
        private var runningInstance: VerificationForegroundService? = null

        @Volatile
        private var commandSink: EventChannel.EventSink? = null

        @Synchronized
        fun setCommandSink(sink: EventChannel.EventSink?) {
            commandSink = sink
        }

        @Synchronized
        fun publishCommand(context: Context, command: String) {
            val sink = commandSink
            if (sink != null) {
                sink.success(command)
            } else {
                context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    .edit()
                    .putString(KEY_PENDING_COMMAND, command)
                    .commit()
            }
        }

        @Synchronized
        fun flushPendingCommand(context: Context) {
            val sink = commandSink ?: return
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val command = prefs.getString(KEY_PENDING_COMMAND, null) ?: return
            sink.success(command)
            prefs.edit().remove(KEY_PENDING_COMMAND).commit()
        }

        fun updateIfRunning(values: Map<*, *>): Boolean {
            val service = runningInstance ?: return false
            service.updateFromValues(values)
            return true
        }
    }

    private val prefs by lazy {
        getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    }

    private var isForeground = false

    override fun onCreate() {
        super.onCreate()
        runningInstance = this
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> startSession(intent)
            ACTION_PAUSE -> {
                persistStatus("paused")
                publishCommand(this, "pause")
                showUpdatedNotification()
            }
            ACTION_RESUME -> {
                persistStatus("running")
                publishCommand(this, "resume")
                showUpdatedNotification()
            }
            ACTION_CANCEL -> {
                persistStatus("cancelling")
                publishCommand(this, "cancel")
                showUpdatedNotification()
            }
            ACTION_STOP -> {
                clearSession()
                stopForeground(true)
                stopSelf(startId)
                return START_NOT_STICKY
            }
            null -> restoreInterruptedSession()
            else -> showUpdatedNotification()
        }
        return START_STICKY
    }

    private fun startSession(intent: Intent) {
        prefs.edit()
            .putString(KEY_SESSION_ID, intent.getStringExtra(EXTRA_SESSION_ID).orEmpty())
            .putString(KEY_TITLE, intent.getStringExtra(KEY_TITLE) ?: "Wi-Fi Card")
            .putString(KEY_STATUS, intent.getStringExtra(KEY_RUNNING_TEXT) ?: "Session running")
            .putInt(KEY_COMPLETED, 0)
            .putInt(KEY_TOTAL, intent.getIntExtra(EXTRA_TOTAL_ITEMS, 0))
            .putString(KEY_RUNNING_TEXT, intent.getStringExtra(KEY_RUNNING_TEXT) ?: "Session running")
            .putString(KEY_PAUSED_TEXT, intent.getStringExtra(KEY_PAUSED_TEXT) ?: "Paused")
            .putString(KEY_WAITING_TEXT, intent.getStringExtra(KEY_WAITING_TEXT) ?: "Waiting for Wi-Fi")
            .putString(KEY_CANCELLING_TEXT, intent.getStringExtra(KEY_CANCELLING_TEXT) ?: "Cancelling")
            .putString(KEY_COMPLETED_TEXT, intent.getStringExtra(KEY_COMPLETED_TEXT) ?: "Completed")
            .putString(KEY_INTERRUPTED_TEXT, intent.getStringExtra(KEY_INTERRUPTED_TEXT) ?: "Session interrupted")
            .putString(KEY_INTERRUPTED_BODY, intent.getStringExtra(KEY_INTERRUPTED_BODY) ?: "Open the app to review saved results.")
            .putString(KEY_PAUSE_ACTION, intent.getStringExtra(KEY_PAUSE_ACTION) ?: "Pause")
            .putString(KEY_RESUME_ACTION, intent.getStringExtra(KEY_RESUME_ACTION) ?: "Resume")
            .putString(KEY_CANCEL_ACTION, intent.getStringExtra(KEY_CANCEL_ACTION) ?: "Cancel")
            .putString(KEY_DISMISS_ACTION, intent.getStringExtra(KEY_DISMISS_ACTION) ?: "Dismiss")
            .putString("state", "running")
            .commit()
        showAsForeground()
    }

    private fun updateFromValues(values: Map<*, *>) {
        val statusText = values["statusText"] as? String
        val completed = (values["completedItems"] as? Number)?.toInt()
        val total = (values["totalItems"] as? Number)?.toInt()
        val state = values["state"] as? String
        val editor = prefs.edit()
        if (statusText != null) editor.putString(KEY_STATUS, statusText)
        if (completed != null) editor.putInt(KEY_COMPLETED, completed.coerceAtLeast(0))
        if (total != null) editor.putInt(KEY_TOTAL, total.coerceAtLeast(0))
        if (state != null) editor.putString("state", state)
        editor.commit()
        showUpdatedNotification()
    }

    private fun persistStatus(state: String) {
        val statusText = when (state) {
            "paused" -> prefs.getString(KEY_PAUSED_TEXT, "Paused")
            "cancelling" -> prefs.getString(KEY_CANCELLING_TEXT, "Cancelling")
            else -> prefs.getString(KEY_RUNNING_TEXT, "Running")
        }
        prefs.edit()
            .putString("state", state)
            .putString(KEY_STATUS, statusText)
            .commit()
    }

    private fun restoreInterruptedSession() {
        val sessionId = prefs.getString(KEY_SESSION_ID, null)
        if (sessionId.isNullOrBlank()) {
            stopSelf()
            return
        }
        prefs.edit()
            .putString("state", "interrupted")
            .putString(KEY_STATUS, prefs.getString(KEY_INTERRUPTED_TEXT, "Session interrupted"))
            .commit()
        showAsForeground()
    }

    private fun clearSession() {
        prefs.edit().clear().commit()
    }

    private fun showAsForeground() {
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        isForeground = true
    }

    private fun showUpdatedNotification() {
        val notification = buildNotification()
        if (!isForeground) {
            showAsForeground()
        } else {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(NOTIFICATION_ID, notification)
        }
    }

    private fun buildNotification(): Notification {
        val state = prefs.getString("state", "running") ?: "running"
        val title = prefs.getString(KEY_TITLE, "Wi-Fi Card") ?: "Wi-Fi Card"
        val status = prefs.getString(KEY_STATUS, "Session running") ?: "Session running"
        val completed = prefs.getInt(KEY_COMPLETED, 0).coerceAtLeast(0)
        val total = prefs.getInt(KEY_TOTAL, 0).coerceAtLeast(0)
        val interrupted = state == "interrupted"
        val progressText = if (total > 0) "$completed / $total" else ""
        val content = if (interrupted) {
            prefs.getString(KEY_INTERRUPTED_BODY, "Open the app to review saved results.")
                ?: "Open the app to review saved results."
        } else if (progressText.isNotEmpty()) {
            "$status · $progressText"
        } else {
            status
        }

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        builder
            .setSmallIcon(android.R.drawable.stat_sys_upload)
            .setContentTitle(title)
            .setContentText(content)
            .setStyle(Notification.BigTextStyle().bigText(content))
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setOnlyAlertOnce(true)
            .setOngoing(!interrupted)
            .setContentIntent(openAppPendingIntent())

        if (!interrupted && total > 0) {
            builder.setProgress(total, completed.coerceAtMost(total), false)
        }

        if (interrupted) {
            builder.addAction(
                Notification.Action.Builder(
                    android.R.drawable.ic_menu_close_clear_cancel,
                    prefs.getString(KEY_DISMISS_ACTION, "Dismiss"),
                    servicePendingIntent(ACTION_STOP, 7344)
                ).build()
            )
        } else {
            val paused = state == "paused" || state == "waitingForWifi"
            val action = if (paused) ACTION_RESUME else ACTION_PAUSE
            val actionLabel = if (paused) {
                prefs.getString(KEY_RESUME_ACTION, "Resume")
            } else {
                prefs.getString(KEY_PAUSE_ACTION, "Pause")
            }
            val actionIcon = if (paused) android.R.drawable.ic_media_play
                else android.R.drawable.ic_media_pause
            builder.addAction(
                Notification.Action.Builder(
                    actionIcon,
                    actionLabel,
                    servicePendingIntent(action, if (paused) 7342 else 7343)
                ).build()
            )
            builder.addAction(
                Notification.Action.Builder(
                    android.R.drawable.ic_menu_close_clear_cancel,
                    prefs.getString(KEY_CANCEL_ACTION, "Cancel"),
                    servicePendingIntent(ACTION_CANCEL, 7345)
                ).build()
            )
        }
        return builder.build()
    }

    private fun openAppPendingIntent(): PendingIntent {
        val intent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        return PendingIntent.getActivity(
            this,
            7340,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun servicePendingIntent(action: String, requestCode: Int): PendingIntent {
        val intent = Intent(this, VerificationForegroundService::class.java).apply {
            this.action = action
        }
        return PendingIntent.getService(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            CHANNEL_NAME,
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Progress and controls for an active authorized verification session"
            setShowBadge(false)
        }
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.createNotificationChannel(channel)
    }

    override fun onDestroy() {
        if (runningInstance === this) runningInstance = null
        clearSession()
        if (isForeground) {
            stopForeground(true)
            isForeground = false
        }
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
