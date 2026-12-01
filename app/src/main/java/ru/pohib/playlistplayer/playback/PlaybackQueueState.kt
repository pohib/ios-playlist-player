package ru.pohib.playlistplayer.playback

import org.json.JSONArray
import org.json.JSONObject

/**
 * Durable logical playback state. Only library IDs are stored; audio URLs and credentials
 * are always resolved again from the local library when a session must be reconstructed.
 */
internal data class PlaybackQueueState(
    val trackIds: List<String>,
    val originalTrackIds: List<String>,
    val currentIndex: Int,
    val positionMs: Long,
    val shuffleEnabled: Boolean,
    val repeatMode: Int,
    val playbackSpeed: Float,
    val volume: Float
)

internal object PlaybackQueueStateCodec {
    private const val VERSION = 1

    fun encode(state: PlaybackQueueState): String {
        require(state.trackIds.isNotEmpty())
        require(state.currentIndex in state.trackIds.indices)
        require(state.trackIds.all(String::isNotBlank))
        return JSONObject()
            .put("version", VERSION)
            .put("trackIds", JSONArray(state.trackIds))
            .put("originalTrackIds", JSONArray(state.originalTrackIds))
            .put("currentIndex", state.currentIndex)
            .put("positionMs", state.positionMs.coerceAtLeast(0L))
            .put("shuffleEnabled", state.shuffleEnabled)
            .put("repeatMode", state.repeatMode.coerceIn(0, 2))
            .put("playbackSpeed", state.playbackSpeed.coerceIn(0.5f, 2f).toDouble())
            .put("volume", state.volume.coerceIn(0f, 1f).toDouble())
            .toString()
    }

    fun decode(raw: String?): PlaybackQueueState? = runCatching {
        if (raw.isNullOrBlank()) return null
        val json = JSONObject(raw)
        require(json.optInt("version", -1) == VERSION)
        val trackIds = json.getJSONArray("trackIds").toStringList()
        val originalTrackIds = json.optJSONArray("originalTrackIds")?.toStringList().orEmpty()
        val index = json.getInt("currentIndex")
        require(trackIds.isNotEmpty() && index in trackIds.indices)
        require(trackIds.all(String::isNotBlank))
        PlaybackQueueState(
            trackIds = trackIds,
            originalTrackIds = originalTrackIds.filter(String::isNotBlank),
            currentIndex = index,
            positionMs = json.optLong("positionMs", 0L).coerceAtLeast(0L),
            shuffleEnabled = json.optBoolean("shuffleEnabled", false),
            repeatMode = json.optInt("repeatMode", 0).coerceIn(0, 2),
            playbackSpeed = json.optDouble("playbackSpeed", 1.0).toFloat().coerceIn(0.5f, 2f),
            volume = json.optDouble("volume", 1.0).toFloat().coerceIn(0f, 1f)
        )
    }.getOrNull()

    private fun JSONArray.toStringList(): List<String> =
        List(length()) { index -> optString(index) }
}
