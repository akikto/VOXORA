package com.voxora.voxora

import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build

/**
 * Moves the sound of a call between the loudspeaker and the speaker at the ear,
 * even while Bluetooth earbuds or a watch are connected. flutter_webrtc always
 * prefers Bluetooth, and without the person's Bluetooth permission it cannot
 * even see the earbuds, so a tap on "Speaker" alone could leave the voice in
 * earbuds that nobody is wearing. The other end is lib/call/sound_route.dart.
 */
object SoundRoute {
    /** [to] is "speaker", "phone" or "auto" (let flutter_webrtc choose). */
    fun route(context: Context, to: String) {
        val audio = context.getSystemService(AudioManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val type = when (to) {
                "speaker" -> AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
                "phone" -> AudioDeviceInfo.TYPE_BUILTIN_EARPIECE
                else -> {
                    audio.clearCommunicationDevice()
                    return
                }
            }
            val device = audio.availableCommunicationDevices.firstOrNull { it.type == type } ?: return
            audio.setCommunicationDevice(device)
        } else if (to == "speaker" || to == "phone") {
            @Suppress("DEPRECATION")
            audio.stopBluetoothSco()
            @Suppress("DEPRECATION")
            audio.isBluetoothScoOn = false
            @Suppress("DEPRECATION")
            audio.isSpeakerphoneOn = to == "speaker"
        }
    }
}
