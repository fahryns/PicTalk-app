package com.pictalk.pictalk.widget

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

/**
 * A snapshot of the Supabase session that the home-screen widget uses.
 *
 * The access token is short lived. [WidgetApi] rotates it with the refresh
 * token whenever it is about to expire, and Flutter adopts the rotated session
 * the next time the app comes to the foreground.
 */
data class WidgetSession(
    val accessToken: String,
    val refreshToken: String,
    val expiresAt: Long,
    val userId: String,
    val supabaseUrl: String,
    val anonKey: String,
    val updatedAt: Long,
)

/**
 * Stores the widget session in EncryptedSharedPreferences.
 *
 * A plain private preferences file is used only if the Android keystore is
 * unavailable (for example on a heavily modified ROM), so the widget can still
 * cache its last known session instead of crashing.
 */
class WidgetSessionStore(private val context: Context) {

    private val prefs: SharedPreferences = try {
        val masterKey = MasterKey.Builder(context)
            .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
            .build()
        EncryptedSharedPreferences.create(
            context,
            FILE_NAME,
            masterKey,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
        )
    } catch (error: Throwable) {
        Log.w(TAG, "Encrypted preferences unavailable, using private fallback", error)
        context.getSharedPreferences(FALLBACK_FILE_NAME, Context.MODE_PRIVATE)
    }

    fun save(
        accessToken: String,
        refreshToken: String,
        expiresAt: Long,
        userId: String,
        supabaseUrl: String,
        anonKey: String,
    ): WidgetSession {
        val updatedAt = System.currentTimeMillis()
        prefs.edit()
            .putString(KEY_ACCESS_TOKEN, accessToken)
            .putString(KEY_REFRESH_TOKEN, refreshToken)
            .putLong(KEY_EXPIRES_AT, expiresAt)
            .putString(KEY_USER_ID, userId)
            .putString(KEY_SUPABASE_URL, supabaseUrl)
            .putString(KEY_ANON_KEY, anonKey)
            .putLong(KEY_UPDATED_AT, updatedAt)
            .apply()
        return WidgetSession(
            accessToken = accessToken,
            refreshToken = refreshToken,
            expiresAt = expiresAt,
            userId = userId,
            supabaseUrl = supabaseUrl,
            anonKey = anonKey,
            updatedAt = updatedAt,
        )
    }

    fun load(): WidgetSession? {
        val accessToken = prefs.getString(KEY_ACCESS_TOKEN, null).orEmpty()
        val refreshToken = prefs.getString(KEY_REFRESH_TOKEN, null).orEmpty()
        val supabaseUrl = prefs.getString(KEY_SUPABASE_URL, null).orEmpty()
        val anonKey = prefs.getString(KEY_ANON_KEY, null).orEmpty()
        if (accessToken.isEmpty() || supabaseUrl.isEmpty() || anonKey.isEmpty()) {
            return null
        }
        return WidgetSession(
            accessToken = accessToken,
            refreshToken = refreshToken,
            expiresAt = prefs.getLong(KEY_EXPIRES_AT, 0L),
            userId = prefs.getString(KEY_USER_ID, null).orEmpty(),
            supabaseUrl = supabaseUrl,
            anonKey = anonKey,
            updatedAt = prefs.getLong(KEY_UPDATED_AT, 0L),
        )
    }

    fun hasSession(): Boolean = load() != null

    fun clear() {
        prefs.edit().clear().apply()
    }

    private companion object {
        const val TAG = "PicTalkSession"
        const val FILE_NAME = "pictalk_widget_session"
        const val FALLBACK_FILE_NAME = "pictalk_widget_session_fallback"
        const val KEY_ACCESS_TOKEN = "access_token"
        const val KEY_REFRESH_TOKEN = "refresh_token"
        const val KEY_EXPIRES_AT = "expires_at"
        const val KEY_USER_ID = "user_id"
        const val KEY_SUPABASE_URL = "supabase_url"
        const val KEY_ANON_KEY = "anon_key"
        const val KEY_UPDATED_AT = "updated_at"
    }
}
