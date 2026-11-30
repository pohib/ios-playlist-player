package ru.pohib.playlistplayer

import android.content.Context
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

data class AppUpdateInfo(
    val version: String,
    val currentVersion: String,
    val releaseNotes: String,
    val releaseUrl: String,
    val hasAndroidApk: Boolean,
    val isNewer: Boolean
)

fun checkLatestAppRelease(context: Context): AppUpdateInfo {
    val connection = (URL("https://api.github.com/repos/pohib/ios-playlist-player/releases/latest").openConnection() as HttpURLConnection).apply {
        requestMethod = "GET"
        connectTimeout = 10_000
        readTimeout = 10_000
        setRequestProperty("Accept", "application/vnd.github+json")
        setRequestProperty("User-Agent", "Playlist-Player-Android")
    }
    try {
        val status = connection.responseCode
        if (status !in 200..299) {
            throw IOException("GitHub вернул HTTP $status. Попробуй позже.")
        }
        val payload = connection.inputStream.bufferedReader().use { it.readText() }
        val release = JSONObject(payload)
        val version = release.optString("tag_name").removePrefix("v").trim()
        val releaseUrl = release.optString("html_url")
        val assets = release.optJSONArray("assets")
        val hasAndroidApk = assets != null && (0 until assets.length()).any { index ->
            assets.optJSONObject(index)?.optString("name")?.endsWith(".apk", ignoreCase = true) == true
        }
        if (version.isBlank() || releaseUrl.isBlank()) {
            throw IOException("GitHub Release не содержит версии или ссылки.")
        }
        @Suppress("DEPRECATION")
        val current = context.packageManager.getPackageInfo(context.packageName, 0).versionName ?: "0.0.0"
        return AppUpdateInfo(
            version = version,
            currentVersion = current,
            releaseNotes = release.optString("body").trim(),
            releaseUrl = releaseUrl,
            hasAndroidApk = hasAndroidApk,
            isNewer = hasAndroidApk && compareVersions(version, current) > 0
        )
    } finally {
        connection.disconnect()
    }
}

private fun compareVersions(left: String, right: String): Int {
    fun parts(value: String): List<Int> = value.substringBefore('-')
        .split('.')
        .map { it.filter(Char::isDigit).toIntOrNull() ?: 0 }
    val a = parts(left)
    val b = parts(right)
    for (index in 0 until maxOf(a.size, b.size)) {
        val comparison = (a.getOrElse(index) { 0 }).compareTo(b.getOrElse(index) { 0 })
        if (comparison != 0) return comparison
    }
    return 0
}
