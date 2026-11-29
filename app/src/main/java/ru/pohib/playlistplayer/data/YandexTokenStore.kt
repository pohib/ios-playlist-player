package ru.pohib.playlistplayer.data

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

data class YandexTokens(
    val accessToken: String,
    val refreshToken: String?,
    val expiresAtMillis: Long
)

/** Stores OAuth credentials encrypted with an AES key held by Android Keystore. */
object YandexTokenStore {
    private const val PREFS = "yandex_secure_tokens"
    private const val TOKEN_KEY = "encrypted_bundle"
    private const val KEY_ALIAS = "playlist_player_yandex_oauth_v1"

    private fun secretKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keyStore.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .setUserAuthenticationRequired(false)
                .build()
        )
        return generator.generateKey()
    }

    fun save(context: Context, accessToken: String, refreshToken: String?, expiresInSeconds: Long) {
        require(accessToken.isNotBlank())
        val payload = JSONObject()
            .put("access_token", accessToken)
            .put("refresh_token", refreshToken ?: JSONObject.NULL)
            .put("expires_at", System.currentTimeMillis() + expiresInSeconds.coerceAtLeast(0) * 1000L)
            .toString()
            .toByteArray(Charsets.UTF_8)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        val encrypted = cipher.doFinal(payload)
        val bundle = cipher.iv + encrypted
        val encoded = Base64.encodeToString(bundle, Base64.NO_WRAP)
        check(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putString(TOKEN_KEY, encoded).commit()) { "Не удалось сохранить токен Яндекс ID." }
    }

    fun read(context: Context): YandexTokens? {
        val encoded = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(TOKEN_KEY, null) ?: return null
        return runCatching {
            val bundle = Base64.decode(encoded, Base64.NO_WRAP)
            require(bundle.size > 12)
            val iv = bundle.copyOfRange(0, 12)
            val encrypted = bundle.copyOfRange(12, bundle.size)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, secretKey(), GCMParameterSpec(128, iv))
            val json = JSONObject(String(cipher.doFinal(encrypted), Charsets.UTF_8))
            YandexTokens(
                accessToken = json.getString("access_token"),
                refreshToken = json.optString("refresh_token").takeIf { it.isNotBlank() && it != "null" },
                expiresAtMillis = json.optLong("expires_at", 0L)
            )
        }.getOrNull()
    }

    fun clear(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().remove(TOKEN_KEY).apply()
    }
}
