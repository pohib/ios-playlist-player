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

    @Test
    fun clearUpcomingKeepsPlaybackHistoryAndCurrentTrack() {
        val result = clearUpcomingTracks(
            tracks = listOf("played", "current", "next", "later"),
            currentIndex = 1,
            originalTracks = listOf("played", "current", "next", "later")
        ) { it }

        assertEquals(listOf("played", "current"), result.tracks)
        assertEquals(listOf("played", "current"), result.originalTracks)
        assertEquals(1, result.currentIndex)
    }

    @Test
    fun clearUpcomingFiltersOriginalOrderWithoutResurrectingShuffledFutureItems() {
        val result = clearUpcomingTracks(
            tracks = listOf("current", "third", "first", "second"),
            currentIndex = 1,
            originalTracks = listOf("first", "second", "current", "third")
        ) { it }

        assertEquals(listOf("current", "third"), result.tracks)
        assertEquals(listOf("current", "third"), result.originalTracks)
        assertEquals(1, result.currentIndex)
    }

    @Test
    fun clearUpcomingRejectsInvalidCurrentIndex() {
        val result = clearUpcomingTracks(listOf("one"), 4, listOf("one")) { it }

        assertEquals(emptyList<String>(), result.tracks)
        assertEquals(emptyList<String>(), result.originalTracks)
        assertEquals(0, result.currentIndex)
    }
}
