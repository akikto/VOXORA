package com.voxora.voxora

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private companion object {
        const val CALL_PERMISSIONS_REQUEST = 7441
    }

    private lateinit var ringer: Ringer

    /** The other end is lib/phone/phone.dart. */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ringer = Ringer(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "voxora/phone")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startRinging" -> ringer.start()
                    "stopRinging" -> ringer.stop()
                    "callStarted" -> CallService.start(
                        applicationContext,
                        call.argument<String>("title") ?: "VOXORA",
                        call.argument<String>("text") ?: "",
                    )
                    "callEnded" -> {
                        CallService.stop(applicationContext)
                        // The next call, or another app, decides for itself again.
                        SoundRoute.route(applicationContext, "auto")
                    }
                    "routeSound" -> SoundRoute.route(
                        applicationContext,
                        call.argument<String>("to") ?: "auto",
                    )
                    "askForCallPermissions" -> askForCallPermissions()
                    else -> {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                }
                result.success(null)
            }
    }

    /**
     * The microphone and, on Android 12 and later, Bluetooth, in one request
     * so that Android shows them one after the other. Asked once by the app;
     * if the microphone was refused, the first call asks for it again.
     */
    private fun askForCallPermissions() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val wanted = mutableListOf(Manifest.permission.RECORD_AUDIO)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            wanted.add(Manifest.permission.BLUETOOTH_CONNECT)
        }
        val missing = wanted.filter {
            checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isEmpty()) return
        val asked = getPreferences(MODE_PRIVATE)
        if (asked.getBoolean("call_permissions_asked", false)) return
        asked.edit().putBoolean("call_permissions_asked", true).apply()
        requestPermissions(missing.toTypedArray(), CALL_PERMISSIONS_REQUEST)
    }

    override fun onDestroy() {
        // The app was closed, so the call is over on this phone.
        if (::ringer.isInitialized) ringer.stop()
        if (isFinishing) {
            CallService.stop(applicationContext)
            SoundRoute.route(applicationContext, "auto")
        }
        super.onDestroy()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createIncomingCallChannel()
    }

    override fun onResume() {
        super.onResume()
        // The app itself shows the call now, so the notification can go.
        val manager = getSystemService(NotificationManager::class.java) ?: return
        for (shown in manager.activeNotifications) {
            if (shown.id != CallService.NOTIFICATION_ID) manager.cancel(shown.tag, shown.id)
        }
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
