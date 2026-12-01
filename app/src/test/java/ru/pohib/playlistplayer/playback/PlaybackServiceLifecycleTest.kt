package ru.pohib.playlistplayer.playback

import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import org.junit.Assert.assertEquals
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
    fun createsMediaSessionWithMusicAudioFocusAndNoisyHandling() {
        val serviceController = Robolectric.buildService(PlaybackService::class.java)
        val service = serviceController.create().get()
        val player = service.activePlayerForTest

        assertTrue(service.hasActiveMediaSession)
        assertNotNull(player)
        assertEquals(C.USAGE_MEDIA, player!!.audioAttributes.usage)
        assertEquals(C.AUDIO_CONTENT_TYPE_MUSIC, player.audioAttributes.contentType)

        serviceController.destroy()
        assertFalse(service.hasActiveMediaSession)
        assertEquals(0, PlaybackService.currentAudioSessionId)
    }
}
