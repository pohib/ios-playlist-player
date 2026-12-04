package ru.pohib.playlistplayer.data

import android.content.Context
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject
import java.util.concurrent.TimeUnit

data class SpotifyPlaylistSummary(
    val id: String,
    val name: String,
    val trackCount: Int,
    val imageUrl: String?,
    val externalUrl: String?
)

data class SpotifyTrackSummary(
    val id: String,
    val title: String,
    val artist: String,
    val album: String?,
    val durationMs: Long,
    val coverUrl: String?,
    val externalUrl: String?
)

internal data class SpotifyPage<T>(val items: List<T>, val next: String?)

internal fun spotifyTrackWebUrl(trackId: String): String? =
    trackId.takeIf { it.matches(Regex("^[A-Za-z0-9]{22}$")) }
        ?.let { "https://open.spotify.com/track/$it" }

internal fun spotifyPlaylistWebUrl(playlistId: String): String? =
    playlistId.takeIf { it.matches(Regex("^[A-Za-z0-9]{22}$")) }
        ?.let { "https://open.spotify.com/playlist/$it" }

internal fun parseSpotifyPlaylistPage(body: String): SpotifyPage<SpotifyPlaylistSummary> {
    val json = JSONObject(body)
    val items = json.optJSONArray("items") ?: org.json.JSONArray()
    val parsed = buildList {
        for (index in 0 until items.length()) {
            val item = items.optJSONObject(index) ?: continue
            val id = item.optString("id").takeIf(String::isNotBlank) ?: continue
            val name = item.optString("name").ifBlank { "Без названия" }
            val tracks = item.optJSONObject("tracks")?.optInt("total", 0) ?: 0
            val images = item.optJSONArray("images")
            val image = images?.optJSONObject(0)?.optString("url")?.takeIf(String::isNotBlank)
            val external = item.optJSONObject("external_urls")?.optString("spotify")
                ?.takeIf(String::isNotBlank)
            add(SpotifyPlaylistSummary(id, name, tracks.coerceAtLeast(0), image, external))
        }
    }
    return SpotifyPage(parsed, json.optString("next").takeIf(String::isNotBlank))
}

internal fun parseSpotifyTrackPage(body: String): SpotifyPage<SpotifyTrackSummary> {
    val json = JSONObject(body)
    val items = json.optJSONArray("items") ?: org.json.JSONArray()
    val parsed = buildList {
        for (index in 0 until items.length()) {
            val wrapper = items.optJSONObject(index) ?: continue
            val track = wrapper.optJSONObject("track") ?: wrapper
            if (track.optBoolean("is_local", false)) continue
            val id = track.optString("id").takeIf(String::isNotBlank) ?: continue
            val title = track.optString("name").ifBlank { "Без названия" }
            val artists = track.optJSONArray("artists")
            val artist = buildList {
                for (artistIndex in 0 until (artists?.length() ?: 0)) {
                    artists?.optJSONObject(artistIndex)?.optString("name")
                        ?.takeIf(String::isNotBlank)?.let(::add)
                }
            }.joinToString(", ").ifBlank { "Неизвестный исполнитель" }
            val albumObject = track.optJSONObject("album")
            val album = albumObject?.optString("name")?.takeIf(String::isNotBlank)
            val images = albumObject?.optJSONArray("images")
            val cover = images?.optJSONObject(0)?.optString("url")?.takeIf(String::isNotBlank)
            val external = track.optJSONObject("external_urls")?.optString("spotify")
                ?.takeIf(String::isNotBlank)
            add(
                SpotifyTrackSummary(
                    id = id,
                    title = title,
                    artist = artist,
                    album = album,
                    durationMs = track.optLong("duration_ms", 0L).coerceAtLeast(0L),
                    coverUrl = cover,
                    externalUrl = external
                )
            )
        }
    }
    return SpotifyPage(parsed, json.optString("next").takeIf(String::isNotBlank))
}

/** Read-only Spotify Web API client. All requests use the user's PKCE token and follow pagination. */
class SpotifyApiClient(
    private val context: Context,
    private val clientId: String,
    private val oauth: SpotifyOAuthClient = SpotifyOAuthClient(),
    private val http: OkHttpClient = OkHttpClient.Builder()
        .callTimeout(30, TimeUnit.SECONDS)
        .connectTimeout(15, TimeUnit.SECONDS)
        .build()
) {
    fun fetchUserPlaylists(): List<SpotifyPlaylistSummary> {
        val result = mutableListOf<SpotifyPlaylistSummary>()
        var offset = 0
        while (true) {
            val page = get("/v1/me/playlists?limit=50&offset=$offset", ::parseSpotifyPlaylistPage)
            result += page.items
            if (page.next == null || page.items.isEmpty()) break
            offset += page.items.size
        }
        return result
    }

    fun fetchPlaylistTracks(playlistId: String): List<SpotifyTrackSummary> {
        require(playlistId.matches(Regex("^[A-Za-z0-9]{22}$"))) { "Некорректный ID плейлиста Spotify." }
        return fetchPages("/v1/playlists/$playlistId/tracks?limit=100", ::parseSpotifyTrackPage)
    }

    fun fetchSavedTracks(): List<SpotifyTrackSummary> =
        fetchPages("/v1/me/tracks?limit=50", ::parseSpotifyTrackPage)

    private fun <T> fetchPages(path: String, parser: (String) -> SpotifyPage<T>): List<T> {
        val result = mutableListOf<T>()
        var offset = 0
        while (true) {
            val separator = if ('?' in path) "&" else "?"
            val page = get("$path$separator" + "offset=$offset", parser)
            result += page.items
            if (page.next == null || page.items.isEmpty()) break
            offset += page.items.size
        }
        return result
    }

    private fun <T> get(path: String, parser: (String) -> SpotifyPage<T>): SpotifyPage<T> {
        require(clientId.isNotBlank()) { "Не указан Spotify Client ID." }
        val token = oauth.refreshIfNeeded(context, clientId).accessToken
        val request = Request.Builder()
            .url("https://api.spotify.com$path")
            .header("Authorization", "Bearer $token")
            .header("Accept", "application/json")
            .get()
            .build()
        http.newCall(request).execute().use { response ->
            val body = response.body?.string().orEmpty()
            if (!response.isSuccessful) {
                val detail = runCatching {
                    JSONObject(body).optJSONObject("error")?.optString("message")
                        ?.takeIf(String::isNotBlank)
                }.getOrNull()
                throw IllegalStateException(
                    detail ?: when (response.code) {
                        401 -> "Spotify отклонил токен. Переподключи аккаунт."
                        403 -> "Spotify запретил доступ к этим данным. Проверь разрешения приложения."
                        429 -> "Spotify ограничил частоту запросов. Повтори попытку позже."
                        else -> "Ошибка Spotify Web API (HTTP ${response.code})."
                    }
                )
            }
            return parser(body)
        }
    }
}
