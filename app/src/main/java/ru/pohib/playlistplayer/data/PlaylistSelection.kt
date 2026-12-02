package ru.pohib.playlistplayer.data

/** Pure selection operations used by the playlist management UI. */
object PlaylistSelection {
    fun toggle(selected: Set<String>, playlistId: String): Set<String> =
        if (playlistId in selected) selected - playlistId else selected + playlistId

    fun toggleAll(selected: Set<String>, availableIds: Collection<String>): Set<String> {
        val available = availableIds.toSet()
        return if (available.isNotEmpty() && selected.containsAll(available)) emptySet() else available
    }

    fun retainAvailable(selected: Set<String>, availableIds: Collection<String>): Set<String> =
        selected.intersect(availableIds.toSet())
}
