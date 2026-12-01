package ru.pohib.playlistplayer.playback

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class PlaybackQueueStateCodecTest {
    @Test
    fun roundTripsQueueOrderAndPlaybackSettings() {
        val expected = PlaybackQueueState(
            trackIds = listOf("track-a", "track-b", "track-c"),
            originalTrackIds = listOf("track-c", "track-a", "track-b"),
            currentIndex = 1,
            positionMs = 42_500L,
            shuffleEnabled = true,
            repeatMode = 2,
            playbackSpeed = 1.25f,
            volume = 0.65f
        )

        assertEquals(expected, PlaybackQueueStateCodec.decode(PlaybackQueueStateCodec.encode(expected)))
    }

    @Test
    fun clampsUntrustedOrOutOfRangePlaybackValues() {
        val raw = """{"version":1,"trackIds":["a"],"originalTrackIds":[],"currentIndex":0,"positionMs":-10,"shuffleEnabled":false,"repeatMode":9,"playbackSpeed":9.0,"volume":-1.0}"""

        val restored = PlaybackQueueStateCodec.decode(raw)

        assertNotNull(restored)
        assertEquals(0L, restored!!.positionMs)
        assertEquals(2, restored.repeatMode)
        assertEquals(2f, restored.playbackSpeed)
        assertEquals(0f, restored.volume)
    }

    @Test
    fun rejectsUnsupportedVersionsAndInvalidIndexes() {
        assertNull(PlaybackQueueStateCodec.decode("""{"version":2,"trackIds":["a"],"currentIndex":0}"""))
        assertNull(PlaybackQueueStateCodec.decode("""{"version":1,"trackIds":["a"],"currentIndex":4}"""))
        assertNull(PlaybackQueueStateCodec.decode("not-json"))
        assertNull(PlaybackQueueStateCodec.decode(null))
    }
}
