package com.tiston.voxora

import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator

/**
 * Rings while a call is coming in and the app is open. When the app is closed
 * the notification rings instead. Follows the phone: silent stays silent,
 * vibrate only vibrates, and "do not disturb" is respected.
 */
class Ringer(private val context: Context) {
    private val handler = Handler(Looper.getMainLooper())
    private var ringtone: Ringtone? = null
    private var vibrator: Vibrator? = null

    // Before Android 9 a ringtone cannot repeat by itself.
    private val again = object : Runnable {
        override fun run() {
            val tone = ringtone ?: return
            if (!tone.isPlaying) tone.play()
            handler.postDelayed(this, 1000)
        }
    }

    private val attributes: AudioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()

    fun start() {
        stop()
        if (isDoNotDisturb()) return
        val mode = context.getSystemService(AudioManager::class.java)?.ringerMode
            ?: AudioManager.RINGER_MODE_NORMAL
        if (mode == AudioManager.RINGER_MODE_SILENT) return
        vibrate()
        if (mode == AudioManager.RINGER_MODE_NORMAL) play()
    }

    fun stop() {
        handler.removeCallbacks(again)
        ringtone?.stop()
        ringtone = null
        vibrator?.cancel()
        vibrator = null
    }

    private fun play() {
        val uri = RingtoneManager.getActualDefaultRingtoneUri(context, RingtoneManager.TYPE_RINGTONE)
            ?: return // The person chose no ringtone.
        val tone = RingtoneManager.getRingtone(context, uri) ?: return
        tone.audioAttributes = attributes
        ringtone = tone
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            tone.isLooping = true
            tone.play()
        } else {
            again.run()
        }
    }

    @Suppress("DEPRECATION")
    private fun vibrate() {
        val motor = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator ?: return
        if (!motor.hasVibrator()) return
        vibrator = motor
        val pattern = longArrayOf(0, 800, 600)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            motor.vibrate(VibrationEffect.createWaveform(pattern, 0), attributes)
        } else {
            motor.vibrate(pattern, 0, attributes)
        }
    }

    private fun isDoNotDisturb(): Boolean {
        val filter = context.getSystemService(NotificationManager::class.java)
            ?.currentInterruptionFilter ?: return false
        return filter != NotificationManager.INTERRUPTION_FILTER_ALL &&
            filter != NotificationManager.INTERRUPTION_FILTER_UNKNOWN
    }
}
