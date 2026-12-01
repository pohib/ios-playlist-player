package ru.pohib.playlistplayer.playback

import android.media.audiofx.Visualizer
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sqrt

/**
 * Controller for the app-owned parametric EQ. Audio processing itself runs in the
 * Media3 PCM pipeline; Android's device-specific Equalizer is intentionally not
 * attached, avoiding a second, differently-shaped EQ curve.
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

    var available: Boolean = false
        private set

    fun attach(sessionId: Int) {
        available = sessionId > 0
    }

    fun setEnabled(enabled: Boolean) {
        ParametricEqSettings.updateEnabled(enabled)
    }

    fun apply(gains: List<Float>) {
        if (gains.size == 5) ParametricEqSettings.updateGains(gains)
    }

    fun setCurve(frequencies: List<Float>, qValues: List<Float>) {
        if (frequencies.size == 5 && qValues.size == 5) {
            ParametricEqSettings.updateCurve(frequencies, qValues)
        }
    }

    fun release() {
        available = false
    }
}

/**
 * Converts Android Visualizer's packed 8-bit FFT frame into 40 logarithmic bands.
 * Magnitudes are averaged as power per band, mapped to a useful dB window and
 * smoothed with separate attack/release coefficients so changes in the music
 * remain visible without making the bars flicker.
 */
internal object SpectrumFftProcessor {
    const val BAR_COUNT = 40
    private const val MIN_FREQUENCY_HZ = 30f
    private const val MAX_FREQUENCY_HZ = 16_000f
    private const val FFT_BYTE_SCALE = 128f
    // Keep headroom at the loud end and expose quiet spectral detail instead of
    // hard-gating bands below an arbitrary amplitude threshold.
    private const val FLOOR_DB = -72f
    private const val CEILING_DB = 0f
    private const val ATTACK = 0.78f
    private const val RELEASE = 0.22f

    fun decode(
        fft: ByteArray,
        samplingRateMilliHz: Int,
        previous: List<Float> = emptyList()
    ): List<Float> {
        if (fft.size < 8 || samplingRateMilliHz <= 0) return List(BAR_COUNT) { 0f }

        val sampleRateHz = samplingRateMilliHz / 1000f
        val binHz = sampleRateHz / fft.size
        val bins = fft.size / 2
        val maxHz = min(MAX_FREQUENCY_HZ, sampleRateHz / 2f - 1f)
        if (binHz <= 0f || maxHz <= MIN_FREQUENCY_HZ) return List(BAR_COUNT) { 0f }

        val logRange = ln(maxHz / MIN_FREQUENCY_HZ)
        return List(BAR_COUNT) { bar ->
            val lowHz = MIN_FREQUENCY_HZ * kotlin.math.exp(logRange * bar / BAR_COUNT)
            val highHz = MIN_FREQUENCY_HZ * kotlin.math.exp(logRange * (bar + 1) / BAR_COUNT)
            val firstBin = (lowHz / binHz).toInt().coerceIn(1, bins - 1)
            val lastBin = kotlin.math.ceil(highHz / binHz).toInt().coerceIn(firstBin, bins - 1)

            var powerSum = 0.0
            var peakPower = 0.0
            var binCount = 0
            for (bin in firstBin..lastBin) {
                // Visualizer stores DC and Nyquist in bytes 0 and 1, then
                // interleaved real/imaginary values for bins 1..N/2-1.
                val real = fft[bin * 2].toInt()
                val imaginary = fft[bin * 2 + 1].toInt()
                val power = (real * real + imaginary * imaginary).toDouble()
                powerSum += power
                peakPower = max(peakPower, power)
                binCount++
            }

            val rmsMagnitude = kotlin.math.sqrt(powerSum / binCount.coerceAtLeast(1)).toFloat()
            val peakMagnitude = kotlin.math.sqrt(peakPower).toFloat()
            // Wide logarithmic bands can contain dozens of bins. A pure RMS
            // average hides narrow tones in those bands, so blend their energy
            // with a restrained peak contribution instead of dropping them.
            val bandMagnitude = max(rmsMagnitude, peakMagnitude * 0.68f)
            val normalizedMagnitude = (bandMagnitude / FFT_BYTE_SCALE).coerceAtLeast(0.0001f)
            val db = 20f * (ln(normalizedMagnitude) / ln(10f))
            val linearLevel = ((db - FLOOR_DB) / (CEILING_DB - FLOOR_DB)).coerceIn(0f, 1f)
            val target = linearLevel.pow(0.72f)

            val old = previous.getOrNull(bar)?.coerceIn(0f, 1f) ?: target
            val coefficient = if (target > old) ATTACK else RELEASE
            (old + (target - old) * coefficient).coerceIn(0f, 1f)
        }
    }
}

/** Real-time FFT visualizer for the active Media3 playback session. */
class AudioSpectrumCapture(
    private val onFrame: (List<Float>) -> Unit,
    private val onError: (Throwable) -> Unit = {}
) {
    companion object { const val BAR_COUNT = SpectrumFftProcessor.BAR_COUNT }

    private var visualizer: Visualizer? = null
    private var smoothedLevels: List<Float> = emptyList()

    fun start(audioSessionId: Int) {
        if (audioSessionId <= 0) return
        stop()
        runCatching {
            visualizer = Visualizer(audioSessionId).also { capture ->
                val range = Visualizer.getCaptureSizeRange()
                capture.captureSize = range[1]
                capture.scalingMode = Visualizer.SCALING_MODE_AS_PLAYED
                capture.setDataCaptureListener(object : Visualizer.OnDataCaptureListener {
                    override fun onWaveFormDataCapture(v: Visualizer?, waveform: ByteArray?, samplingRate: Int) = Unit

                    override fun onFftDataCapture(v: Visualizer?, fft: ByteArray?, samplingRate: Int) {
                        if (fft == null) return
                        val next = SpectrumFftProcessor.decode(fft, samplingRate, smoothedLevels)
                        smoothedLevels = next
                        onFrame(next)
                    }
                }, Visualizer.getMaxCaptureRate(), false, true)
                capture.enabled = true
            }
        }.onFailure { error ->
            stop()
            onError(error)
        }
    }

    fun stop() {
        runCatching { visualizer?.enabled = false }
        runCatching { visualizer?.release() }
        visualizer = null
        smoothedLevels = emptyList()
    }
}
