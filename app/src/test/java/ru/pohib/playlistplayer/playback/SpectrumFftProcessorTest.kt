package ru.pohib.playlistplayer.playback

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.roundToInt

class SpectrumFftProcessorTest {
    private fun tone(frequencyHz: Float, amplitude: Int): ByteArray {
        val frame = ByteArray(1024)
        val binHz = 44_100f / frame.size
        val bin = (frequencyHz / binHz).roundToInt().coerceIn(1, frame.size / 2 - 1)
        frame[bin * 2] = amplitude.toByte()
        return frame
    }

    @Test
    fun silenceProducesNoArtificialSignal() {
        val result = SpectrumFftProcessor.decode(ByteArray(1024), 44_100_000)

        assertEquals(SpectrumFftProcessor.BAR_COUNT, result.size)
        assertTrue(result.all { it == 0f })
    }

    @Test
    fun strongerPcmSignalProducesHigherBandEnergy() {
        val quiet = SpectrumFftProcessor.decode(tone(1_000f, 8), 44_100_000)
        val loud = SpectrumFftProcessor.decode(tone(1_000f, 100), 44_100_000)

        assertTrue(loud.maxOrNull()!! > quiet.maxOrNull()!!)
    }

    @Test
    fun frequencyChangeMovesEnergyToAnotherLogarithmicBand() {
        val bass = SpectrumFftProcessor.decode(tone(120f, 100), 44_100_000)
        val treble = SpectrumFftProcessor.decode(tone(8_000f, 100), 44_100_000)

        val bassPeak = bass.indices.maxByOrNull { bass[it] }!!
        val treblePeak = treble.indices.maxByOrNull { treble[it] }!!
        assertTrue(treblePeak > bassPeak)
    }

    @Test
    fun narrowHighFrequencyToneIsNotLostInsideWideLogarithmicBand() {
        val result = SpectrumFftProcessor.decode(tone(14_000f, 18), 44_100_000)

        assertTrue("A real high-frequency FFT peak must remain visible", result.maxOrNull()!! > 0.20f)
    }

    @Test
    fun loudSignalRetainsHeadroomInsteadOfClippingAtPreviousCeiling() {
        val medium = SpectrumFftProcessor.decode(tone(1_000f, 72), 44_100_000)
        val loud = SpectrumFftProcessor.decode(tone(1_000f, 120), 44_100_000)

        assertTrue("Increasing FFT magnitude should still increase the rendered level",
            loud.maxOrNull()!! > medium.maxOrNull()!!)
    }


    @Test
    fun risingSignalUsesFastAttackSmoothing() {
        val result = SpectrumFftProcessor.decode(tone(1_000f, 120), 44_100_000)

        assertTrue("A rising signal should react strongly on the first captured frame",
            result.maxOrNull()!! > 0.90f)
    }

    @Test
    fun fallingSignalReleasesQuicklyWithoutDroppingToZero() {
        val previous = List(SpectrumFftProcessor.BAR_COUNT) { 0.9f }
        val result = SpectrumFftProcessor.decode(ByteArray(1024), 44_100_000, previous)

        assertTrue(result.all { it in 0.0f..0.9f })
        assertTrue("Release should visibly lower the bars on the next frame", result.maxOrNull()!! < 0.65f)
        assertTrue("Release should retain a short visual tail", result.maxOrNull()!! > 0.4f)
    }

    @Test
    fun fallingSignalUsesReleaseSmoothingInsteadOfInstantDrop() {
        val previous = List(SpectrumFftProcessor.BAR_COUNT) { 0.9f }
        val result = SpectrumFftProcessor.decode(ByteArray(1024), 44_100_000, previous)

        assertTrue(result.all { it in 0.0f..0.9f })
        assertTrue(result.any { it > 0f })
    }

    @Test
    fun invalidCaptureRateReturnsSafeSilentFrame() {
        val result = SpectrumFftProcessor.decode(tone(1_000f, 100), 0)

        assertEquals(List(SpectrumFftProcessor.BAR_COUNT) { 0f }, result)
    }
}
