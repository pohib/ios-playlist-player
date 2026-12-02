package ru.pohib.playlistplayer.data

import org.junit.Assert.assertEquals
import org.junit.Test

class PlaylistSelectionTest {
    @Test
    fun toggleAddsAndRemovesPlaylist() {
        assertEquals(setOf("a"), PlaylistSelection.toggle(emptySet(), "a"))
        assertEquals(emptySet<String>(), PlaylistSelection.toggle(setOf("a"), "a"))
    }

    @Test
    fun toggleAllSelectsAvailableAndClearsWhenAllSelected() {
        assertEquals(setOf("a", "b"), PlaylistSelection.toggleAll(setOf("stale"), listOf("a", "b")))
        assertEquals(emptySet<String>(), PlaylistSelection.toggleAll(setOf("a", "b"), listOf("a", "b")))
    }

    @Test
    fun retainAvailableDropsDeletedPlaylistIds() {
        assertEquals(setOf("b"), PlaylistSelection.retainAvailable(setOf("a", "b"), listOf("b", "c")))
    }

    @Test
    fun bulkPinPinsMixedSelectionAndUnpinsWhenAllArePinned() {
        assertEquals(true, PlaylistSelection.targetPinnedState(listOf(true, false, true)))
        assertEquals(false, PlaylistSelection.targetPinnedState(listOf(true, true)))
        assertEquals(null, PlaylistSelection.targetPinnedState(emptyList()))
    }

    @Test
    fun toggleAllWithNoPlaylistsRemainsEmpty() {
        assertEquals(emptySet<String>(), PlaylistSelection.toggleAll(setOf("stale"), emptyList()))
    }
}
