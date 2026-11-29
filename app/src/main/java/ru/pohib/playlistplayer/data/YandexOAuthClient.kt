package ru.pohib.playlistplayer.data

import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import kotlinx.coroutines.Dispatchers
import okhttp3.FormBody
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject
import java.util.UUID
import java.util.concurrent.TimeUnit

data class YandexDeviceAuthorization(
    val deviceCode: String,
    val userCode: String,
    val verificationUrl: String,
    val intervalSeconds: Long,
    val expiresInSeconds: Long
)

class YandexOAuthClient {
    companion object {
        // Public client parameters used by the official Yandex Music Android client.
        private const val CLIENT_ID = "23cabbbdc6cd418abb4b39c32c41195d"
        private const val CLIENT_SECRET = "53bc75238f0c4d08a118e51fe9203300"
    }

    private val http = OkHttpClient.Builder()
        .callTimeout(35, TimeUnit.SECONDS)
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(25, TimeUnit.SECONDS)
        .build()

    suspend fun requestDeviceAuthorization(): YandexDeviceAuthorization = withContext(Dispatchers.IO) {
        val body = FormBody.Builder()
            .add("client_id", CLIENT_ID)
            .add("device_id", UUID.randomUUID().toString().replace("-", "").take(10))
            .add("device_name", "Playlist Player Android")
            .build()
        val json = post("https://oauth.yandex.ru/device/code", body)
        YandexDeviceAuthorization(
            deviceCode = json.getString("device_code"),
            userCode = json.getString("user_code"),
            verificationUrl = json.optString("verification_url_complete")
                .takeIf { it.isNotBlank() } ?: json.getString("verification_url"),
            intervalSeconds = json.optLong("interval", 5L).coerceAtLeast(2L),
            expiresInSeconds = json.optLong("expires_in", 600L).coerceAtLeast(30L)
        )
    }

    suspend fun awaitAuthorization(
        device: YandexDeviceAuthorization,
        onPending: (Long) -> Unit = {}
    ): YandexTokens = withContext(Dispatchers.IO) {
        val deadline = System.currentTimeMillis() + device.expiresInSeconds * 1000L
        var interval = device.intervalSeconds
        while (System.currentTimeMillis() < deadline) {
            delay(interval * 1000L)
            val body = FormBody.Builder()
                .add("grant_type", "device_code")
                .add("code", device.deviceCode)
                .add("client_id", CLIENT_ID)
                .add("client_secret", CLIENT_SECRET)
                .build()
            val request = Request.Builder()
                .url("https://oauth.yandex.ru/token")
                .header("Accept", "application/json")
                .post(body)
                .build()
            http.newCall(request).execute().use { response ->
                val payload = JSONObject(response.body?.string().orEmpty().ifBlank { "{}" })
                if (response.isSuccessful) {
                    val access = payload.optString("access_token")
                    if (access.isBlank()) throw IllegalStateException("Яндекс OAuth не вернул токен доступа.")
                    return@withContext YandexTokens(
                        accessToken = access,
                        refreshToken = payload.optString("refresh_token").takeIf { it.isNotBlank() },
                        expiresAtMillis = System.currentTimeMillis() + payload.optLong("expires_in", 0L) * 1000L
                    )
                }
                when (payload.optString("error")) {
                    "authorization_pending" -> onPending(interval)
                    "slow_down" -> { interval += 5L; onPending(interval) }
                    "access_denied" -> throw IllegalStateException("Вход в Яндекс ID отменён.")
                    "expired_token" -> throw IllegalStateException("Код входа истёк. Запроси новый.")
                    else -> throw IllegalStateException(
                        payload.optString("error_description").ifBlank { "Ошибка авторизации Яндекс ID." }
                    )
                }
            }
        }
        throw IllegalStateException("Время действия кода входа истекло. Попробуй ещё раз.")
    }

    fun refreshIfNeeded(context: android.content.Context) {
        val saved = YandexTokenStore.read(context) ?: return
        if (saved.expiresAtMillis == 0L || saved.expiresAtMillis - System.currentTimeMillis() > 90_000L) return
        val refresh = saved.refreshToken ?: run {
            YandexTokenStore.clear(context)
            return
        }
        val body = FormBody.Builder()
            .add("grant_type", "refresh_token")
            .add("refresh_token", refresh)
            .add("client_id", CLIENT_ID)
            .add("client_secret", CLIENT_SECRET)
            .build()
        runCatching {
            post("https://oauth.yandex.ru/token", body)
        }.onSuccess { payload ->
            val access = payload.optString("access_token")
            if (access.isNotBlank()) {
                YandexTokenStore.save(
                    context,
                    access,
                    payload.optString("refresh_token").takeIf { it.isNotBlank() } ?: refresh,
                    payload.optLong("expires_in", 0L)
                )
            }
        }.onFailure {
            // Keep the existing credentials for transient network failures.
        }
    }

    private fun post(url: String, body: FormBody): JSONObject {
        val request = Request.Builder().url(url).header("Accept", "application/json").post(body).build()
        http.newCall(request).execute().use { response ->
            val payload = JSONObject(response.body?.string().orEmpty().ifBlank { "{}" })
            if (!response.isSuccessful) {
                throw IllegalStateException(
                    payload.optString("error_description").ifBlank { "Не удалось запросить код Яндекс ID." }
                )
            }
            return payload
        }
    }
}
