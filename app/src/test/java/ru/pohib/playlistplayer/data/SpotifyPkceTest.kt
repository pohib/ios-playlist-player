package ru.pohib.playlistplayer.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SpotifyPkceTest {
    @Test
    fun challengeMatchesRfc7636S256Example() {
        val verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
        assertEquals("E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM", SpotifyPkce.challenge(verifier))
    }

    @Test
    fun generatedVerifierAndStateAreUrlSafeAndIndependent() {
        val verifier = SpotifyPkce.randomUrlSafe(48)
        val state = SpotifyPkce.randomUrlSafe()
        assertTrue(verifier.length >= 43)
        assertTrue(verifier.matches(Regex("^[A-Za-z0-9_-]+$")))
        assertTrue(state.matches(Regex("^[A-Za-z0-9_-]+$")))
        assertNotEquals(verifier, state)
    }

    @Test
    fun authorizationUrlContainsPkceAndReadOnlyScopes() {
        val url = SpotifyPkce.authorizationUrl(
            "client id", "ru.pohib.playlistplayer://spotify-callback",
            "state-value", "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
        )
        assertTrue(url.startsWith("https://accounts.spotify.com/authorize?"))
        assertTrue(url.contains("code_challenge_method=S256"))
        assertTrue(url.contains("code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"))
        assertTrue(url.contains("playlist-read-private"))
        assertTrue(url.contains("user-library-read"))
        assertTrue(!url.contains("playlist-modify"))
        assertTrue(url.contains("redirect_uri=ru.pohib.playlistplayer%3A%2F%2Fspotify-callback"))
    }
}
