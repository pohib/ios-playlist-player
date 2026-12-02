package ru.pohib.playlistplayer.data

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.assertEquals
import org.json.JSONArray
import org.json.JSONObject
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
    @Test
    fun acceptsValidAnonymousAudioSection() {
        val section = JSONObject().put("list", JSONArray()).put("hasMore", false)
        val parsed = profileAudioSection(JSONObject().put("data", JSONArray().put(section)))
        assertEquals(false, parsed.optBoolean("hasMore", true))
    }

    @Test
    fun acceptsLegacyVkPayloadEnvelope() {
        val section = JSONObject().put("list", JSONArray()).put("hasMore", false)
        val legacyPayload = JSONArray().put(JSONArray().put(0).put(section))
        val parsed = profileAudioSection(JSONObject().put("payload", legacyPayload))
        assertEquals(false, parsed.optBoolean("hasMore", true))
    }

    @Test
    fun acceptsNestedDataEnvelope() {
        val section = JSONObject().put("list", JSONArray()).put("hasMore", true)
        val parsed = profileAudioSection(
            JSONObject().put("data", JSONArray().put(JSONArray().put(section)))
        )
        assertEquals(true, parsed.optBoolean("hasMore", false))
    }

    @Test
    fun distinguishesAnonymousAccessDeniedFromMalformedResponse() {
        val denied = runCatching {
            profileAudioSection(JSONObject().put("data", JSONArray().put(JSONObject.NULL)))
        }.exceptionOrNull()
        assertTrue(denied?.message.orEmpty().contains("анонимный доступ"))

        val malformed = runCatching {
            profileAudioSection(JSONObject().put("data", JSONArray().put(JSONObject())))
        }.exceptionOrNull()
        assertTrue(malformed?.message.orEmpty().contains("раздел аудиозаписей без списка") ||
            malformed?.message.orEmpty().contains("структура ответа"))
    }

    @Test
    fun reportsUnrecognizedResponseEnvelope() {
        val error = runCatching { profileAudioSection(JSONObject()) }.exceptionOrNull()
        assertTrue(error?.message.orEmpty().contains("изменил формат ответа"))
        assertTrue(error?.message.orEmpty().contains("поля ответа"))
    }

    @Test
    fun parsesAudioIdsAndActionHashesFromPublicProfileRows() {
        val row = JSONArray().apply {
            put(456) // audio id
            put(123) // owner id
            repeat(11) { put("") }
            put("x/y/action-hash/a/b/url-hash")
        }
        val list = JSONArray().put(row)
            .put(JSONArray().put("invalid").put("row"))
        assertEquals(listOf("123_456_action-hash_url-hash"), parseProfileAudioIds(list))
    }

}
