package ru.pohib.playlistplayer.data

/**
 * Merges a refreshed catalog entry with user-owned state from the existing library row.
 * Catalog metadata stays fresh while local audio links, offline files and custom artwork survive sync.
 */
internal fun mergeSyncedTrack(
    remote: TrackEntity,
    previous: TrackEntity?,
    playlistId: String,
    nextSortOrder: Int
): TrackEntity {
    if (previous == null) {
        return remote.copy(playlistId = playlistId, sortOrder = nextSortOrder)
    }

    return remote.copy(
        id = previous.id,
        playlistId = playlistId,
        sortOrder = previous.sortOrder,
        vkAudioId = previous.vkAudioId ?: remote.vkAudioId,
        localUri = previous.localUri,
        localFilename = previous.localFilename,
        coverPath = previous.coverPath ?: remote.coverPath,
        offlineDownload = previous.offlineDownload,
        addedManually = previous.addedManually
    )
}
