package com.pictalk.pictalk.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.text.format.DateUtils
import android.view.View
import android.widget.RemoteViews
import com.pictalk.pictalk.MainActivity
import com.pictalk.pictalk.R
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone
import kotlin.math.max

/**
 * Paints both widget sizes from the cached feed.
 *
 * Kept deliberately simple: RemoteViews supports only a handful of views and
 * every layout is a linear arrangement of text, images and tappable pills.
 */
object WidgetRenderer {

    private val emojis = listOf("❤️", "😂", "🔥", "😍", "👏")
    private val reactionViewIds = intArrayOf(
        R.id.widget_react_1,
        R.id.widget_react_2,
        R.id.widget_react_3,
        R.id.widget_react_4,
        R.id.widget_react_5,
    )

    fun updateAll(context: Context) {
        updateProvider(context, PicTalkWidgetSmallProvider::class.java, small = true)
        updateProvider(context, PicTalkWidgetLargeProvider::class.java, small = false)
    }

    private fun updateProvider(
        context: Context,
        provider: Class<*>,
        small: Boolean,
    ) {
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, provider))
        for (id in ids) {
            manager.updateAppWidget(id, build(context, id, small))
        }
    }

    fun build(context: Context, widgetId: Int, small: Boolean): RemoteViews {
        val store = WidgetStore(context)
        val views = RemoteViews(
            context.packageName,
            if (small) R.layout.pictalk_widget_small else R.layout.pictalk_widget_large,
        )

        views.setInt(R.id.widget_root, "setBackgroundResource", R.drawable.widget_bg)
        if (!small) {
            views.setOnClickPendingIntent(
                R.id.widget_refresh,
                refreshPendingIntent(context, widgetId),
            )
        }

        val session = WidgetSessionStore(context).load()
        if (session == null) {
            bindSignedOut(context, views, widgetId, small, store)
            return views
        }

        val feed = store.feed()
        val latest = feed?.optJSONObject("latest")
        val photoId = latest?.optString("id").orEmpty()
        val hasPhoto = photoId.isNotEmpty()
        val error = store.lastError()

        views.setTextViewText(
            R.id.widget_status,
            when {
                store.isRefreshing() -> "SYNC"
                hasPhoto && error != null -> "CACHED"
                !hasPhoto && error != null -> "OFFLINE"
                else -> "LIVE"
            },
        )

        if (!small) {
            views.setTextViewText(R.id.widget_source, store.sourceLabel())
        }

        if (!hasPhoto || latest == null) {
            views.setViewVisibility(R.id.widget_photo, View.GONE)
            views.setViewVisibility(R.id.widget_placeholder, View.VISIBLE)
            views.setTextViewText(
                R.id.widget_placeholder,
                if (error != null) "Couldn't refresh" else "No PAPs yet",
            )
            views.setTextViewText(R.id.widget_sender, "PicTalk")
            if (small) {
                views.setTextViewText(
                    R.id.widget_time,
                    if (error != null) "Tap to open the app" else "Share your first PAP",
                )
            } else {
                views.setTextViewText(
                    R.id.widget_meta,
                    if (error != null) "Offline · showing cached state" else store.sourceLabel(),
                )
                views.setTextViewText(
                    R.id.widget_caption,
                    "Photos from your friends and private groups show up here.",
                )
                views.setTextViewText(R.id.widget_stats, "No PAPs yet")
            }
            views.setViewVisibility(R.id.widget_reactions_row, View.GONE)
            views.setOnClickPendingIntent(
                R.id.widget_root,
                openPendingIntent(context, "/home", widgetId),
            )
            return views
        }

        val sender = str(latest, "sender_display_name").ifEmpty { "A friend" }
        val conversation = str(latest, "conversation_name")
        val isGroup = str(latest, "conversation_kind") == "group"
        val time = relativeTime(
            str(latest, "time_label").ifEmpty { str(latest, "created_at") },
        )
        val caption = str(latest, "caption").trim()
        val comments = latest.optInt("comment_count", 0)
        val recent = feed?.optInt("recent_count", 0) ?: 0

        views.setViewVisibility(R.id.widget_placeholder, View.GONE)
        views.setViewVisibility(R.id.widget_reactions_row, View.VISIBLE)
        views.setTextViewText(R.id.widget_sender, sender)

        if (small) {
            views.setTextViewText(R.id.widget_time, time)
        } else {
            views.setTextViewText(
                R.id.widget_meta,
                listOfNotNull(
                    if (isGroup && conversation.isNotEmpty()) conversation else "Direct PAP",
                    time,
                ).joinToString(" · "),
            )
            views.setTextViewText(
                R.id.widget_caption,
                caption.ifEmpty {
                    "Tap the photo to react and comment on the full PAP."
                },
            )
            views.setTextViewText(
                R.id.widget_stats,
                buildString {
                    append(if (recent == 1) "1 new PAP" else "$recent new PAPs")
                    append(" · ")
                    append(if (comments == 1) "1 comment" else "$comments comments")
                },
            )
        }

        bindPhoto(context, views, latest, small)
        bindReactions(context, views, widgetId, photoId, latest, small)
        views.setOnClickPendingIntent(
            R.id.widget_root,
            openPendingIntent(context, "/photos/$photoId", widgetId),
        )
        return views
    }

    private fun bindSignedOut(
        context: Context,
        views: RemoteViews,
        widgetId: Int,
        small: Boolean,
        store: WidgetStore,
    ) {
        views.setTextViewText(R.id.widget_status, "SIGN IN")
        views.setViewVisibility(R.id.widget_photo, View.GONE)
        views.setViewVisibility(R.id.widget_placeholder, View.VISIBLE)
        views.setTextViewText(R.id.widget_placeholder, "Open PicTalk to sign in")
        views.setTextViewText(R.id.widget_sender, "PicTalk")
        if (small) {
            views.setTextViewText(R.id.widget_time, "Your photos stay private")
        } else {
            views.setTextViewText(R.id.widget_source, store.sourceLabel())
            views.setTextViewText(R.id.widget_meta, "No session on this device")
            views.setTextViewText(
                R.id.widget_caption,
                "Sign in to see the newest PAP from your friends and groups.",
            )
            views.setTextViewText(R.id.widget_stats, "Waiting for sign-in")
        }
        views.setViewVisibility(R.id.widget_reactions_row, View.GONE)
        views.setOnClickPendingIntent(
            R.id.widget_root,
            openPendingIntent(context, "/welcome", widgetId),
        )
    }

    private fun bindPhoto(
        context: Context,
        views: RemoteViews,
        latest: JSONObject,
        small: Boolean,
    ) {
        val path = str(latest, "local_thumb")
        val bitmap = if (path.isNotEmpty()) decodeScaled(path, if (small) 340 else 440) else null
        if (bitmap == null) {
            views.setViewVisibility(R.id.widget_photo, View.GONE)
            views.setViewVisibility(R.id.widget_placeholder, View.VISIBLE)
            views.setTextViewText(R.id.widget_placeholder, "Loading photo…")
        } else {
            views.setImageViewBitmap(R.id.widget_photo, bitmap)
            views.setViewVisibility(R.id.widget_photo, View.VISIBLE)
            views.setViewVisibility(R.id.widget_placeholder, View.GONE)
        }
    }

    private fun bindReactions(
        context: Context,
        views: RemoteViews,
        widgetId: Int,
        photoId: String,
        latest: JSONObject,
        small: Boolean,
    ) {
        val counts = latest.optJSONObject("reaction_counts") ?: JSONObject()
        val mine = if (latest.isNull("my_reaction")) {
            null
        } else {
            latest.optString("my_reaction").ifEmpty { null }
        }
        val visible = if (small) 3 else reactionViewIds.size

        reactionViewIds.forEachIndexed { index, viewId ->
            if (index >= visible) return@forEachIndexed
            val emoji = emojis[index]
            val total = counts.optInt(emoji, 0)
            views.setTextViewText(viewId, if (total > 0) "$emoji $total" else emoji)
            views.setInt(
                viewId,
                "setBackgroundResource",
                if (mine == emoji) R.drawable.widget_pill_active else R.drawable.widget_pill_bg,
            )
            views.setOnClickPendingIntent(
                viewId,
                reactionPendingIntent(context, widgetId, photoId, emoji),
            )
        }
    }

    private fun openPendingIntent(
        context: Context,
        route: String,
        widgetId: Int,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = "com.pictalk.pictalk.OPEN_WIDGET"
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(WidgetActions.EXTRA_ROUTE, route)
            putExtra(WidgetActions.EXTRA_WIDGET_ID, widgetId)
        }
        return PendingIntent.getActivity(
            context,
            ("$widgetId:$route").hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun reactionPendingIntent(
        context: Context,
        widgetId: Int,
        photoId: String,
        emoji: String,
    ): PendingIntent {
        val intent = Intent(context, WidgetActionReceiver::class.java).apply {
            action = WidgetActions.ACTION_REACT
            putExtra(WidgetActions.EXTRA_PHOTO_ID, photoId)
            putExtra(WidgetActions.EXTRA_EMOJI, emoji)
            putExtra(WidgetActions.EXTRA_WIDGET_ID, widgetId)
        }
        return PendingIntent.getBroadcast(
            context,
            ("$widgetId:$photoId:$emoji").hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun refreshPendingIntent(
        context: Context,
        widgetId: Int,
    ): PendingIntent {
        val intent = Intent(context, WidgetActionReceiver::class.java).apply {
            action = WidgetActions.ACTION_REFRESH
            putExtra(WidgetActions.EXTRA_WIDGET_ID, widgetId)
        }
        return PendingIntent.getBroadcast(
            context,
            ("refresh:$widgetId").hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun decodeScaled(path: String, maxDimension: Int): Bitmap? {
        return try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(path, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

            var sample = 1
            while (
                bounds.outWidth / (sample * 2) >= maxDimension &&
                bounds.outHeight / (sample * 2) >= maxDimension
            ) {
                sample *= 2
            }

            var bitmap = BitmapFactory.decodeFile(
                path,
                BitmapFactory.Options().apply { inSampleSize = sample },
            ) ?: return null

            val largest = max(bitmap.width, bitmap.height)
            if (largest > maxDimension) {
                val scale = maxDimension.toFloat() / largest
                val scaled = Bitmap.createScaledBitmap(
                    bitmap,
                    (bitmap.width * scale).toInt().coerceAtLeast(1),
                    (bitmap.height * scale).toInt().coerceAtLeast(1),
                    true,
                )
                if (scaled !== bitmap) bitmap.recycle()
                bitmap = scaled
            }
            bitmap
        } catch (_: Throwable) {
            null
        }
    }

    private fun str(json: JSONObject?, key: String): String {
        if (json == null || !json.has(key) || json.isNull(key)) return ""
        return json.optString(key, "")
    }

    private fun relativeTime(iso: String): String {
        val millis = parseIsoMillis(iso) ?: return "just now"
        val label = DateUtils.getRelativeTimeSpanString(
            millis,
            System.currentTimeMillis(),
            DateUtils.MINUTE_IN_MILLIS,
            DateUtils.FORMAT_ABBREV_RELATIVE,
        ).toString()
        return label.ifEmpty { "just now" }
    }

    private fun parseIsoMillis(value: String): Long? {
        if (value.isBlank()) return null
        val patterns = listOf(
            "yyyy-MM-dd'T'HH:mm:ss.SSSSSSXXX",
            "yyyy-MM-dd'T'HH:mm:ss.SSSXXX",
            "yyyy-MM-dd'T'HH:mm:ssXXX",
            "yyyy-MM-dd'T'HH:mm:ss.SSSSSS'Z'",
            "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'",
            "yyyy-MM-dd'T'HH:mm:ss'Z'",
        )
        for (pattern in patterns) {
            try {
                val format = SimpleDateFormat(pattern, Locale.US).apply {
                    timeZone = TimeZone.getTimeZone("UTC")
                }
                return format.parse(value)?.time
            } catch (_: Throwable) {
                // Try the next shape.
            }
        }
        return null
    }
}
