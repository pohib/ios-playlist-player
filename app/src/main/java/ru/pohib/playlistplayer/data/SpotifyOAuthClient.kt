package ru.pohib.playlistplayer.data

import android.content.Context
import android.net.Uri
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import okhttp3.FormBody
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject
import java.security.KeyStore
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.concurrent.TimeUnit
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

data class SpotifyTokens(
    val accessToken: String,
    val refreshToken: String?,
    val expiresAtMillis: Long
)

data class SpotifyPendingAuth(val state: String, val verifier: String)

internal fun parseSpotifyRefreshResponse(
    current: SpotifyTokens,
    responseBody: String,
    nowMillis: Long
): SpotifyTokens {
    val json = JSONObject(responseBody)
    val access = json.optString("access_token")
    require(access.isNotBlank()) { "Spotify вернул пустой access token при обновлении." }
    return SpotifyTokens(
        accessToken = access,
        refreshToken = json.optString("refresh_token")
            .takeIf { it.isNotBlank() && it != "null" } ?: current.refreshToken,
        expiresAtMillis = nowMillis +
            json.optLong("expires_in", 3600L).coerceAtLeast(0L) * 1000L
    )
}

object SpotifyPkce {
    private val random = SecureRandom()

    fun randomUrlSafe(byteCount: Int = 32): String {
        require(byteCount in 32..96)
        val bytes = ByteArray(byteCount).also(random::nextBytes)
        return java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)
    }

    fun challenge(verifier: String): String {
        require(verifier.length in 43..128)
        val digest = MessageDigest.getInstance("SHA-256").digest(verifier.toByteArray(Charsets.US_ASCII))
        return java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(digest)
    }

    fun authorizationUrl(clientId: String, redirectUri: String, state: String, verifier: String): String {
        require(clientId.isNotBlank())
        val challenge = challenge(verifier)
        val parameters = linkedMapOf(
            "client_id" to clientId.trim(),
            "response_type" to "code",
            "redirect_uri" to redirectUri,
            "scope" to "playlist-read-private playlist-read-collaborative user-library-read user-read-private",
            "state" to state,
            "code_challenge_method" to "S256",
            "code_challenge" to challenge
        )
        val query = parameters.entries.joinToString("&") { (key, value) ->
            "${encodeQuery(key)}=${encodeQuery(value)}"
        }
        return "https://accounts.spotify.com/authorize?$query"
    }

    private fun encodeQuery(value: String): String =
        java.net.URLEncoder.encode(value, Charsets.UTF_8.name()).replace("+", "%20")
}

/** Spotify OAuth credentials and the short-lived PKCE verifier are encrypted with Android Keystore. */
object SpotifyTokenStore {
    private const val PREFS = "spotify_secure_tokens"
    private const val BUNDLE_KEY = "encrypted_bundle"
    private const val KEY_ALIAS = "playlist_player_spotify_oauth_v1"

    private fun secretKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keyStore.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .setUserAuthenticationRequired(false)
                .build()
        )
        return generator.generateKey()
    }

    private fun readBundle(context: Context): JSONObject {
        val encoded = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(BUNDLE_KEY, null)
            ?: return JSONObject()
        return runCatching {
            val bytes = Base64.decode(encoded, Base64.NO_WRAP)
            require(bytes.size > 12)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, secretKey(), GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
            JSONObject(String(cipher.doFinal(bytes.copyOfRange(12, bytes.size)), Charsets.UTF_8))
        }.getOrElse { JSONObject() }
    }

    private fun writeBundle(context: Context, bundle: JSONObject) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        val encoded = Base64.encodeToString(cipher.iv + cipher.doFinal(bundle.toString().toByteArray(Charsets.UTF_8)), Base64.NO_WRAP)
        check(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(BUNDLE_KEY, encoded).commit()) {
            "Не удалось сохранить защищённые данные Spotify."
        }
    }

    fun savePending(context: Context, pending: SpotifyPendingAuth) {
        val bundle = readBundle(context)
        bundle.put("pending_state", pending.state).put("pending_verifier", pending.verifier)
        writeBundle(context, bundle)
    }

    fun consumePending(context: Context): SpotifyPendingAuth? {
        val bundle = readBundle(context)
        val state = bundle.optString("pending_state").takeIf(String::isNotBlank)
        val verifier = bundle.optString("pending_verifier").takeIf(String::isNotBlank)
        bundle.remove("pending_state")
        bundle.remove("pending_verifier")
        writeBundle(context, bundle)
        return if (state != null && verifier != null) SpotifyPendingAuth(state, verifier) else null
    }

    fun save(context: Context, tokens: SpotifyTokens) {
        require(tokens.accessToken.isNotBlank())
        val bundle = readBundle(context)
        bundle.put("access_token", tokens.accessToken)
            .put("refresh_token", tokens.refreshToken ?: JSONObject.NULL)
            .put("expires_at", tokens.expiresAtMillis)
        writeBundle(context, bundle)
    }

    fun read(context: Context): SpotifyTokens? {
        val bundle = readBundle(context)
        val access = bundle.optString("access_token").takeIf(String::isNotBlank) ?: return null
        return SpotifyTokens(
            accessToken = access,
            refreshToken = bundle.optString("refresh_token").takeIf { it.isNotBlank() && it != "null" },
            expiresAtMillis = bundle.optLong("expires_at", 0L)
        )
    }

    fun clear(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().remove(BUNDLE_KEY).apply()
    }
}

class SpotifyOAuthClient(
    private val http: OkHttpClient = OkHttpClient.Builder()
        .callTimeout(30, TimeUnit.SECONDS).connectTimeout(15, TimeUnit.SECONDS).build()
) {
    companion object {
        const val REDIRECT_URI = "ru.pohib.playlistplayer://spotify-callback"
    }

    fun begin(context: Context, clientId: String): String {
        require(clientId.isNotBlank()) { "Сначала укажи Spotify Client ID в настройках." }
        val pending = SpotifyPendingAuth(SpotifyPkce.randomUrlSafe(), SpotifyPkce.randomUrlSafe(48))
        SpotifyTokenStore.savePending(context, pending)
        return SpotifyPkce.authorizationUrl(clientId, REDIRECT_URI, pending.state, pending.verifier)
    }

    /**
     * Refreshes an expired or soon-to-expire access token using the public-client refresh flow.
     * Spotify may omit refresh_token in the response; in that case the existing one is retained.
     */
    fun refreshIfNeeded(
        context: Context,
        clientId: String,
        nowMillis: Long = System.currentTimeMillis(),
        refreshWindowMillis: Long = 60_000L
    ): SpotifyTokens {
        require(clientId.isNotBlank()) { "Не указан Spotify Client ID." }
        val current = SpotifyTokenStore.read(context)
            ?: throw IllegalStateException("Аккаунт Spotify не подключён.")
        if (current.expiresAtMillis > nowMillis + refreshWindowMillis) return current

        val refreshToken = current.refreshToken
            ?: throw IllegalStateException("Spotify не выдал refresh token. Переподключи аккаунт.")
        val body = FormBody.Builder()
            .add("client_id", clientId.trim())
            .add("grant_type", "refresh_token")
            .add("refresh_token", refreshToken)
            .build()
        val request = Request.Builder()
            .url("https://accounts.spotify.com/api/token")
            .post(body)
            .build()
        http.newCall(request).execute().use { response ->
            val raw = response.body?.string().orEmpty()
            if (!response.isSuccessful) {
                val error = runCatching {
                    JSONObject(raw).optString("error_description")
                        .ifBlank { JSONObject(raw).optString("error") }
                }.getOrNull()
                throw IllegalStateException(
                    error?.takeIf(String::isNotBlank)
                        ?: "Не удалось обновить токен Spotify (HTTP ${response.code})."
                )
            }
            val refreshed = parseSpotifyRefreshResponse(current, raw, nowMillis)
            SpotifyTokenStore.save(context, refreshed)
            return refreshed
        }
    }

    fun complete(context: Context, clientId: String, callback: Uri): SpotifyTokens {
        val pending = SpotifyTokenStore.consumePending(context)
            ?: throw IllegalStateException("Запрос входа Spotify устарел. Начни авторизацию заново.")
        val returnedState = callback.getQueryParameter("state")
        require(returnedState == pending.state) { "Проверка state Spotify не пройдена. Повтори вход." }
        callback.getQueryParameter("error")?.let { throw IllegalStateException("Spotify отклонил авторизацию: $it") }
        val code = callback.getQueryParameter("code")
            ?: throw IllegalStateException("Spotify не вернул authorization code.")
        val body = FormBody.Builder()
            .add("client_id", clientId.trim())
            .add("grant_type", "authorization_code")
            .add("code", code)
            .add("redirect_uri", REDIRECT_URI)
            .add("code_verifier", pending.verifier)
            .build()
        val request = Request.Builder().url("https://accounts.spotify.com/api/token").post(body).build()
        http.newCall(request).execute().use { response ->
            val raw = response.body?.string().orEmpty()
            if (!response.isSuccessful) {
                val error = runCatching { JSONObject(raw).optString("error_description").ifBlank { JSONObject(raw).optString("error") } }.getOrNull()
                throw IllegalStateException(error?.takeIf(String::isNotBlank) ?: "Не удалось получить токен Spotify (HTTP ${response.code}).")
            }
            val json = JSONObject(raw)
            val access = json.optString("access_token")
            require(access.isNotBlank()) { "Spotify вернул пустой access token." }
            return SpotifyTokens(
                accessToken = access,
                refreshToken = json.optString("refresh_token").takeIf { it.isNotBlank() && it != "null" },
                expiresAtMillis = System.currentTimeMillis() + json.optLong("expires_in", 3600L).coerceAtLeast(0L) * 1000L
            ).also { SpotifyTokenStore.save(context, it) }
        }
    }
}
