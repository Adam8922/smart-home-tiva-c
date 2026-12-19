package com.example.mobile_app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import kotlin.math.PI
import kotlin.math.sin

/**
 * Phone-side counterpart of the board's hardware buzzer.
 *
 * While running it plays a repeating "beep ... beep" tone on the ALARM audio
 * stream (so it follows the alarm volume) and vibrates with the same on/off
 * rhythm. It keeps going until [stop] is called.
 *
 * The tone is synthesized in memory, so no audio asset is needed.
 */
class PhoneBuzzer(private val context: Context) {

    private var track: AudioTrack? = null
    private var running = false

    fun start() {
        if (running) return
        running = true
        try {
            startTone()
        } catch (e: Exception) {
            // Audio is best-effort; vibration below still alerts the user.
        }
        try {
            startVibration()
        } catch (e: Exception) {
            // Vibration is best-effort as well.
        }
    }

    fun stop() {
        if (!running) return
        running = false
        try {
            stopTone()
        } catch (e: Exception) {
            // Nothing useful to do if the track is already gone.
        }
        try {
            stopVibration()
        } catch (e: Exception) {
            // Same as above.
        }
    }

    // --- Tone ---------------------------------------------------------------

    private fun startTone() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return

        val samples = buildBeepCycle()
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val format = AudioFormat.Builder()
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setSampleRate(SAMPLE_RATE)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .build()

        val audioTrack = AudioTrack.Builder()
            .setAudioAttributes(attributes)
            .setAudioFormat(format)
            .setBufferSizeInBytes(samples.size * BYTES_PER_SAMPLE)
            .setTransferMode(AudioTrack.MODE_STATIC)
            .build()

        audioTrack.write(samples, 0, samples.size)
        audioTrack.setLoopPoints(0, samples.size, -1) // loop forever
        audioTrack.play()
        track = audioTrack
    }

    private fun stopTone() {
        val audioTrack = track ?: return
        track = null
        try {
            audioTrack.stop()
        } finally {
            audioTrack.release()
        }
    }

    /**
     * One full cycle: [BEEP_ON_MS] of tone followed by [BEEP_OFF_MS] of silence.
     * The tone length is a whole number of sine periods, so the loop point is
     * click-free.
     */
    private fun buildBeepCycle(): ShortArray {
        val samplesPerPeriod = SAMPLE_RATE / TONE_HZ
        val onSamples = (SAMPLE_RATE * BEEP_ON_MS / 1000 / samplesPerPeriod) * samplesPerPeriod
        val offSamples = SAMPLE_RATE * BEEP_OFF_MS / 1000

        val cycle = ShortArray(onSamples + offSamples)
        for (i in 0 until onSamples) {
            val angle = 2.0 * PI * i / samplesPerPeriod
            cycle[i] = (sin(angle) * AMPLITUDE * Short.MAX_VALUE).toInt().toShort()
        }
        return cycle // the remaining samples stay 0 (silence)
    }

    // --- Vibration ----------------------------------------------------------

    private fun vibrator(): Vibrator? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)
                ?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }

    private fun startVibration() {
        val vibrator = vibrator() ?: return
        if (!vibrator.hasVibrator()) return

        // {initial delay, on, off, ...} repeating from index 0 = same rhythm as the tone.
        val pattern = longArrayOf(0L, BEEP_ON_MS.toLong(), BEEP_OFF_MS.toLong())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createWaveform(pattern, 0))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(pattern, 0)
        }
    }

    private fun stopVibration() {
        vibrator()?.cancel()
    }

    private companion object {
        const val SAMPLE_RATE = 44100
        const val BYTES_PER_SAMPLE = 2
        const val TONE_HZ = 2205 // divides SAMPLE_RATE exactly (20 samples per period)
        const val BEEP_ON_MS = 400
        const val BEEP_OFF_MS = 200
        const val AMPLITUDE = 0.8
    }
}
