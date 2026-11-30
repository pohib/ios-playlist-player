package ru.pohib.playlistplayer.data

import androidx.room.Room
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class PlaylistDaoOrderingTest {
    private lateinit var database: AppDatabase
    private lateinit var dao: PlaylistDao

    @Before
    fun setUp() {
        database = Room.inMemoryDatabaseBuilder(
            RuntimeEnvironment.getApplication(),
            AppDatabase::class.java
        ).allowMainThreadQueries().build()
        dao = database.playlistDao()
    }

    @After
    fun tearDown() {
        database.close()
    }

    @Test
    fun playlistsKeepFavoritesFirstThenPinnedAndManualOrder() = runBlocking {
        dao.upsertPlaylist(PlaylistEntity(id = "later", title = "Later", sortOrder = 20))
        dao.upsertPlaylist(PlaylistEntity(id = "pinned-later", title = "Pinned later", sortOrder = 20, isPinned = true))
        dao.upsertPlaylist(PlaylistEntity(id = "pinned-first", title = "Pinned first", sortOrder = 1, isPinned = true))
        dao.upsertPlaylist(PlaylistEntity(id = "earlier", title = "Earlier", sortOrder = 1))
        dao.upsertPlaylist(PlaylistEntity(id = LibraryIds.FAVORITES, title = "Избранное", sortOrder = 100))

        assertEquals(
            listOf(LibraryIds.FAVORITES, "pinned-first", "pinned-later", "earlier", "later"),
            dao.getAllPlaylists().map { it.id }
        )
    }

    @Test
    fun tracksAreReturnedInStableManualOrder() = runBlocking {
        dao.upsertPlaylist(PlaylistEntity(id = "playlist", title = "Playlist"))
        dao.upsertTracks(listOf(track("z-track", 1), track("b-track", 0), track("a-track", 0)))

        assertEquals(
            listOf("a-track", "b-track", "z-track"),
            dao.getTracks("playlist").map { it.id }
        )
    }

    @Test
    fun playlistOrderUpdatesPersistInTheObservedOrder() = runBlocking {
        dao.upsertPlaylist(PlaylistEntity(id = "first", title = "First", sortOrder = 0))
        dao.upsertPlaylist(PlaylistEntity(id = "second", title = "Second", sortOrder = 1))

        dao.updatePlaylistOrder("second", 0)
        dao.updatePlaylistOrder("first", 1)

        assertEquals(listOf("second", "first"), dao.getAllPlaylists().map { it.id })
    }

    @Test
    fun replacingPlaylistRemovesStaleTracksAndPersistsIncomingOrder() = runBlocking {
        dao.upsertPlaylist(PlaylistEntity(id = "playlist", title = "Old title"))
        dao.upsertTracks(listOf(track("stale", 0), track("kept", 1)))

        dao.replacePlaylist(
            PlaylistEntity(id = "playlist", title = "Updated title"),
            listOf(track("new-later", 2), track("new-first", 0))
        )

        assertEquals("Updated title", dao.getPlaylist("playlist")?.title)
        assertEquals(listOf("new-first", "new-later"), dao.getTracks("playlist").map { it.id })
    }

    @Test
    fun playlistAndTrackStateSurvivesDatabaseRecreation() = runBlocking {
        val context = RuntimeEnvironment.getApplication()
        val databaseName = "playlist-player-persistence-test.db"
        context.deleteDatabase(databaseName)

        val firstDatabase = Room.databaseBuilder(context, AppDatabase::class.java, databaseName)
            .allowMainThreadQueries()
            .build()
        try {
            firstDatabase.playlistDao().upsertPlaylist(
                PlaylistEntity(id = "persistent", title = "Persistent playlist", sortOrder = 7, isPinned = true)
            )
            firstDatabase.playlistDao().upsertTracks(listOf(track("persistent-track", 3, playlistId = "persistent")))
        } finally {
            firstDatabase.close()
        }

        val reopenedDatabase = Room.databaseBuilder(context, AppDatabase::class.java, databaseName)
            .allowMainThreadQueries()
            .build()
        try {
            assertEquals("Persistent playlist", reopenedDatabase.playlistDao().getPlaylist("persistent")?.title)
            assertEquals(true, reopenedDatabase.playlistDao().getPlaylist("persistent")?.isPinned)
            assertEquals(listOf("persistent-track"), reopenedDatabase.playlistDao().getTracks("persistent").map { it.id })
        } finally {
            reopenedDatabase.close()
            context.deleteDatabase(databaseName)
        }
    }

    private fun track(id: String, order: Int, playlistId: String = "playlist") = TrackEntity(
        id = id,
        playlistId = playlistId,
        source = TrackSource.YANDEX,
        artist = "Artist",
        title = id,
        yandexId = id,
        sortOrder = order
    )
}
