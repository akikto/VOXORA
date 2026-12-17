package com.voxora.voxora

import android.app.NotificationChannel
import android.app.NotificationManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createIncomingCallChannel()
    }

    override fun onResume() {
        super.onResume()
        // The app itself shows the call now, so the notification can go.
        getSystemService(NotificationManager::class.java)?.cancelAll()
    }

    /**
     * Incoming calls use the phone's own ringtone. The same id is used in
     * AndroidManifest.xml and in supabase/functions/push-incoming/core.ts.
     * Android keeps the sound of a channel for ever once it has been made, so
     * a later change needs a new id in all three places.
     */
    private fun createIncomingCallChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            "incoming_calls",
            getString(R.string.incoming_calls_channel),
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            setSound(
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 800, 600, 800, 600, 800)
        }
        getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
    }
}
