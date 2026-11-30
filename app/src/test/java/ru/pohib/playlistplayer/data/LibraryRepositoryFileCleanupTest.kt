package ru.pohib.playlistplayer.data

import android.net.Uri
import androidx.room.Room
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.io.File

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class LibraryRepositoryFileCleanupTest {
    private lateinit var database: AppDatabase
    private lateinit var repository: LibraryRepository
    private lateinit var audioDirectory: File

    @Before
    fun setUp() {
        val context = RuntimeEnvironment.getApplication()
        database = Room.inMemoryDatabaseBuilder(context, AppDatabase::class.java)
            .allowMainThreadQueries()
            .build()
        repository = LibraryRepository(context, database.playlistDao())
        audioDirectory = File(context.filesDir, "audio").apply { mkdirs() }
    }

    @After
    fun tearDown() {
        database.close()
    }

    @Test
    fun deleteTrackRemovesUnreferencedManagedAudio() = runBlocking {
        val audio = File(audioDirectory, "single.mp3").apply { writeBytes(ByteArray(2048)) }
        database.playlistDao().upsertPlaylist(PlaylistEntity(id = "playlist", title = "Playlist"))
        database.playlistDao().upsertTracks(listOf(track("track", "playlist", audio)))

        repository.deleteTrack("track")

        assertFalse("Unreferenced managed audio must be removed", audio.exists())
        assertTrue(database.playlistDao().getTrack("track") == null)
    }

    @Test
    fun deleteTrackPreservesAudioReferencedByAnotherLibraryEntry() = runBlocking {
        val audio = File(audioDirectory, "shared.mp3").apply { writeBytes(ByteArray(2048)) }
        database.playlistDao().upsertPlaylist(PlaylistEntity(id = "playlist", title = "Playlist"))
        database.playlistDao().upsertPlaylist(PlaylistEntity(id = LibraryIds.FAVORITES, title = "Избранное"))
        database.playlistDao().upsertTracks(listOf(
            track("original", "playlist", audio),
            track("favorite-copy", LibraryIds.FAVORITES, audio)
        ))

        repository.deleteTrack("original")

        assertTrue("Shared audio must remain available", audio.exists())
        assertTrue(database.playlistDao().getTrack("favorite-copy") != null)
    }

    @Test
    fun deletePlaylistPreservesAudioUsedOutsidePlaylist() = runBlocking {
        val audio = File(audioDirectory, "favorite.mp3").apply { writeBytes(ByteArray(2048)) }
        database.playlistDao().upsertPlaylist(PlaylistEntity(id = "source", title = "Source"))
        database.playlistDao().upsertPlaylist(PlaylistEntity(id = LibraryIds.FAVORITES, title = "Избранное"))
        database.playlistDao().upsertTracks(listOf(
            track("source-track", "source", audio),
            track("favorite-copy", LibraryIds.FAVORITES, audio)
        ))

        repository.deletePlaylist("source")

        assertTrue("Deleting a playlist must not break a favorite copy", audio.exists())
        assertTrue(database.playlistDao().getTrack("favorite-copy") != null)
        assertTrue(database.playlistDao().getPlaylist("source") == null)
    }

    @Test
    fun deleteTrackDoesNotDeleteFilesOutsideManagedAudioDirectory() = runBlocking {
        val context = RuntimeEnvironment.getApplication()
        val external = File(context.filesDir, "user-owned.mp3").apply { writeBytes(ByteArray(2048)) }
        database.playlistDao().upsertPlaylist(PlaylistEntity(id = "playlist", title = "Playlist"))
        database.playlistDao().upsertTracks(listOf(
            TrackEntity(
                id = "external-track",
                playlistId = "playlist",
                source = TrackSource.YANDEX,
                artist = "Artist",
                title = "Track",
                localUri = Uri.fromFile(external).toString(),
                localFilename = external.name
            )
        ))

        repository.deleteTrack("external-track")

        assertTrue("Repository cleanup must stay inside its managed audio directory", external.exists())
    }

    @Test
    fun toggleFavoriteAddsAndRemovesCopyWithoutDeletingSource() = runBlocking {
        database.playlistDao().upsertPlaylist(PlaylistEntity(id = "playlist", title = "Playlist"))
        val source = TrackEntity(
            id = "source-track",
            playlistId = "playlist",
            source = TrackSource.YANDEX,
            artist = "Artist",
            title = "Track",
            yandexId = "yandex-track"
        )
        database.playlistDao().upsertTracks(listOf(source))

        repository.toggleFavorite(source)

        val favorite = database.playlistDao().getTracks(LibraryIds.FAVORITES).single()
        assertTrue(favorite.id != source.id)
        assertTrue(favorite.addedManually)
        assertTrue(database.playlistDao().getTrack(source.id) != null)

        repository.toggleFavorite(source)

        assertTrue(database.playlistDao().getTracks(LibraryIds.FAVORITES).isEmpty())
        assertTrue(database.playlistDao().getTrack(source.id) != null)
    }

    @Test
    fun copyingTracksKeepsSourceAndCreatesTargetEntry() = runBlocking {
        database.playlistDao().upsertPlaylist(PlaylistEntity(id = "source", title = "Source"))
        database.playlistDao().upsertPlaylist(PlaylistEntity(id = "target", title = "Target"))
        val source = TrackEntity(
            id = "source-track",
            playlistId = "source",
            source = TrackSource.YANDEX,
            artist = "Artist",
            title = "Track",
            yandexId = "yandex-track"
        )
        database.playlistDao().upsertTracks(listOf(source))

        repository.transferTracks(listOf(source), "target", move = false)

        assertTrue(database.playlistDao().getTracks("source").single().id == source.id)
        val copied = database.playlistDao().getTracks("target").single()
        assertTrue(copied.id != source.id)
        assertTrue(copied.yandexId == source.yandexId)
    }

    @Test
    fun movingTracksUpdatesPlaylistWithoutDuplicatingEntry() = runBlocking {
        database.playlistDao().upsertPlaylist(PlaylistEntity(id = "source", title = "Source"))
        database.playlistDao().upsertPlaylist(PlaylistEntity(id = "target", title = "Target"))
        val source = TrackEntity(
            id = "source-track",
            playlistId = "source",
            source = TrackSource.YANDEX,
            artist = "Artist",
            title = "Track",
            yandexId = "yandex-track"
        )
        database.playlistDao().upsertTracks(listOf(source))

        repository.transferTracks(listOf(source), "target", move = true)

        assertTrue(database.playlistDao().getTracks("source").isEmpty())
        val moved = database.playlistDao().getTracks("target").single()
        assertTrue(moved.id == source.id)
        assertTrue(moved.playlistId == "target")
    }

    @Test
    fun syncingAwayMissingTrackDeletesItsUnreferencedOfflineFile() = runBlocking {
        val context = RuntimeEnvironment.getApplication()
        val offlineDirectory = File(context.filesDir, "offline").apply { mkdirs() }
        val audio = File(offlineDirectory, "removed.mp3").apply { writeBytes(ByteArray(2048)) }
        val playlist = PlaylistEntity(id = "synced", title = "Synced")
        val removed = TrackEntity(
            id = "removed-track",
            playlistId = playlist.id,
            source = TrackSource.YANDEX,
            artist = "Artist",
            title = "Removed",
            localUri = Uri.fromFile(audio).toString(),
            localFilename = audio.name,
            offlineDownload = true
        )
        database.playlistDao().upsertPlaylist(playlist)
        database.playlistDao().upsertTracks(listOf(removed))

        repository.replaceSyncedPlaylist(playlist, listOf(removed), emptyList())

        assertFalse("Removed offline audio must not become an orphan", audio.exists())
        assertTrue(database.playlistDao().getTracks(playlist.id).isEmpty())
    }

    @Test
    fun syncingAwayTrackPreservesOfflineFileStillUsedByAnotherPlaylist() = runBlocking {
        val context = RuntimeEnvironment.getApplication()
        val offlineDirectory = File(context.filesDir, "offline").apply { mkdirs() }
        val shared = File(offlineDirectory, "shared-sync.mp3").apply { writeBytes(ByteArray(2048)) }
        val synced = PlaylistEntity(id = "synced", title = "Synced")
        val other = PlaylistEntity(id = "other", title = "Other")
        val removed = TrackEntity(
            id = "removed-track",
            playlistId = synced.id,
            source = TrackSource.YANDEX,
            artist = "Artist",
            title = "Removed",
            localUri = Uri.fromFile(shared).toString(),
            localFilename = shared.name,
            offlineDownload = true
        )
        val reference = removed.copy(
            id = "other-reference",
            playlistId = other.id,
            title = "Still used",
            offlineDownload = false
        )
        database.playlistDao().upsertPlaylist(synced)
        database.playlistDao().upsertPlaylist(other)
        database.playlistDao().upsertTracks(listOf(removed, reference))

        repository.replaceSyncedPlaylist(synced, listOf(removed), emptyList())

        assertTrue("A remaining library reference must keep the file", shared.exists())
        assertTrue(database.playlistDao().getTrack(reference.id) != null)
    }

    @Test
    fun syncingAwayTrackDeletesOnlyItsManagedLocalAudioAndCover() = runBlocking {
        val context = RuntimeEnvironment.getApplication()
        val playlist = PlaylistEntity(id = "synced", title = "Synced")
        val audioFolder = File(context.filesDir, "audio/${playlist.id}").apply { mkdirs() }
        val audio = File(audioFolder, "removed.mp3").apply { writeBytes(ByteArray(2048)) }
        val cover = File(audioFolder, "removed.cover").apply { writeBytes(ByteArray(2048)) }
        val removed = TrackEntity(
            id = "removed-track",
            playlistId = playlist.id,
            source = TrackSource.YANDEX,
            artist = "Artist",
            title = "Removed",
            localUri = Uri.fromFile(audio).toString(),
            localFilename = audio.name,
            coverPath = cover.absolutePath
        )
        database.playlistDao().upsertPlaylist(playlist)
        database.playlistDao().upsertTracks(listOf(removed))

        repository.replaceSyncedPlaylist(playlist, listOf(removed), emptyList())

        assertFalse("Removed app-managed audio must be deleted", audio.exists())
        assertFalse("Unreferenced managed artwork must be deleted", cover.exists())
    }

    @Test
    fun clearPlaylistOfflineDownloadsOnlyClearsSelectedPlaylistAndPreservesSharedFiles() = runBlocking {
        val context = RuntimeEnvironment.getApplication()
        val offlineDirectory = File(context.filesDir, "offline").apply { mkdirs() }
        val shared = File(offlineDirectory, "playlist-shared.mp3").apply { writeBytes(ByteArray(2048)) }
        val selected = PlaylistEntity(id = "selected", title = "Selected")
        val other = PlaylistEntity(id = "other", title = "Other")
        val selectedOffline = TrackEntity(
            id = "selected-offline", playlistId = selected.id, source = TrackSource.YANDEX,
            artist = "Artist", title = "Offline", localUri = Uri.fromFile(shared).toString(),
            localFilename = shared.name, offlineDownload = true
        )
        val otherReference = selectedOffline.copy(
            id = "other-reference", playlistId = other.id, title = "Still referenced", offlineDownload = false
        )
        database.playlistDao().upsertPlaylist(selected)
        database.playlistDao().upsertPlaylist(other)
        database.playlistDao().upsertTracks(listOf(selectedOffline, otherReference))

        val removed = repository.clearPlaylistOfflineDownloads(selected.id)

        assertTrue(removed == 1)
        assertTrue(shared.exists())
        assertTrue(database.playlistDao().getTrack(selectedOffline.id)?.offlineDownload == false)
        assertTrue(database.playlistDao().getTrack(selectedOffline.id)?.localUri == null)
        assertTrue(database.playlistDao().getTrack(otherReference.id)?.localUri == Uri.fromFile(shared).toString())
    }

    private fun track(id: String, playlistId: String, audio: File) = TrackEntity(
        id = id,
        playlistId = playlistId,
        source = TrackSource.YANDEX,
        artist = "Artist",
        title = id,
        localUri = Uri.fromFile(audio).toString(),
        localFilename = audio.name
    )

    @Test
    fun clearOfflineDownloadsPreservesFilesStillReferencedByOtherTracks() = runBlocking {
        val context = RuntimeEnvironment.getApplication()
        val offlineDirectory = File(context.filesDir, "offline").apply { mkdirs() }
        val shared = File(offlineDirectory, "shared.mp3").apply { writeBytes(ByteArray(2048)) }
        database.playlistDao().upsertPlaylist(PlaylistEntity(id = "downloaded", title = "Downloaded"))
        database.playlistDao().upsertPlaylist(PlaylistEntity(id = "linked", title = "Linked"))
        database.playlistDao().upsertTracks(listOf(
            TrackEntity(
                id = "offline-copy",
                playlistId = "downloaded",
                source = TrackSource.YANDEX,
                artist = "Artist",
                title = "Offline",
                localUri = Uri.fromFile(shared).toString(),
                localFilename = shared.name,
                offlineDownload = true
            ),
            TrackEntity(
                id = "linked-copy",
                playlistId = "linked",
                source = TrackSource.YANDEX,
                artist = "Artist",
                title = "Linked",
                localUri = Uri.fromFile(shared).toString(),
                localFilename = shared.name
            )
        ))

        val removed = repository.clearOfflineDownloads()

        assertTrue("The non-offline library entry must keep its shared file", shared.exists())
        assertTrue(removed == 1)
        assertTrue(database.playlistDao().getTrack("offline-copy")?.localUri == null)
        assertTrue(database.playlistDao().getTrack("offline-copy")?.offlineDownload == false)
        assertTrue(database.playlistDao().getTrack("linked-copy")?.localUri == Uri.fromFile(shared).toString())
    }

    @Test
    fun clearOfflineDownloadsDeletesOrphanedFilesAndResetsOfflineEntries() = runBlocking {
        val context = RuntimeEnvironment.getApplication()
        val offlineDirectory = File(context.filesDir, "offline").apply { mkdirs() }
        val orphan = File(offlineDirectory, "orphan.mp3").apply { writeBytes(ByteArray(2048)) }
        database.playlistDao().upsertPlaylist(PlaylistEntity(id = "downloaded", title = "Downloaded"))
        database.playlistDao().upsertTracks(listOf(
            TrackEntity(
                id = "offline-copy",
                playlistId = "downloaded",
                source = TrackSource.YANDEX,
                artist = "Artist",
                title = "Offline",
                localUri = Uri.fromFile(orphan).toString(),
                localFilename = orphan.name,
                offlineDownload = true
            )
        ))

        val removed = repository.clearOfflineDownloads()

        assertTrue(removed == 1)
        assertFalse("Unreferenced offline files should be removed", orphan.exists())
        val updated = database.playlistDao().getTrack("offline-copy")
        assertTrue(updated?.localUri == null)
        assertTrue(updated?.localFilename == null)
        assertTrue(updated?.offlineDownload == false)
    }

}
