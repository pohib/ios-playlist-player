package ru.pohib.playlistplayer.playback

import android.media.audiofx.Equalizer
import android.media.audiofx.Visualizer
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * Device audio effects bound to the Media3 audio session.
 * The five logical controls mirror the iOS reference frequencies.
 */
class AudioEffectsController {
    companion object {
        val frequenciesHz = intArrayOf(60, 230, 910, 3600, 14000)
        val labels = arrayOf("60 Гц", "230 Гц", "910 Гц", "3.6 кГц", "14 кГц")
        val presets = linkedMapOf(
            "Плоский" to listOf(0f, 0f, 0f, 0f, 0f),
            "Бас" to listOf(6f, 4f, 0f, -1f, -2f),
            "Высокие" to listOf(-2f, -1f, 0f, 4f, 6f),
            "Вокал" to listOf(-2f, 0f, 4f, 3f, -1f),
            "Рок" to listOf(5f, 3f, -2f, 3f, 5f),
            "Поп" to listOf(-1f, 3f, 4f, 2f, -1f),
            "Электроника" to listOf(5f, 2f, -1f, 3f, 4f),
            "Классика" to listOf(3f, 2f, -1f, 2f, 3f)
        )
    }

    private var effect: Equalizer? = null
    private var attachedSessionId: Int = 0
    var available: Boolean = false
        private set

    fun attach(sessionId: Int) {
        if (sessionId <= 0 || sessionId == attachedSessionId) return
        release()
        runCatching {
            effect = Equalizer(0, sessionId).also { it.enabled = true }
            attachedSessionId = sessionId
            available = true
        }.onFailure {
            effect?.release()
            effect = null
            attachedSessionId = 0
            available = false
        }
    }

    fun setEnabled(enabled: Boolean) {
        runCatching { effect?.enabled = enabled }
    }

    fun apply(gains: List<Float>) {
        val eq = effect ?: return
        if (gains.size != 5) return
        runCatching {
            val range = eq.bandLevelRange
            val bandCount = eq.numberOfBands.toInt()
            for (band in 0 until bandCount) {
                val centerHz = eq.getCenterFreq(band.toShort()).toInt() / 1000
                val logical = frequenciesHz.indices.minByOrNull {
                    kotlin.math.abs(frequenciesHz[it] - centerHz)
                } ?: 0
                val millibels = (gains[logical] * 100f).toInt()
                    .coerceIn(range[0].toInt(), range[1].toInt())
                eq.setBandLevel(band.toShort(), millibels.toShort())
            }
        }
    }

    fun release() {
        runCatching { effect?.enabled = false }
        runCatching { effect?.release() }
        effect = null
        attachedSessionId = 0
        available = false
    }
}

/** FFT visualizer for the active playback session; values are normalized to 0..1. */
class AudioSpectrumCapture(private val onFrame: (List<Float>) -> Unit) {
    companion object { const val BAR_COUNT = 40 }

    private var visualizer: Visualizer? = null

    fun start(audioSessionId: Int) {
        if (audioSessionId <= 0) return
        stop()
        runCatching {
            visualizer = Visualizer(audioSessionId).also { capture ->
                val range = Visualizer.getCaptureSizeRange()
                capture.captureSize = range[1]
                capture.setDataCaptureListener(object : Visualizer.OnDataCaptureListener {
                    override fun onWaveFormDataCapture(v: Visualizer?, waveform: ByteArray?, samplingRate: Int) = Unit

                    override fun onFftDataCapture(v: Visualizer?, fft: ByteArray?, samplingRate: Int) {
                        if (fft == null || fft.size < 8) return
                        val bins = fft.size / 2
                        val sampleRateHz = samplingRate / 1000f
                        val binHz = sampleRateHz / fft.size
                        val minHz = 30f
                        val maxHz = min(16000f, sampleRateHz / 2f - 1f).coerceAtLeast(minHz + 1f)
                        val values = ArrayList<Float>(BAR_COUNT)
                        for (bar in 0 until BAR_COUNT) {
                            val lowHz = minHz * Math.pow((maxHz / minHz).toDouble(), bar.toDouble() / BAR_COUNT).toFloat()
                            val highHz = minHz * Math.pow((maxHz / minHz).toDouble(), (bar + 1).toDouble() / BAR_COUNT).toFloat()
                            val first = max(1, (lowHz / binHz).toInt()).coerceAtMost(bins - 1)
                            val last = max(first, (highHz / binHz).toInt()).coerceAtMost(bins - 1)
                            var peak = 0f
                            for (index in first..last) {
                                val real = fft[index * 2].toInt()
                                val imaginary = fft[index * 2 + 1].toInt()
                                peak = max(peak, sqrt((real * real + imaginary * imaginary).toFloat()))
                            }
                            val db = 20f * (ln(max(peak, 0.0001f)) / ln(10f))
                            values += ((db + 42f) / 42f).coerceIn(0f, 1f)
                        }
                        onFrame(values)
                    }
                }, Visualizer.getMaxCaptureRate() / 2, false, true)
                capture.enabled = true
            }
        }.onFailure { stop() }
    }

    fun stop() {
        runCatching { visualizer?.enabled = false }
        runCatching { visualizer?.release() }
        visualizer = null
    }
}
