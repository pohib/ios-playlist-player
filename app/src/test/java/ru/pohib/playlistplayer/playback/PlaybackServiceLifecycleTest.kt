package ru.pohib.playlistplayer.playback

import androidx.media3.common.util.UnstableApi
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@OptIn(UnstableApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class PlaybackServiceLifecycleTest {
    @Test
    fun createsMediaSessionAndReleasesItWithService() {
        val serviceController = Robolectric.buildService(PlaybackService::class.java)
        val service = serviceController.create().get()

        assertTrue(service.hasActiveMediaSession)
        assertTrue(PlaybackService.currentAudioSessionId > 0)

        serviceController.destroy()

        assertFalse(service.hasActiveMediaSession)
        assertEqualsZero(PlaybackService.currentAudioSessionId)
    }

    private fun assertEqualsZero(value: Int) {
        org.junit.Assert.assertEquals(0, value)
    }
}
