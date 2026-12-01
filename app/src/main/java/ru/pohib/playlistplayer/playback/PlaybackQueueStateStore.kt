package ru.pohib.playlistplayer.playback

import android.content.SharedPreferences

/**
 * Persists the logical queue independently from the Activity and MediaSession lifetimes.
 * Audio URLs and credentials are deliberately never stored here.
 */
internal class PlaybackQueueStateStore(
    private val preferences: SharedPreferences
) {
    fun read(): PlaybackQueueState? {
        val raw = preferences.getString(KEY_QUEUE, null) ?: return null
        val decoded = PlaybackQueueStateCodec.decode(raw)
        if (decoded == null) {
            // Drop corrupt/unsupported snapshots so they are not retried on every launch.
            clear()
        }
        return decoded
    }

    fun write(state: PlaybackQueueState) {
        preferences.edit().putString(KEY_QUEUE, PlaybackQueueStateCodec.encode(state)).apply()
    }

    fun clear() {
        preferences.edit().remove(KEY_QUEUE).apply()
    }

    internal companion object {
        const val KEY_QUEUE = "queue"
    }
}
