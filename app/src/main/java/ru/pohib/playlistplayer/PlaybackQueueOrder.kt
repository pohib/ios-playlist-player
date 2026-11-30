package ru.pohib.playlistplayer

/** Returns only the current track and successfully resolved neighbours, in playlist order. */
internal fun <T> orderedQueueTracks(
    tracks: List<T>,
    currentIndex: Int,
    resolvedNeighbourIndexes: Set<Int>
): List<T> {
    if (currentIndex !in tracks.indices) return emptyList()
    return tracks.indices
        .filter { it == currentIndex || it in resolvedNeighbourIndexes }
        .map(tracks::get)
}
