package ru.pohib.playlistplayer.data

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.assertEquals
import org.junit.Test

class VkProfileLinkTest {
    private val client = VkClient()

    @Test
    fun requiresExplicitAudioScopeForProfileImport() {
        assertTrue(hasVkAudioScope(setOf("audio")))
        assertTrue(hasVkAudioScope(setOf("email", "AUDIO")))
        assertFalse(hasVkAudioScope(emptySet()))
        assertFalse(hasVkAudioScope(setOf("email", "status")))
    }

    @Test
    fun acceptsPublicUserAndCommunityProfileLinks() {
        assertTrue(client.isProfileLink("https://vk.com/durov"))
        assertTrue(client.isProfileLink("https://vk.ru/id1"))
        assertTrue(client.isProfileLink("https://vk.com/club123456"))
        assertTrue(client.isProfileLink("vk.ru/public123456"))
    }

    @Test
    fun rejectsNonProfileVkRoutesAndExternalHosts() {
        assertFalse(client.isProfileLink("https://vk.com/audio_playlist-1_5"))
        assertFalse(client.isProfileLink("https://vk.ru/audio-123_456"))
        assertFalse(client.isProfileLink("https://vk.ru/track/1_2"))
        assertFalse(client.isProfileLink("https://example.com/durov"))
        assertFalse(client.isProfileLink("https://vk.com/"))
    }

}
