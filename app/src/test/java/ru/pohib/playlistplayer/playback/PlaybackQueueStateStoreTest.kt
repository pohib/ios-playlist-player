package ru.pohib.playlistplayer.playback

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class PlaybackQueueStateStoreTest {
    private fun preferences() = RuntimeEnvironment.getApplication()
        .getSharedPreferences("playback-state-store-test", 0)

    @Test
    fun queueAndPositionSurviveStoreRecreation() {
        val prefs = preferences()
        prefs.edit().clear().commit()
        val expected = PlaybackQueueState(
            trackIds = listOf("one", "two", "three"),
            originalTrackIds = listOf("three", "one", "two"),
            currentIndex = 1,
            positionMs = 91_250L,
            shuffleEnabled = true,
            repeatMode = 2,
            playbackSpeed = 1.5f,
            volume = 0.7f
        )

        PlaybackQueueStateStore(prefs).write(expected)
        val restored = PlaybackQueueStateStore(prefs).read()

        assertEquals(expected, restored)
    }

    @Test
    fun clearRemovesSnapshotInsteadOfResurrectingAnOldQueue() {
        val prefs = preferences()
        prefs.edit().clear().commit()
        val store = PlaybackQueueStateStore(prefs)
        store.write(
            PlaybackQueueState(
                trackIds = listOf("old-track"),
                originalTrackIds = listOf("old-track"),
                currentIndex = 0,
                positionMs = 12_000L,
                shuffleEnabled = false,
                repeatMode = 0,
                playbackSpeed = 1f,
                volume = 1f
            )
        )

        store.clear()

        assertNull(PlaybackQueueStateStore(prefs).read())
        assertTrue(!prefs.contains(PlaybackQueueStateStore.KEY_QUEUE))
    }

    @Test
    fun corruptSnapshotIsDiscarded() {
        val prefs = preferences()
        prefs.edit().putString(PlaybackQueueStateStore.KEY_QUEUE, "not-json").commit()

        assertNull(PlaybackQueueStateStore(prefs).read())
        assertTrue(!prefs.contains(PlaybackQueueStateStore.KEY_QUEUE))
    }
}
