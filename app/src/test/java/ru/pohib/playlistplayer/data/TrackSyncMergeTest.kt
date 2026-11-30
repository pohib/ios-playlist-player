package ru.pohib.playlistplayer.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TrackSyncMergeTest {
    @Test
    fun refreshKeepsUserOwnedAudioAndArtworkWhileUpdatingCatalogMetadata() {
        val previous = TrackEntity(
            id = "stable-local-id",
            playlistId = "playlist",
            source = TrackSource.YANDEX,
            artist = "Old artist",
            title = "Old title",
            durationMs = 180_000,
            vkAudioId = "vk:owner_audio",
            localUri = "file:///data/user/0/app/files/offline/audio.mp3",
            localFilename = "audio.mp3",
            coverPath = "/user/covers/custom.jpg",
            offlineDownload = true,
            addedManually = true,
            yandexId = "yandex:track",
            sortOrder = 7
        )
        val remote = TrackEntity(
            id = "remote-id",
            playlistId = "remote-playlist",
            source = TrackSource.YANDEX,
            artist = "Updated artist",
            title = "Updated title",
            durationMs = 181_000,
            yandexId = "yandex:track",
            sortOrder = 0
        )

        val merged = mergeSyncedTrack(remote, previous, "playlist", 99)

        assertEquals(previous.id, merged.id)
        assertEquals("playlist", merged.playlistId)
        assertEquals(7, merged.sortOrder)
        assertEquals("Updated artist", merged.artist)
        assertEquals("Updated title", merged.title)
        assertEquals(181_000L, merged.durationMs)
        assertEquals(previous.vkAudioId, merged.vkAudioId)
        assertEquals(previous.localUri, merged.localUri)
        assertEquals(previous.localFilename, merged.localFilename)
        assertEquals(previous.coverPath, merged.coverPath)
        assertTrue(merged.offlineDownload)
        assertTrue(merged.addedManually)
    }

    @Test
    fun newRemoteTrackUsesPlaylistAndNextOrderWithoutInventingLocalState() {
        val remote = TrackEntity(
            id = "remote-id",
            playlistId = "remote-playlist",
            source = TrackSource.VK,
            artist = "Artist",
            title = "Track",
            vkAudioId = "owner_audio"
        )

        val merged = mergeSyncedTrack(remote, null, "target-playlist", 12)

        assertEquals("remote-id", merged.id)
        assertEquals("target-playlist", merged.playlistId)
        assertEquals(12, merged.sortOrder)
        assertEquals("owner_audio", merged.vkAudioId)
        assertEquals(null, merged.localUri)
        assertEquals(null, merged.localFilename)
        assertEquals(null, merged.coverPath)
        assertFalse(merged.offlineDownload)
        assertFalse(merged.addedManually)
    }

    @Test
    fun refreshKeepsExistingCoverAndAudioBindingButAcceptsRemoteCoverWhenNoCustomCoverExists() {
        val previous = TrackEntity(
            id = "existing",
            playlistId = "playlist",
            source = TrackSource.VK,
            artist = "Artist",
            title = "Track",
            vkAudioId = "audio",
            coverPath = null
        )
        val remote = previous.copy(id = "remote", coverPath = "https://cdn.example/cover.jpg")

        val merged = mergeSyncedTrack(remote, previous, "playlist", 5)

        assertEquals("audio", merged.vkAudioId)
        assertEquals("https://cdn.example/cover.jpg", merged.coverPath)
    }
}
