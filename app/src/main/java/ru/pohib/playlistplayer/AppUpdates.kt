package ru.pohib.playlistplayer

import android.content.ClipData
import android.content.Context
import android.net.Uri
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.FileProvider
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive

private const val RELEASE_API = "https://api.github.com/repos/pohib/ios-playlist-player/releases/tags/android-latest"
private const val UPDATE_FILE_NAME = "playlist-player-update.apk"

fun shouldDeleteInstalledUpdateApk(apkVersionCode: Long, installedVersionCode: Long): Boolean =
    apkVersionCode <= installedVersionCode

/**
 * Remove temporary downloads and APKs that are already installed (or are invalid).
 * A newer, valid APK is retained so an interrupted installation can be retried.
 */
fun cleanupInstalledUpdateApk(context: Context) {
    val directory = File(context.filesDir, "updates")
    File(directory, "$UPDATE_FILE_NAME.part").delete()
    val apk = File(directory, UPDATE_FILE_NAME)
    if (!apk.isFile) return

    val archive = runCatching {
        context.packageManager.getPackageArchiveInfo(apk.absolutePath, 0)
    }.getOrNull()

    @Suppress("DEPRECATION")
    val installed = runCatching {
        context.packageManager.getPackageInfo(context.packageName, 0)
    }.getOrNull()

    if (archive == null || installed == null) {
        apk.delete()
        return
    }

    val apkCode = if (Build.VERSION.SDK_INT >= 28) archive.longVersionCode else archive.versionCode.toLong()
    val installedCode = if (Build.VERSION.SDK_INT >= 28) installed.longVersionCode else installed.versionCode.toLong()
    if (shouldDeleteInstalledUpdateApk(apkCode, installedCode)) apk.delete()
}

fun isReleaseVersionNewer(releaseVersionCode: Long, installedVersionCode: Long): Boolean =
    releaseVersionCode > installedVersionCode

data class AppUpdateInfo(
    val version: String,
    val currentVersion: String,
    val currentVersionCode: Long,
    val releaseNotes: String,
    val releaseUrl: String,
    val downloadUrl: String,
    val expectedSha256: String,
    val downloadSize: Long,
    val releaseVersionCode: Long,
    val hasPersistentReleaseSignature: Boolean,
    val isNewer: Boolean
) {
    val hasAndroidApk: Boolean get() = downloadUrl.isNotBlank()
}

fun checkLatestAppRelease(context: Context): AppUpdateInfo {
    val connection = (URL(RELEASE_API).openConnection() as HttpURLConnection).apply {
        requestMethod = "GET"
        connectTimeout = 12_000
        readTimeout = 12_000
        instanceFollowRedirects = true
        setRequestProperty("Accept", "application/vnd.github+json")
        setRequestProperty("User-Agent", "Playlist-Player-Android")
    }
    try {
        val status = connection.responseCode
        if (status !in 200..299) {
            throw IOException(if (status == 404) "Android-релиз пока не опубликован." else "GitHub вернул HTTP $status. Попробуй позже.")
        }
        val release = JSONObject(connection.inputStream.bufferedReader().use { it.readText() })
        val releaseUrl = release.optString("html_url")
        val assets = release.optJSONArray("assets")
        val apk = assets?.let { array ->
            (0 until array.length())
                .mapNotNull { array.optJSONObject(it) }
                .filter { it.optString("name").endsWith(".apk", ignoreCase = true) }
                .sortedBy { if (it.optString("name") == "app-release.apk") 0 else 1 }
                .firstOrNull()
        } ?: throw IOException("В последнем Android-релизе не найден APK.")
        val downloadUrl = apk.optString("browser_download_url")
        val digest = apk.optString("digest").removePrefix("sha256:").lowercase()
        val size = apk.optLong("size", -1L)
        if (!downloadUrl.startsWith("https://github.com/")) throw IOException("GitHub вернул недопустимую ссылку на APK.")
        if (!digest.matches(Regex("[a-f0-9]{64}"))) throw IOException("В релизе отсутствует SHA-256 APK. Загрузка заблокирована для безопасности.")
        if (size <= 0L) throw IOException("GitHub не сообщил размер APK.")
        if (releaseUrl.isBlank()) throw IOException("GitHub Release не содержит ссылки.")
        val versionCode = Regex("(?im)^Version code:\\s*(\\d+)\\s*$")
            .find(release.optString("body"))?.groupValues?.getOrNull(1)?.toLongOrNull() ?: 0L
        @Suppress("DEPRECATION")
        val installed = context.packageManager.getPackageInfo(context.packageName, 0)
        val currentCode = if (Build.VERSION.SDK_INT >= 28) installed.longVersionCode else installed.versionCode.toLong()
        val currentName = installed.versionName ?: "0.0.0"
        val releaseName = release.optString("name").ifBlank { "Android build" }
        return AppUpdateInfo(
            version = if (versionCode > 0L) "1.0.$versionCode" else releaseName,
            currentVersion = currentName,
            currentVersionCode = currentCode,
            releaseNotes = release.optString("body").trim(),
            releaseUrl = releaseUrl,
            downloadUrl = downloadUrl,
            expectedSha256 = digest,
            downloadSize = size,
            releaseVersionCode = versionCode,
            hasPersistentReleaseSignature = Regex("(?im)^APK type:\\s*release\\s*$").containsMatchIn(release.optString("body")),
            isNewer = isReleaseVersionNewer(versionCode, currentCode)
        )
    } finally {
        connection.disconnect()
    }
}

suspend fun downloadLatestAppRelease(
    context: Context,
    info: AppUpdateInfo,
    onProgress: (downloaded: Long, total: Long) -> Unit
): File {
    if (!info.isNewer) throw IOException("Установлена последняя версия приложения.")
    if (!info.hasAndroidApk) throw IOException("APK для Android не найден.")
    val targetDirectory = File(context.filesDir, "updates").apply {
        if (!exists() && !mkdirs()) throw IOException("Не удалось создать каталог обновления.")
    }
    val target = File(targetDirectory, UPDATE_FILE_NAME)
    val temporary = File(targetDirectory, "$UPDATE_FILE_NAME.part")
    target.delete()
    temporary.delete()
    val taskContext = currentCoroutineContext()
    val connection = (URL(info.downloadUrl).openConnection() as HttpURLConnection).apply {
        requestMethod = "GET"
        connectTimeout = 15_000
        readTimeout = 30_000
        instanceFollowRedirects = true
        setRequestProperty("User-Agent", "Playlist-Player-Android")
        setRequestProperty("Accept", "application/vnd.android.package-archive")
    }
    try {
        val status = connection.responseCode
        if (status !in 200..299) throw IOException("Не удалось скачать APK: HTTP $status.")
        val contentLength = connection.contentLengthLong.takeIf { it > 0L } ?: info.downloadSize
        var downloaded = 0L
        connection.inputStream.buffered().use { input ->
            FileOutputStream(temporary).buffered().use { output ->
                val buffer = ByteArray(DEFAULT_BUFFER_SIZE * 4)
                while (true) {
                    taskContext.ensureActive()
                    val count = input.read(buffer)
                    if (count < 0) break
                    output.write(buffer, 0, count)
                    downloaded += count
                    onProgress(downloaded, contentLength)
                    if (downloaded > info.downloadSize) throw IOException("Размер загруженного APK превышает размер релиза.")
                }
            }
        }
        if (downloaded != info.downloadSize) throw IOException("APK загружен не полностью: $downloaded из ${info.downloadSize} байт.")
        val actualDigest = sha256(temporary)
        if (!actualDigest.equals(info.expectedSha256, ignoreCase = true)) {
            throw IOException("Контрольная сумма APK не совпала. Файл удалён.")
        }
        validateUpdateApk(context, temporary, info.releaseVersionCode)
        if (!temporary.renameTo(target)) throw IOException("Не удалось сохранить загруженный APK.")
        return target
    } catch (error: Exception) {
        temporary.delete()
        target.delete()
        throw error
    } finally {
        connection.disconnect()
    }
}

private fun validateUpdateApk(context: Context, apk: File, expectedVersionCode: Long) {
    val manager = context.packageManager
    val signingFlags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
    val archive = manager.getPackageArchiveInfo(apk.absolutePath, signingFlags)
        ?: throw IOException("Скачанный файл не является корректным APK.")
    if (archive.packageName != context.packageName) throw IOException("APK предназначен для другого приложения.")
    @Suppress("DEPRECATION")
    val installed = manager.getPackageInfo(context.packageName, signingFlags)
    val archiveCode = if (Build.VERSION.SDK_INT >= 28) archive.longVersionCode else archive.versionCode.toLong()
    if (expectedVersionCode > 0L && archiveCode != expectedVersionCode) {
        throw IOException("Версия APK не совпадает с метаданными релиза.")
    }
    val installedCode = if (Build.VERSION.SDK_INT >= 28) installed.longVersionCode else installed.versionCode.toLong()
    if (archiveCode <= installedCode) throw IOException("APK не новее установленной версии.")
    val installedCertificates = if (Build.VERSION.SDK_INT >= 28) {
        installed.signingInfo?.apkContentsSigners.orEmpty().toList()
    } else {
        @Suppress("DEPRECATION")
        installed.signatures.orEmpty().toList()
    }
    val archiveCertificates = if (Build.VERSION.SDK_INT >= 28) {
        archive.signingInfo?.apkContentsSigners.orEmpty().toList()
    } else {
        @Suppress("DEPRECATION")
        archive.signatures.orEmpty().toList()
    }
    val installedSigners = installedCertificates.map { sha256(it.toByteArray()) }.toSet()
    val archiveSigners = archiveCertificates.map { sha256(it.toByteArray()) }.toSet()
    if (installedSigners.isEmpty() || archiveSigners.isEmpty() || installedSigners != archiveSigners) {
        throw IOException("Подпись APK отличается от установленного приложения. Установка заблокирована, чтобы не повредить приложение и его данные.")
    }
}

fun createUpdateInstallIntent(context: Context, apk: File): android.content.Intent {
    if (!apk.isFile || apk.length() <= 0L) throw IOException("Файл обновления не найден. Скачай его заново.")
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", apk)
    return createUpdateInstallIntent(uri)
}

internal fun createUpdateInstallIntent(uri: Uri): android.content.Intent =
    android.content.Intent(android.content.Intent.ACTION_INSTALL_PACKAGE).apply {
        setDataAndType(uri, "application/vnd.android.package-archive")
        clipData = ClipData.newRawUri("Android app update", uri)
        addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
        addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
        // Ask Android's installer to return the actual install result to the caller.
        putExtra(android.content.Intent.EXTRA_RETURN_RESULT, true)
    }

private fun sha256(bytes: ByteArray): String =
    MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }

fun sha256(file: File): String {
    val digest = MessageDigest.getInstance("SHA-256")
    file.inputStream().buffered().use { input ->
        val buffer = ByteArray(DEFAULT_BUFFER_SIZE * 4)
        while (true) {
            val count = input.read(buffer)
            if (count < 0) break
            digest.update(buffer, 0, count)
        }
    }
    return digest.digest().joinToString("") { "%02x".format(it) }
}
