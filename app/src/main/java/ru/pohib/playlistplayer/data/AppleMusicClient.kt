package ru.pohib.playlistplayer.data

import android.net.Uri
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.TimeUnit

data class AppleMusicPlaylistImport(
    val id: String,
    val title: String,
    val url: String,
    val tracks: List<TrackEntity>
)

data class AppleMusicLink(
    val storefront: String,
    val id: String,
    val isPlaylist: Boolean
)

/**
 * Imports Apple Music catalog metadata only. Protected audio is never resolved or downloaded.
 * Developer tokens are supplied by the user; the signing private key must stay on a trusted server.
 */
class AppleMusicClient(private val developerToken: String) {
    private val http = OkHttpClient.Builder()
        .callTimeout(45, TimeUnit.SECONDS)
        .build()

    fun parseLink(raw: String): AppleMusicLink? {
        var value = raw.trim().trimEnd('.', ',', ';', ')', '>', '"', '\'')
        if (!value.startsWith("http://", true) && !value.startsWith("https://", true)) {
            value = "https://$value"
        }
        val uri = runCatching { Uri.parse(value) }.getOrNull() ?: return null
        val host = uri.host?.lowercase() ?: return null
        if (host != "music.apple.com" && !host.endsWith(".music.apple.com")) return null
        val parts = uri.pathSegments.filter(String::isNotBlank)
        if (parts.size < 2) return null
        val storefront = parts.first().lowercase()
        if (!storefront.matches(Regex("[a-z]{2}"))) return null

        val querySongId = uri.getQueryParameter("i")?.takeIf(String::isNotBlank)
        if (querySongId != null) return AppleMusicLink(storefront, querySongId, false)

        val playlistIndex = parts.indexOf("playlist")
        if (playlistIndex >= 0 && parts.last().isNotBlank()) {
            return AppleMusicLink(storefront, parts.last(), true)
        }
        val songIndex = parts.indexOf("song")
        if (songIndex >= 0 && parts.last().isNotBlank()) {
            return AppleMusicLink(storefront, parts.last(), false)
        }
        return null
    }

    suspend fun importLink(raw: String): Result<Any> = runCatching {
        require(developerToken.isNotBlank()) {
            "Добавь Developer Token Apple Music в настройках приложения."
        }
        val link = parseLink(raw)
            ?: throw IllegalArgumentException("Не удалось распознать ссылку Apple Music. Нужна ссылка на песню или плейлист.")
        if (link.isPlaylist) importPlaylist(link) else importSong(link, raw)
    }

    private fun importPlaylist(link: AppleMusicLink): AppleMusicPlaylistImport {
        val root = requestJson("https://api.music.apple.com/v1/catalog/${link.storefront}/playlists/${Uri.encode(link.id)}?include=tracks")
        val item = root.optJSONArray("data")?.optJSONObject(0)
            ?: throw IOException("Apple Music не вернул плейлист. Проверь ссылку и доступность в регионе.")
        val attributes = item.optJSONObject("attributes") ?: JSONObject()
        val playlistId = item.optString("id", link.id)
        val title = attributes.optString("name").ifBlank { "Плейлист Apple Music" }
        val canonicalUrl = attributes.optString("url").ifBlank { "https://music.apple.com/${link.storefront}/playlist/${Uri.encode(playlistId)}" }
        val relationship = item.optJSONObject("relationships")?.optJSONObject("tracks")
        val tracks = mutableListOf<TrackEntity>()
        relationship?.optJSONArray("data")?.let { appendTracks(it, tracks) }

        var next = relationship?.optString("next").orEmpty()
        var pageCount = 0
        while (next.isNotBlank() && pageCount < 100) {
            val nextUrl = if (next.startsWith("http")) next else "https://api.music.apple.com$next"
            if (!nextUrl.startsWith("https://api.music.apple.com/")) {
                throw IOException("Apple Music вернул недопустимую ссылку пагинации.")
            }
            val page = requestJson(nextUrl)
            page.optJSONArray("data")?.let { appendTracks(it, tracks) }
            next = page.optString("next")
            pageCount++
        }
        return AppleMusicPlaylistImport(playlistId, title, canonicalUrl, tracks.distinctBy { it.appleMusicId })
    }

    private fun importSong(link: AppleMusicLink, raw: String): TrackEntity {
        val url = "https://api.music.apple.com/v1/catalog/${link.storefront}/songs/${Uri.encode(link.id)}"
        val item = requestJson(url).optJSONArray("data")?.optJSONObject(0)
            ?: throw IOException("Apple Music не нашёл эту песню в выбранном регионе.")
        val tracks = mutableListOf<TrackEntity>()
        appendTracks(org.json.JSONArray().put(item), tracks)
        return tracks.firstOrNull()?.copy(appleMusicUrl = raw)
            ?: throw IOException("Apple Music вернул неподдерживаемый тип записи.")
    }

    private fun appendTracks(data: org.json.JSONArray, destination: MutableList<TrackEntity>) {
        for (index in 0 until data.length()) {
            val item = data.optJSONObject(index) ?: continue
            if (item.optString("type") != "songs") continue
            val attributes = item.optJSONObject("attributes") ?: continue
            val id = item.optString("id").takeIf(String::isNotBlank) ?: continue
            val artwork = attributes.optJSONObject("artwork")
            val artworkUrl = artwork?.optString("url")?.takeIf(String::isNotBlank)
                ?.replace("{w}", "600")?.replace("{h}", "600")
                ?.replace("{f}", "jpg")
            destination += TrackEntity(
                id = java.util.UUID.randomUUID().toString(),
                playlistId = "",
                source = TrackSource.APPLE_MUSIC,
                artist = attributes.optString("artistName").ifBlank { "Неизвестный исполнитель" },
                title = attributes.optString("name").ifBlank { "Без названия" },
                durationMs = attributes.optLong("durationInMillis", 0L).coerceAtLeast(0L),
                coverUrl = artworkUrl,
                appleMusicId = id,
                appleMusicUrl = attributes.optString("url").takeIf(String::isNotBlank),
                sortOrder = destination.size
            )
        }
    }

    private fun requestJson(url: String): JSONObject {
        val request = Request.Builder()
            .url(url)
            .header("Authorization", "Bearer ${developerToken.trim()}")
            .header("Accept", "application/json")
            .get()
            .build()
        http.newCall(request).execute().use { response ->
            val body = response.body?.string().orEmpty()
            if (!response.isSuccessful) {
                val detail = runCatching {
                    JSONObject(body).optJSONArray("errors")?.optJSONObject(0)?.let { error ->
                        sequenceOf(error.optString("detail"), error.optString("title"), error.optString("code"))
                            .map(String::trim)
                            .firstOrNull { it.isNotBlank() && it != "null" }
                    }
                }.getOrNull()
                val reason = when (response.code) {
                    400 -> "Apple Music не принял параметры запроса. Проверь ссылку и storefront."
                    401 -> "Developer Token Apple Music недействителен или истёк."
                    403 -> "Apple Music отклонил запрос. Проверь права Developer Token и регион."
                    404 -> "Запись Apple Music не найдена."
                    429 -> "Apple Music временно ограничил частоту запросов. Повтори попытку позже."
                    in 500..599 -> "Сервис Apple Music временно недоступен."
                    else -> "Ошибка Apple Music API (HTTP ${response.code})."
                }
                throw IOException(reason + (detail?.takeIf(String::isNotBlank)?.let { " $it" } ?: ""))
            }
            return runCatching { JSONObject(body) }
                .getOrElse { throw IOException("Apple Music вернул некорректный JSON.") }
        }
    }
}
