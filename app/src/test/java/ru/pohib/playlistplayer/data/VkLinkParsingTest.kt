package ru.pohib.playlistplayer.data

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class VkLinkParsingTest {
    private val client = VkClient()

    @Test
    fun acceptsPublicPlaylistAndIndividualTrackLinks() {
        assertTrue(client.isPlaylistLink("https://vk.ru/audio_playlist-1_5"))
        assertTrue(client.isTrackLink("https://vk.ru/audio-123_456"))
        assertTrue(client.isTrackLink("https://vk.com/track/123_456"))
    }

    @Test
    fun profileLinksAreNotSupportedImportSources() {
        assertFalse(client.isPlaylistLink("https://vk.com/durov"))
        assertFalse(client.isTrackLink("https://vk.com/durov"))
        assertFalse(client.isPlaylistLink("https://vk.ru/id1"))
        assertFalse(client.isTrackLink("https://vk.ru/id1"))
    }
}
