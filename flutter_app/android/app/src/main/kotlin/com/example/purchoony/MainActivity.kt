package com.example.purchoony

import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.PI
import kotlin.math.min
import kotlin.math.sin

class MainActivity : FlutterActivity() {
    private val orderSoundChannel = "purchoony/order_confirmation_sound"
    private val soundHandler = Handler(Looper.getMainLooper())
    private var orderTrack: AudioTrack? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            orderSoundChannel
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> {
                    try {
                        playOrderConfirmationMelody()
                        result.success(null)
                    } catch (error: Exception) {
                        result.error("ORDER_SOUND_FAILED", error.message, null)
                    }
                }
                "playIncomingOrder" -> {
                    try {
                        playIncomingOrderMelody()
                        result.success(null)
                    } catch (error: Exception) {
                        result.error("ORDER_SOUND_FAILED", error.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun playOrderConfirmationMelody() {
        playMelody(
            listOf(
                523.25 to 140,
                659.25 to 140,
                783.99 to 160,
                1046.50 to 320
            )
        )
    }

    private fun playIncomingOrderMelody() {
        playMelody(
            listOf(
                659.25 to 150,
                880.00 to 150,
                1174.66 to 170,
                1318.51 to 320
            )
        )
    }

    private fun playMelody(notes: List<Pair<Double, Int>>) {
        soundHandler.removeCallbacksAndMessages(null)
        orderTrack?.release()
        orderTrack = null

        val sampleRate = 44100
        val gapSamples = sampleRate / 40
        val noteSamples = notes.map { (_, durationMs) ->
            sampleRate * durationMs / 1000
        }
        val samples = ShortArray(
            noteSamples.sum() + gapSamples * (notes.size - 1)
        )
        var offset = 0

        notes.forEachIndexed { index, (frequency, _) ->
            val length = noteSamples[index]
            for (frame in 0 until length) {
                val phase = 2.0 * PI * frequency * frame / sampleRate
                val attack = min(1.0, frame / (sampleRate * 0.012))
                val release = min(1.0, (length - frame) / (sampleRate * 0.045))
                val envelope = min(attack, release)
                val wave = sin(phase) + 0.18 * sin(phase * 2)
                samples[offset + frame] =
                    (Short.MAX_VALUE * 0.24 * envelope * wave).toInt().toShort()
            }
            offset += length + gapSamples
        }

        val minBufferSize = AudioTrack.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        )
        if (minBufferSize <= 0) {
            error("Could not determine the order melody audio buffer size.")
        }
        val bufferSize = maxOf(minBufferSize, 4096)
        @Suppress("DEPRECATION")
        val track = AudioTrack(
            AudioManager.STREAM_MUSIC,
            sampleRate,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
            bufferSize,
            AudioTrack.MODE_STREAM
        )

        if (track.state != AudioTrack.STATE_INITIALIZED) {
            track.release()
            error("Could not initialize the order confirmation audio track.")
        }

        orderTrack = track
        Thread({
            try {
                track.play()
                var offset = 0
                while (offset < samples.size) {
                    val written = track.write(samples, offset, samples.size - offset)
                    if (written <= 0) {
                        error("Could not stream the order confirmation melody.")
                    }
                    offset += written
                }
            } catch (error: Exception) {
                Log.e("Purchoony", "Order confirmation melody playback failed.", error)
            } finally {
                soundHandler.post {
                    if (orderTrack === track) {
                        track.release()
                        orderTrack = null
                    }
                }
            }
        }, "order-confirmation-melody").start()
    }

    override fun onDestroy() {
        soundHandler.removeCallbacksAndMessages(null)
        orderTrack?.release()
        orderTrack = null
        super.onDestroy()
    }
}
