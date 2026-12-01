package ru.pohib.playlistplayer.playback

import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.sin
import kotlin.math.sqrt
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ParametricEqualizerAudioProcessorTest {
    private fun configuredProcessor(): ParametricEqualizerAudioProcessor {
        val processor = ParametricEqualizerAudioProcessor()
        val format = AudioProcessor.AudioFormat(48_000, 2, C.ENCODING_PCM_16BIT)
        assertEquals(format, processor.configure(format))
        processor.flush()
        return processor
    }

    private fun process(processor: ParametricEqualizerAudioProcessor, samples: ShortArray): ShortArray {
        val input = ByteBuffer.allocateDirect(samples.size * 2).order(ByteOrder.nativeOrder())
        samples.forEach(input::putShort)
        input.flip()
        processor.queueInput(input)
        val output = processor.getOutput()
        val result = ShortArray(output.remaining() / 2)
        output.order(ByteOrder.nativeOrder()).asShortBuffer().get(result)
        return result
    }

    @Test
    fun flatCurvePreservesPcmSamples() {
        ParametricEqSettings.update(ParametricEqParameters(enabled = true))
        val processor = configuredProcessor()
        val input = shortArrayOf(0, 1000, -1000, 16000, -16000, 32767, -32768, 42)
        assertTrue(input.contentEquals(process(processor, input)))
        processor.reset()
    }

    @Test
    fun disabledEqualizerPassesSamplesUnchanged() {
        ParametricEqSettings.update(ParametricEqParameters(enabled = false, gains = listOf(12f, 8f, 4f, 8f, 12f)))
        val processor = configuredProcessor()
        val input = ShortArray(512) { (sin(it * 0.17) * 12000).toInt().toShort() }
        assertTrue(input.contentEquals(process(processor, input)))
        processor.reset()
    }

    @Test
    fun peakingBandChangesSignalAroundItsCenterFrequency() {
        ParametricEqSettings.update(
            ParametricEqParameters(
                enabled = true,
                gains = listOf(0f, 0f, 12f, 0f, 0f),
                frequencies = listOf(60f, 230f, 1000f, 3600f, 14000f),
                qValues = listOf(1f, 1f, 1.2f, 1f, 1f)
            )
        )
        val processor = configuredProcessor()
        val frames = 12_000
        val input = ShortArray(frames * 2) { index ->
            val frame = index / 2
            (sin(2.0 * PI * 1000.0 * frame / 48_000.0) * 3000.0).toInt().toShort()
        }
        val output = process(processor, input)
        val inputRms = sqrt(input.map { it.toDouble() * it }.average())
        val outputRms = sqrt(output.map { it.toDouble() * it }.average())
        assertTrue("EQ should change the 1 kHz signal (inRms=$inputRms, outRms=$outputRms)", outputRms > inputRms * 1.1)
        processor.reset()
    }
    @Test
    fun presetChangesRampAcrossPcmBlocksInsteadOfJumpingToFullGain() {
        ParametricEqSettings.update(
            ParametricEqParameters(
                enabled = true,
                gains = listOf(0f, 0f, 12f, 0f, 0f),
                frequencies = listOf(60f, 230f, 1000f, 3600f, 14000f),
                qValues = List(5) { 1f }
            )
        )
        val processor = configuredProcessor()
        fun tone(frames: Int) = ShortArray(frames * 2) { index ->
            val frame = index / 2
            (sin(2.0 * PI * 1000.0 * frame / 48_000.0) * 3000.0).toInt().toShort()
        }
        val firstInput = tone(1024)
        val firstOutput = process(processor, firstInput)
        val steadyInput = tone(12_000)
        val steadyOutput = process(processor, steadyInput)
        val firstRms = sqrt(firstOutput.map { it.toDouble() * it }.average())
        val steadyRms = sqrt(steadyOutput.drop(2000).map { it.toDouble() * it }.average())
        assertTrue("The first block should ramp toward the target gain (first=$firstRms, steady=$steadyRms)", steadyRms > firstRms * 1.1)
        processor.reset()
    }

}
