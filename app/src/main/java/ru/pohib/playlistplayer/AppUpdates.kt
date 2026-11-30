package ru.pohib.playlistplayer

import android.content.Context
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant

data class AppUpdateInfo(
    val version: String,
    val currentVersion: String,
    val releaseNotes: String,
    val releaseUrl: String,
    val hasAndroidApk: Boolean,
    val isNewer: Boolean
)

fun checkLatestAppRelease(context: Context): AppUpdateInfo {
    val connection = (URL("https://api.github.com/repos/pohib/ios-playlist-player/releases/tags/android-latest").openConnection() as HttpURLConnection).apply {
        requestMethod = "GET"
        connectTimeout = 10_000
        readTimeout = 10_000
        setRequestProperty("Accept", "application/vnd.github+json")
        setRequestProperty("User-Agent", "Playlist-Player-Android")
    }
    try {
        val status = connection.responseCode
        if (status !in 200..299) {
            throw IOException(if (status == 404) "Android-релиз пока не опубликован." else "GitHub вернул HTTP $status. Попробуй позже.")
        }
        val release = JSONObject(connection.inputStream.bufferedReader().use { it.readText() })
        val releaseName = release.optString("name").ifBlank { "Android — latest build" }
        val releaseUrl = release.optString("html_url")
        val assets = release.optJSONArray("assets")
        val hasAndroidApk = assets != null && (0 until assets.length()).any { index ->
            assets.optJSONObject(index)?.optString("name")?.endsWith(".apk", ignoreCase = true) == true
        }
        if (releaseUrl.isBlank()) throw IOException("GitHub Release не содержит ссылки.")
        @Suppress("DEPRECATION")
        val packageInfo = context.packageManager.getPackageInfo(context.packageName, 0)
        val current = packageInfo.versionName ?: "0.0.0"
        val publishedAt = runCatching { Instant.parse(release.optString("published_at")).toEpochMilli() }.getOrDefault(0L)
        return AppUpdateInfo(
            version = releaseName,
            currentVersion = current,
            releaseNotes = release.optString("body").trim(),
            releaseUrl = releaseUrl,
            hasAndroidApk = hasAndroidApk,
            isNewer = hasAndroidApk && publishedAt > packageInfo.lastUpdateTime
        )
    } finally {
        connection.disconnect()
    }
}
