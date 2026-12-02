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


/** Snapshot produced when the user removes every track after the current one. */
internal data class PlaybackQueueSnapshot<T>(
    val tracks: List<T>,
    val originalTracks: List<T>,
    val currentIndex: Int
)

/**
 * Keeps playback history and the current item, removing only upcoming tracks.
 * The original (pre-shuffle) order is filtered by stable item identity so
 * disabling shuffle cannot resurrect removed future tracks.
 */
internal fun <T, K> clearUpcomingTracks(
    tracks: List<T>,
    currentIndex: Int,
    originalTracks: List<T>,
    keyOf: (T) -> K
): PlaybackQueueSnapshot<T> {
    if (currentIndex !in tracks.indices) {
        return PlaybackQueueSnapshot(emptyList(), emptyList(), 0)
    }
    val retained = tracks.take(currentIndex + 1)
    val retainedKeys = retained.mapTo(mutableSetOf(), keyOf)
    val retainedOriginal = originalTracks.filter { keyOf(it) in retainedKeys }
    return PlaybackQueueSnapshot(
        tracks = retained,
        originalTracks = retainedOriginal.ifEmpty { retained },
        currentIndex = currentIndex
    )
}


/** Returns the edge-scroll direction for a dragged queue item: -1 up, 1 down, 0 idle. */
internal fun queueAutoScrollDirection(
    draggedCenter: Float,
    viewportStart: Float,
    viewportEnd: Float,
    edgeSize: Float
): Int = when {
    edgeSize <= 0f || viewportEnd <= viewportStart -> 0
    draggedCenter < viewportStart + edgeSize -> -1
    draggedCenter > viewportEnd - edgeSize -> 1
    else -> 0
}


/** Scroll offset that places a queue row in the vertical center of its viewport. */
internal fun queueCenterScrollOffset(viewportHeight: Int, itemHeight: Int): Int =
    -((viewportHeight - itemHeight).coerceAtLeast(0) / 2)
