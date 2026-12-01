package ru.pohib.playlistplayer.playback

import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.common.util.UnstableApi
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

data class ParametricEqParameters(
    val enabled: Boolean = true,
    val gains: List<Float> = List(5) { 0f },
    val frequencies: List<Float> = listOf(60f, 230f, 910f, 3600f, 14000f),
    val qValues: List<Float> = List(5) { 1f }
) {
    fun sanitized() = copy(
        gains = (0..4).map { gains.getOrElse(it) { 0f }.coerceIn(-12f, 12f) },
        frequencies = (0..4).map { frequencies.getOrElse(it) { listOf(60f, 230f, 910f, 3600f, 14000f)[it] }.coerceIn(20f, 20000f) },
        qValues = (0..4).map { qValues.getOrElse(it) { 1f }.coerceIn(0.3f, 10f) }
    )
}

/** Thread-safe settings shared by the UI and the Media3 audio thread. */
object ParametricEqSettings {
    private val current = AtomicReference(ParametricEqParameters())
    fun snapshot(): ParametricEqParameters = current.get()
    fun updateEnabled(enabled: Boolean) = current.updateAndGet { it.copy(enabled = enabled) }
    fun updateGains(gains: List<Float>) = current.updateAndGet { it.copy(gains = gains).sanitized() }
    fun updateCurve(frequencies: List<Float>, qValues: List<Float>) =
        current.updateAndGet { it.copy(frequencies = frequencies, qValues = qValues).sanitized() }
    fun update(parameters: ParametricEqParameters) { current.set(parameters.sanitized()) }
}

/**
 * Five-band real-time PCM equalizer. The first and last bands are shelves; the middle
 * three are peaking filters. It runs in Media3's PCM pipeline and does not rely on
 * device-specific Android Equalizer band centers.
 */
@UnstableApi
class ParametricEqualizerAudioProcessor : BaseAudioProcessor() {
    private data class Coefficients(
        val b0: Double, val b1: Double, val b2: Double, val a1: Double, val a2: Double
    )
    private var z1 = Array(5) { DoubleArray(0) }
    private var z2 = Array(5) { DoubleArray(0) }
    private var activeCoefficients: List<Coefficients> = List(5) { identity() }
    private var activeCompensation = 1.0

    override fun onConfigure(inputAudioFormat: AudioProcessor.AudioFormat): AudioProcessor.AudioFormat {
        return if (inputAudioFormat.sampleRate > 0 &&
            inputAudioFormat.channelCount > 0 &&
            (inputAudioFormat.encoding == C.ENCODING_PCM_16BIT || inputAudioFormat.encoding == C.ENCODING_PCM_FLOAT)
        ) inputAudioFormat else AudioProcessor.AudioFormat.NOT_SET
    }

    override fun onFlush() {
        z1 = Array(5) { DoubleArray(inputAudioFormat.channelCount.coerceAtLeast(0)) }
        z2 = Array(5) { DoubleArray(inputAudioFormat.channelCount.coerceAtLeast(0)) }
        activeCoefficients = List(5) { identity() }
        activeCompensation = 1.0
    }

    override fun queueInput(inputBuffer: ByteBuffer) {
        if (!inputBuffer.hasRemaining()) return
        val channels = inputAudioFormat.channelCount
        if (channels <= 0) return
        val settings = ParametricEqSettings.snapshot().sanitized()
        val bytesPerSample = if (inputAudioFormat.encoding == C.ENCODING_PCM_FLOAT) 4 else 2
        val sampleCount = inputBuffer.remaining() / bytesPerSample
        val output = replaceOutputBuffer(sampleCount * bytesPerSample).order(ByteOrder.nativeOrder())

        val bypass = !settings.enabled || settings.gains.all { abs(it) < 0.0001f }
        val targetCoefficients = if (bypass) List(5) { identity() } else {
            (0..4).map { band ->
                coefficient(
                    band,
                    settings.frequencies[band].toDouble(),
                    settings.gains[band].toDouble(),
                    settings.qValues[band].toDouble(),
                    inputAudioFormat.sampleRate.toDouble()
                )
            }
        }
        val targetCompensation = if (bypass) 1.0 else
            10.0.pow((-max(0f, settings.gains.maxOrNull() ?: 0f) * 0.7f).toDouble() / 20.0)
        val startCoefficients = activeCoefficients
        val startCompensation = activeCompensation
        val identityCoefficients = List(5) { identity() }
        // Keep the flat/bypass path bit-transparent when no transition is pending.
        if (bypass && startCoefficients == identityCoefficients && abs(startCompensation - 1.0) < 1e-12) {
            z1.forEach { it.fill(0.0) }
            z2.forEach { it.fill(0.0) }
            output.put(inputBuffer)
            output.flip()
            return
        }

        // Interpolate filter coefficients and output compensation over this PCM block.
        // This avoids abrupt coefficient jumps (zipper noise/clicks) when a preset,
        // band gain, or EQ enable state changes while audio is playing.
        val frameCount = (sampleCount / channels).coerceAtLeast(1)
        // Keep the ramp short and independent of the decoder's buffer size. A long
        // buffer must not spend hundreds of milliseconds below the requested EQ curve.
        val transitionFrames = min(frameCount, (inputAudioFormat.sampleRate * 0.02).toInt().coerceAtLeast(1))
        repeat(sampleCount) { sampleIndex ->
            val channel = sampleIndex % channels
            val frame = sampleIndex / channels
            val transition = ((frame + 1).toDouble() / transitionFrames).coerceIn(0.0, 1.0)
            val input = if (bytesPerSample == 4) inputBuffer.getFloat().toDouble()
                else inputBuffer.getShort().toDouble() / 32768.0
            var value = input
            for (band in 0..4) {
                val from = startCoefficients[band]
                val to = targetCoefficients[band]
                val b0 = lerp(from.b0, to.b0, transition)
                val b1 = lerp(from.b1, to.b1, transition)
                val b2 = lerp(from.b2, to.b2, transition)
                val a1 = lerp(from.a1, to.a1, transition)
                val a2 = lerp(from.a2, to.a2, transition)
                val result = b0 * value + z1[band][channel]
                z1[band][channel] = b1 * value - a1 * result + z2[band][channel]
                z2[band][channel] = b2 * value - a2 * result
                value = result
            }
            val compensation = lerp(startCompensation, targetCompensation, transition)
            value = (value * compensation).coerceIn(-1.0, 1.0)
            if (bytesPerSample == 4) output.putFloat(value.toFloat())
            else output.putShort((value * 32768.0).toInt().coerceIn(-32768, 32767).toShort())
        }
        activeCoefficients = targetCoefficients
        activeCompensation = targetCompensation
        inputBuffer.position(inputBuffer.limit())
        output.flip()
    }

    private fun lerp(from: Double, to: Double, fraction: Double) = from + (to - from) * fraction

    private fun identity() = Coefficients(1.0, 0.0, 0.0, 0.0, 0.0)

    private fun coefficient(band: Int, rawFrequency: Double, gainDb: Double, rawQ: Double, sampleRate: Double): Coefficients {
        if (kotlin.math.abs(gainDb) < 0.0001) return identity()
        val frequency = rawFrequency.coerceIn(20.0, sampleRate * 0.45)
        val q = rawQ.coerceIn(0.3, 10.0)
        val w = 2.0 * PI * frequency / sampleRate
        val c = cos(w)
        val s = sin(w)
        val a = 10.0.pow(gainDb / 40.0)
        val alpha = s / (2.0 * q)

        val raw = when (band) {
            0 -> {
                val shelfSlope = (1.0 / q).coerceIn(0.3, 2.0)
                val shelfAlpha = s / 2.0 * sqrt((a + 1.0 / a) * (1.0 / shelfSlope - 1.0) + 2.0)
                val beta = 2.0 * sqrt(a) * shelfAlpha
                val b0 = a * ((a + 1.0) - (a - 1.0) * c + beta)
                val b1 = 2.0 * a * ((a - 1.0) - (a + 1.0) * c)
                val b2 = a * ((a + 1.0) - (a - 1.0) * c - beta)
                val a0 = (a + 1.0) + (a - 1.0) * c + beta
                val a1 = -2.0 * ((a - 1.0) + (a + 1.0) * c)
                val a2 = (a + 1.0) + (a - 1.0) * c - beta
                doubleArrayOf(b0, b1, b2, a0, a1, a2)
            }
            4 -> {
                val shelfSlope = (1.0 / q).coerceIn(0.3, 2.0)
                val shelfAlpha = s / 2.0 * sqrt((a + 1.0 / a) * (1.0 / shelfSlope - 1.0) + 2.0)
                val beta = 2.0 * sqrt(a) * shelfAlpha
                val b0 = a * ((a + 1.0) + (a - 1.0) * c + beta)
                val b1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * c)
                val b2 = a * ((a + 1.0) + (a - 1.0) * c - beta)
                val a0 = (a + 1.0) - (a - 1.0) * c + beta
                val a1 = 2.0 * ((a - 1.0) - (a + 1.0) * c)
                val a2 = (a + 1.0) - (a - 1.0) * c - beta
                doubleArrayOf(b0, b1, b2, a0, a1, a2)
            }
            else -> doubleArrayOf(
                1.0 + alpha * a, -2.0 * c, 1.0 - alpha * a,
                1.0 + alpha / a, -2.0 * c, 1.0 - alpha / a
            )
        }
        val a0 = raw[3]
        return Coefficients(raw[0] / a0, raw[1] / a0, raw[2] / a0, raw[4] / a0, raw[5] / a0)
    }
}
