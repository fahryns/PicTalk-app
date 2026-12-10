package com.pictalk.pictalk.widget

import android.content.Context
import android.util.Log
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL

/**
 * Minimal Supabase client for the widget process.
 *
 * Uses HttpURLConnection on purpose: the widget only needs three calls and
 * avoiding OkHttp/Retrofit keeps the release APK and the startup cost small.
 */
class WidgetApi(context: Context) {

    private val sessions = WidgetSessionStore(context.applicationContext)

    class HttpException(val status: Int, message: String) : Exception(message)

    /**
     * Returns an access token that is valid for at least the next two minutes.
     * Refreshes through the Supabase auth endpoint when needed and persists the
     * rotated refresh token.
     */
    @Synchronized
    fun accessToken(): String? {
        val session = sessions.load() ?: return null
        val nowSeconds = System.currentTimeMillis() / 1000L
        if (session.expiresAt > nowSeconds + REFRESH_WINDOW_SECONDS) {
            return session.accessToken
        }
        if (session.refreshToken.isEmpty()) {
            return session.accessToken.takeIf { session.expiresAt > nowSeconds }
        }
        return try {
            refresh(session).accessToken
        } catch (error: Throwable) {
            Log.w(TAG, "Could not refresh the widget session", error)
            session.accessToken.takeIf { session.expiresAt > nowSeconds }
        }
    }

    fun currentSession(): WidgetSession? = sessions.load()

    fun fetchFeed(session: WidgetSession, accessToken: String): JSONObject {
        val connection = open(
            url = "${trimUrl(session.supabaseUrl)}/functions/v1/widget-feed",
            method = "GET",
            session = session,
            accessToken = accessToken,
        )
        return try {
            val status = connection.responseCode
            val body = readBody(connection, status)
            if (status !in 200..299) {
                throw HttpException(
                    status,
                    if (status == 401) "Sign in again" else "Could not load the latest PAP",
                )
            }
            JSONObject(body)
        } finally {
            connection.disconnect()
        }
    }

    fun react(
        session: WidgetSession,
        accessToken: String,
        photoId: String,
        emoji: String,
    ): JSONObject {
        val connection = open(
            url = "${trimUrl(session.supabaseUrl)}/functions/v1/widget-react",
            method = "POST",
            session = session,
            accessToken = accessToken,
        )
        return try {
            val payload = JSONObject()
                .put("photo_id", photoId)
                .put("emoji", emoji)
                .toString()
            connection.outputStream.use { it.write(payload.toByteArray(Charsets.UTF_8)) }
            val status = connection.responseCode
            val body = readBody(connection, status)
            if (status !in 200..299) {
                throw HttpException(status, "Reaction could not be saved")
            }
            JSONObject(body)
        } finally {
            connection.disconnect()
        }
    }

    fun savePreference(
        session: WidgetSession,
        accessToken: String,
        source: String,
        sourceId: String?,
    ) {
        val connection = open(
            url = "${trimUrl(session.supabaseUrl)}/rest/v1/rpc/set_widget_preference",
            method = "POST",
            session = session,
            accessToken = accessToken,
        )
        try {
            val payload = JSONObject()
                .put("p_source", source)
                .put("p_source_id", sourceId ?: JSONObject.NULL)
                .toString()
            connection.outputStream.use { it.write(payload.toByteArray(Charsets.UTF_8)) }
            val status = connection.responseCode
            val body = readBody(connection, status)
            if (status !in 200..299) {
                throw HttpException(status, "Widget preference could not be saved")
            }
            if (body.isNotEmpty()) Log.d(TAG, "Preference saved: $body")
        } finally {
            connection.disconnect()
        }
    }

    /** Downloads a signed thumbnail. Returns null when the URL cannot be read. */
    fun download(url: String): ByteArray? {
        if (url.isBlank()) return null
        var connection: HttpURLConnection? = null
        return try {
            connection = (URL(url).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = CONNECT_TIMEOUT_MS
                readTimeout = READ_TIMEOUT_MS
                instanceFollowRedirects = true
            }
            val status = connection.responseCode
            if (status !in 200..299) return null
            val output = ByteArrayOutputStream()
            connection.inputStream.use { input ->
                val buffer = ByteArray(16 * 1024)
                var total = 0
                while (true) {
                    val read = input.read(buffer)
                    if (read <= 0) break
                    total += read
                    if (total > MAX_THUMB_BYTES) return null
                    output.write(buffer, 0, read)
                }
            }
            output.toByteArray()
        } catch (error: Throwable) {
            Log.w(TAG, "Thumbnail download failed", error)
            null
        } finally {
            connection?.disconnect()
        }
    }

    private fun refresh(session: WidgetSession): WidgetSession {
        val connection = (URL(
            "${trimUrl(session.supabaseUrl)}/auth/v1/token?grant_type=refresh_token",
        ).openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            connectTimeout = CONNECT_TIMEOUT_MS
            readTimeout = READ_TIMEOUT_MS
            doOutput = true
            setRequestProperty("apikey", session.anonKey)
            setRequestProperty("Content-Type", "application/json")
            setRequestProperty("Accept", "application/json")
        }
        try {
            val payload = JSONObject()
                .put("refresh_token", session.refreshToken)
                .toString()
            connection.outputStream.use { it.write(payload.toByteArray(Charsets.UTF_8)) }
            val status = connection.responseCode
            val body = readBody(connection, status)
            if (status !in 200..299) {
                throw HttpException(status, "Session refresh failed")
            }
            val json = JSONObject(body)
            val accessToken = json.optString("access_token")
            if (accessToken.isEmpty()) {
                throw HttpException(status, "Session refresh returned no token")
            }
            val refreshToken = json.optString("refresh_token").ifEmpty { session.refreshToken }
            val expiresAt =
                System.currentTimeMillis() / 1000L + json.optLong("expires_in", 3600L)
            val userId = json.optJSONObject("user")
                ?.optString("id")
                .orEmpty()
                .ifEmpty { session.userId }
            return sessions.save(
                accessToken = accessToken,
                refreshToken = refreshToken,
                expiresAt = expiresAt,
                userId = userId,
                supabaseUrl = session.supabaseUrl,
                anonKey = session.anonKey,
            )
        } finally {
            connection.disconnect()
        }
    }

    private fun open(
        url: String,
        method: String,
        session: WidgetSession,
        accessToken: String,
    ): HttpURLConnection {
        return (URL(url).openConnection() as HttpURLConnection).apply {
            requestMethod = method
            connectTimeout = CONNECT_TIMEOUT_MS
            readTimeout = READ_TIMEOUT_MS
            doInput = true
            if (method == "POST") doOutput = true
            setRequestProperty("Authorization", "Bearer $accessToken")
            setRequestProperty("apikey", session.anonKey)
            setRequestProperty("Content-Type", "application/json")
            setRequestProperty("Accept", "application/json")
            setRequestProperty("User-Agent", "PicTalkWidget/1.0")
        }
    }

    private fun readBody(connection: HttpURLConnection, status: Int): String {
        val stream = if (status in 200..299) {
            connection.inputStream
        } else {
            connection.errorStream
        }
        if (stream == null) return ""
        return stream.use { it.readBytes().toString(Charsets.UTF_8) }
    }

    private fun trimUrl(url: String): String = url.trimEnd('/')

    private companion object {
        const val TAG = "PicTalkWidgetApi"
        const val CONNECT_TIMEOUT_MS = 15_000
        const val READ_TIMEOUT_MS = 20_000
        const val REFRESH_WINDOW_SECONDS = 120L
        const val MAX_THUMB_BYTES = 4 * 1024 * 1024
    }
}
