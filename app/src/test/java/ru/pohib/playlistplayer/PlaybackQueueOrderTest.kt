package ru.pohib.playlistplayer

import org.junit.Assert.assertEquals
import org.junit.Test

class PlaybackQueueOrderTest {
    @Test
    fun keepsResolvedTracksAroundTheSelectedTrackInPlaylistOrder() {
        val tracks = listOf("zero", "one", "two", "three", "four")

        assertEquals(
            listOf("zero", "one", "two", "four"),
            orderedQueueTracks(tracks, currentIndex = 2, resolvedNeighbourIndexes = setOf(0, 1, 4))
        )
    }

    @Test
    fun alwaysKeepsTheSelectedTrackEvenWhenNoNeighbourResolved() {
        val tracks = listOf("zero", "one", "two")

        assertEquals(listOf("one"), orderedQueueTracks(tracks, 1, emptySet()))
    }

    @Test
    fun rejectsAnInvalidCurrentIndex() {
        assertEquals(emptyList<String>(), orderedQueueTracks(listOf("zero"), 3, setOf(0)))
    }
}
