package ru.pohib.playlistplayer.playback

import android.content.Context
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import ru.pohib.playlistplayer.data.TrackEntity
import ru.pohib.playlistplayer.data.TrackSource

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class ListeningHistoryStoreTest {
    private fun track(id: String = "track-1") = TrackEntity(
        id = id,
        playlistId = "playlist-1",
        source = TrackSource.LOCAL,
        artist = "Исполнитель",
        title = "Композиция",
        durationMs = 180_000L,
        localUri = "file:///music/$id.mp3"
    )

    private fun store(name: String = "history-test"): ListeningHistoryStore {
        val context = RuntimeEnvironment.getApplication() as Context
        return ListeningHistoryStore(context.getSharedPreferences(name, Context.MODE_PRIVATE))
    }

    @Test
    fun persistsSessionAndRestoresTrackSnapshot() {
        val first = store()
        val sessionId = first.startSession(track(), now = 1_000L)
        first.addListeningSeconds(sessionId, 42L)

        val restored = store()
        assertEquals("track-1", restored.recentTracks().single().id)
        assertEquals(42L, restored.summary(now = 2_000L, windowMillis = 10_000L).listenedSeconds)
        assertEquals(1, restored.summary(now = 2_000L, windowMillis = 10_000L).trackStarts)
    }

    @Test
    fun summaryCountsOnlySessionsStartedWithinWindow() {
        val history = store("history-window-test")
        val old = history.startSession(track("old"), now = 1_000L)
        history.addListeningSeconds(old, 500L)
        val current = history.startSession(track("current"), now = 10_000L)
        history.addListeningSeconds(current, 30L)

        val summary = history.summary(now = 10_000L, windowMillis = 5_000L)
        assertEquals(30L, summary.listenedSeconds)
        assertEquals(1, summary.trackStarts)
    }

    @Test
    fun recentTracksAreUniqueAndOrderedByLatestSession() {
        val history = store("history-recent-test")
        history.startSession(track("a"), now = 1L)
        history.startSession(track("b"), now = 2L)
        history.startSession(track("a"), now = 3L)

        assertEquals(listOf("a", "b"), history.recentTracks().map { it.id })
    }

    @Test
    fun malformedStoredJsonDoesNotCrashAndCanBeReplaced() {
        val context = RuntimeEnvironment.getApplication() as Context
        val prefs = context.getSharedPreferences("history-corrupt-test", Context.MODE_PRIVATE)
        prefs.edit().putString("listening-history-v1", "{broken").commit()
        val history = ListeningHistoryStore(prefs)

        assertTrue(history.recentTracks().isEmpty())
        history.startSession(track(), now = 100L)
        assertEquals("track-1", history.recentTracks().single().id)
    }


    @Test
    fun displaySettingsDefaultToHiddenAndPersistIndependently() {
        val context = RuntimeEnvironment.getApplication() as Context
        val prefs = context.getSharedPreferences("history-display-settings-test", Context.MODE_PRIVATE)

        assertEquals(
            ListeningHistoryDisplaySettings(showRecentTracks = false, showWeeklyStats = false),
            ListeningHistoryDisplayPreferences.read(prefs)
        )

        ListeningHistoryDisplayPreferences.write(
            prefs,
            ListeningHistoryDisplaySettings(showRecentTracks = false, showWeeklyStats = true)
        )
        assertEquals(
            ListeningHistoryDisplaySettings(showRecentTracks = false, showWeeklyStats = true),
            ListeningHistoryDisplayPreferences.read(prefs)
        )

        ListeningHistoryDisplayPreferences.write(
            prefs,
            ListeningHistoryDisplaySettings(showRecentTracks = false, showWeeklyStats = false)
        )
        assertEquals(
            ListeningHistoryDisplaySettings(showRecentTracks = false, showWeeklyStats = false),
            ListeningHistoryDisplayPreferences.read(prefs)
        )
    }
}
