package com.voxora.voxora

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
import android.os.PowerManager

/**
 * Keeps the microphone and the app running while a call is going on and the
 * screen is off. Android requires a notification for that; it names nobody,
 * since it can be seen on a locked phone.
 *
 * Started only while the app is on the screen and the microphone is allowed.
 * The call goes on without it when Android refuses.
 */
class CallService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = buildNotification(
            intent?.getStringExtra(TITLE) ?: "VOXORA",
            intent?.getStringExtra(TEXT) ?: "",
        )
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (e: RuntimeException) {
            // Not allowed right now, for example because the app is hidden.
            stopSelf()
            return START_NOT_STICKY
        }
        keepAwake()
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        super.onDestroy()
    }

    /** The clock and the messages of the call must not sleep with the screen. */
    private fun keepAwake() {
        if (wakeLock != null) return
        val power = getSystemService(PowerManager::class.java) ?: return
        wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "voxora:call").apply {
            setReferenceCounted(false)
            acquire(LONGEST_CALL_MS)
        }
    }

    @Suppress("DEPRECATION")
    private fun buildNotification(title: String, text: String): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            getSystemService(NotificationManager::class.java)?.createNotificationChannel(
                NotificationChannel(
                    CHANNEL,
                    getString(R.string.active_call_channel),
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
            Notification.Builder(this, CHANNEL)
        } else {
            Notification.Builder(this)
        }
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java)
                .setAction(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return builder
            .setSmallIcon(R.drawable.ic_incoming_call)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(open)
            .setCategory(Notification.CATEGORY_CALL)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .build()
    }

    companion object {
        const val NOTIFICATION_ID = 7101
        private const val CHANNEL = "active_call"
        private const val TITLE = "title"
        private const val TEXT = "text"
        private const val LONGEST_CALL_MS = 6 * 60 * 60 * 1000L

        fun start(context: Context, title: String, text: String) {
            try {
                // Not startForegroundService(): that one crashes the app when
                // Android then refuses the microphone.
                context.startService(
                    Intent(context, CallService::class.java)
                        .putExtra(TITLE, title)
                        .putExtra(TEXT, text),
                )
            } catch (e: IllegalStateException) {
                // The app is hidden. The call goes on without the service.
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, CallService::class.java))
        }
    }
}
