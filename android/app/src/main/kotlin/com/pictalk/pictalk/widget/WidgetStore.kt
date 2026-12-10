package com.pictalk.pictalk.widget

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONObject

/**
 * Small, synchronous cache shared by the widget provider, its workers and the
 * configuration activity.
 *
 * Everything that is needed to draw a widget offline lives here: the last feed
 * payload, the cached thumbnail path (inside the feed JSON), the source
 * preference and the pending deep link produced by tapping the widget.
 */
class WidgetStore(context: Context) {

    private val prefs: SharedPreferences =
        context.applicationContext.getSharedPreferences(FILE_NAME, Context.MODE_PRIVATE)

    // ---------------------------------------------------------------------
    // Friends and groups (used by the widget configuration screen)
    // ---------------------------------------------------------------------
    @Synchronized
    fun saveFriendsAndGroups(
        friendsJson: String,
        groupsJson: String,
        source: String,
        sourceId: String?,
        sourceLabel: String?,
    ) {
        prefs.edit()
            .putString(KEY_FRIENDS, friendsJson)
            .putString(KEY_GROUPS, groupsJson)
            .putString(KEY_SOURCE, normaliseSource(source))
            .putString(KEY_SOURCE_ID, sourceId)
            .putString(KEY_SOURCE_LABEL, sourceLabel)
            .apply()
    }

    fun friendsJson(): String = prefs.getString(KEY_FRIENDS, "[]") ?: "[]"

    fun groupsJson(): String = prefs.getString(KEY_GROUPS, "[]") ?: "[]"

    // ---------------------------------------------------------------------
    // Source preference
    // ---------------------------------------------------------------------
    @Synchronized
    fun savePreference(source: String, sourceId: String?, sourceLabel: String?) {
        prefs.edit()
            .putString(KEY_SOURCE, normaliseSource(source))
            .putString(KEY_SOURCE_ID, sourceId)
            .putString(KEY_SOURCE_LABEL, sourceLabel)
            .apply()
    }

    fun source(): String = normaliseSource(prefs.getString(KEY_SOURCE, "all"))

    fun sourceId(): String? = prefs.getString(KEY_SOURCE_ID, null)

    fun sourceLabel(): String = when (source()) {
        "friend" -> prefs.getString(KEY_SOURCE_LABEL, null) ?: "One friend"
        "group" -> prefs.getString(KEY_SOURCE_LABEL, null) ?: "One group"
        else -> "All friends & groups"
    }

    // ---------------------------------------------------------------------
    // Feed cache
    // ---------------------------------------------------------------------
    @Synchronized
    fun saveFeed(feed: JSONObject) {
        prefs.edit()
            .putString(KEY_FEED, feed.toString())
            .putLong(KEY_FEED_UPDATED_AT, System.currentTimeMillis())
            .remove(KEY_LAST_ERROR)
            .apply()
    }

    fun feed(): JSONObject? {
        val raw = prefs.getString(KEY_FEED, null) ?: return null
        return try {
            JSONObject(raw)
        } catch (_: Throwable) {
            null
        }
    }

    fun feedUpdatedAt(): Long = prefs.getLong(KEY_FEED_UPDATED_AT, 0L)

    @Synchronized
    fun setLastError(message: String?) {
        prefs.edit().putString(KEY_LAST_ERROR, message).apply()
    }

    fun lastError(): String? = prefs.getString(KEY_LAST_ERROR, null)

    /**
     * True while an in-widget refresh is running, so tapping the refresh button
     * gives immediate feedback instead of appearing to do nothing.
     */
    @Synchronized
    fun setRefreshing(refreshing: Boolean) {
        prefs.edit()
            .putBoolean(KEY_REFRESHING, refreshing)
            .putLong(KEY_REFRESHING_AT, System.currentTimeMillis())
            .apply()
    }

    fun isRefreshing(): Boolean {
        if (!prefs.getBoolean(KEY_REFRESHING, false)) return false
        // If the process dies mid-refresh the flag would otherwise stay on
        // forever, so treat very old flags as finished.
        val startedAt = prefs.getLong(KEY_REFRESHING_AT, 0L)
        return System.currentTimeMillis() - startedAt < 120_000L
    }

    /**
     * Optimistically applies a reaction so the widget reacts instantly, even
     * before the network round trip finishes.
     */
    @Synchronized
    fun applyReaction(photoId: String, emoji: String): Boolean {
        val feed = feed() ?: return false
        val latest = feed.optJSONObject("latest") ?: return false
        if (latest.optString("id") != photoId) return false

        val current = if (latest.isNull("my_reaction")) {
            null
        } else {
            latest.optString("my_reaction").ifEmpty { null }
        }
        val counts = latest.optJSONObject("reaction_counts") ?: JSONObject()

        fun decrement(value: String) {
            val next = counts.optInt(value, 0) - 1
            if (next <= 0) counts.remove(value) else counts.put(value, next)
        }

        fun increment(value: String) {
            counts.put(value, counts.optInt(value, 0) + 1)
        }

        when {
            current == emoji -> {
                decrement(emoji)
                latest.remove("my_reaction")
            }

            current != null -> {
                decrement(current)
                increment(emoji)
                latest.put("my_reaction", emoji)
            }

            else -> {
                increment(emoji)
                latest.put("my_reaction", emoji)
            }
        }

        latest.put("reaction_counts", counts)
        writeFeed(feed)
        return true
    }

    /** Reconciles the optimistic state with the RPC response. */
    @Synchronized
    fun applyReactionResult(photoId: String, myReaction: String?, counts: JSONObject?) {
        val feed = feed() ?: return
        val latest = feed.optJSONObject("latest") ?: return
        if (latest.optString("id") != photoId) return
        if (myReaction.isNullOrEmpty()) {
            latest.remove("my_reaction")
        } else {
            latest.put("my_reaction", myReaction)
        }
        if (counts != null) latest.put("reaction_counts", counts)
        writeFeed(feed)
    }

    private fun writeFeed(feed: JSONObject) {
        prefs.edit()
            .putString(KEY_FEED, feed.toString())
            .putLong(KEY_FEED_UPDATED_AT, System.currentTimeMillis())
            .apply()
    }

    // ---------------------------------------------------------------------
    // Deep links produced by tapping the widget
    // ---------------------------------------------------------------------
    fun setPendingRoute(route: String) {
        if (route.isBlank()) return
        prefs.edit().putString(KEY_PENDING_ROUTE, route).apply()
    }

    @Synchronized
    fun consumePendingRoute(): String? {
        val route = prefs.getString(KEY_PENDING_ROUTE, null)
        if (route != null) prefs.edit().remove(KEY_PENDING_ROUTE).apply()
        return route
    }

    // ---------------------------------------------------------------------
    // Sign-out cleanup
    // ---------------------------------------------------------------------
    @Synchronized
    fun clearUserData() {
        prefs.edit()
            .remove(KEY_FEED)
            .remove(KEY_FEED_UPDATED_AT)
            .remove(KEY_FRIENDS)
            .remove(KEY_GROUPS)
            .remove(KEY_LAST_ERROR)
            .putBoolean(KEY_REFRESHING, false)
            .remove(KEY_REFRESHING_AT)
            .putString(KEY_SOURCE, "all")
            .remove(KEY_SOURCE_ID)
            .remove(KEY_SOURCE_LABEL)
            .apply()
    }

    private fun normaliseSource(value: String?): String =
        when (value) {
            "friend", "group" -> value
            else -> "all"
        }

    private companion object {
        const val FILE_NAME = "pictalk_widget_data"
        const val KEY_FRIENDS = "friends_json"
        const val KEY_GROUPS = "groups_json"
        const val KEY_SOURCE = "source_kind"
        const val KEY_SOURCE_ID = "source_id"
        const val KEY_SOURCE_LABEL = "source_label"
        const val KEY_FEED = "feed_json"
        const val KEY_FEED_UPDATED_AT = "feed_updated_at"
        const val KEY_LAST_ERROR = "last_error"
        const val KEY_PENDING_ROUTE = "pending_route"
        const val KEY_REFRESHING = "refreshing"
        const val KEY_REFRESHING_AT = "refreshing_at"
    }
}
