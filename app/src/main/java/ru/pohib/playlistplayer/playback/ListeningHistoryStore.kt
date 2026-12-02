package ru.pohib.playlistplayer.playback

import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject
import ru.pohib.playlistplayer.data.TrackEntity
import ru.pohib.playlistplayer.data.TrackSource
import java.util.UUID

data class ListeningSession(
    val id: String,
    val track: TrackEntity,
    val startedAt: Long,
    val listenedSeconds: Long
)

data class ListeningSummary(
    val listenedSeconds: Long,
    val trackStarts: Int
)

class ListeningHistoryStore(
    private val preferences: SharedPreferences,
    private val key: String = "listening-history-v1",
    private val maxSessions: Int = 200
) {
    fun startSession(track: TrackEntity, now: Long = System.currentTimeMillis()): String {
        val id = UUID.randomUUID().toString()
        val sessions = readSessions().toMutableList()
        sessions += ListeningSession(id, track, now, 0L)
        writeSessions(sessions.takeLast(maxSessions))
        return id
    }

    fun addListeningSeconds(sessionId: String, seconds: Long) {
        if (seconds <= 0L) return
        val sessions = readSessions().map { session ->
            if (session.id == sessionId) session.copy(listenedSeconds = session.listenedSeconds + seconds)
            else session
        }
        writeSessions(sessions)
    }

    fun recentTracks(limit: Int = 8): List<TrackEntity> {
        if (limit <= 0) return emptyList()
        return readSessions().asReversed()
            .distinctBy { it.track.id }
            .take(limit)
            .map { it.track }
    }

    fun summary(now: Long = System.currentTimeMillis(), windowMillis: Long = WEEK_MILLIS): ListeningSummary {
        val cutoff = now - windowMillis
        val recent = readSessions().filter { it.startedAt in cutoff..now }
        return ListeningSummary(
            listenedSeconds = recent.sumOf { it.listenedSeconds },
            trackStarts = recent.size
        )
    }

    private fun readSessions(): List<ListeningSession> {
        val raw = preferences.getString(key, null) ?: return emptyList()
        return runCatching {
            val array = JSONArray(raw)
            buildList(array.length()) {
                for (index in 0 until array.length()) {
                    val item = array.getJSONObject(index)
                    add(
                        ListeningSession(
                            id = item.getString("id"),
                            track = item.getJSONObject("track").toTrack(),
                            startedAt = item.getLong("startedAt"),
                            listenedSeconds = item.optLong("listenedSeconds", 0L).coerceAtLeast(0L)
                        )
                    )
                }
            }
        }.getOrDefault(emptyList())
    }

    private fun writeSessions(sessions: List<ListeningSession>) {
        val array = JSONArray()
        sessions.forEach { session ->
            array.put(
                JSONObject()
                    .put("id", session.id)
                    .put("track", session.track.toJson())
                    .put("startedAt", session.startedAt)
                    .put("listenedSeconds", session.listenedSeconds)
            )
        }
        preferences.edit().putString(key, array.toString()).apply()
    }

    private fun TrackEntity.toJson(): JSONObject = JSONObject()
        .put("id", id)
        .put("playlistId", playlistId)
        .put("source", source.name)
        .put("artist", artist)
        .put("title", title)
        .put("durationMs", durationMs)
        .put("coverUrl", coverUrl)
        .put("vkAudioId", vkAudioId)
        .put("localUri", localUri)
        .put("localFilename", localFilename)
        .put("coverPath", coverPath)
        .put("offlineDownload", offlineDownload)
        .put("addedManually", addedManually)
        .put("yandexId", yandexId)
        .put("yandexUrl", yandexUrl)
        .put("appleMusicId", appleMusicId)
        .put("appleMusicUrl", appleMusicUrl)
        .put("sortOrder", sortOrder)

    private fun JSONObject.toTrack(): TrackEntity = TrackEntity(
        id = getString("id"),
        playlistId = getString("playlistId"),
        source = TrackSource.valueOf(getString("source")),
        artist = optString("artist", ""),
        title = optString("title", ""),
        durationMs = optLong("durationMs", 0L),
        coverUrl = optNullableString("coverUrl"),
        vkAudioId = optNullableString("vkAudioId"),
        localUri = optNullableString("localUri"),
        localFilename = optNullableString("localFilename"),
        coverPath = optNullableString("coverPath"),
        offlineDownload = optBoolean("offlineDownload", false),
        addedManually = optBoolean("addedManually", false),
        yandexId = optNullableString("yandexId"),
        yandexUrl = optNullableString("yandexUrl"),
        appleMusicId = optNullableString("appleMusicId"),
        appleMusicUrl = optNullableString("appleMusicUrl"),
        sortOrder = optInt("sortOrder", 0)
    )

    private fun JSONObject.optNullableString(name: String): String? =
        if (isNull(name)) null else optString(name).takeIf { it.isNotBlank() }

    companion object {
        const val WEEK_MILLIS = 7L * 24L * 60L * 60L * 1000L
    }
}


data class ListeningHistoryDisplaySettings(
    val showRecentTracks: Boolean = false,
    val showWeeklyStats: Boolean = false
)

object ListeningHistoryDisplayPreferences {
    private const val RECENT_TRACKS_KEY = "listening_show_recent_tracks"
    private const val WEEKLY_STATS_KEY = "listening_show_weekly_stats"

    fun read(preferences: SharedPreferences): ListeningHistoryDisplaySettings =
        ListeningHistoryDisplaySettings(
            showRecentTracks = preferences.getBoolean(RECENT_TRACKS_KEY, false),
            showWeeklyStats = preferences.getBoolean(WEEKLY_STATS_KEY, false)
        )

    fun write(
        preferences: SharedPreferences,
        settings: ListeningHistoryDisplaySettings
    ) {
        preferences.edit()
            .putBoolean(RECENT_TRACKS_KEY, settings.showRecentTracks)
            .putBoolean(WEEKLY_STATS_KEY, settings.showWeeklyStats)
            .apply()
    }
}
