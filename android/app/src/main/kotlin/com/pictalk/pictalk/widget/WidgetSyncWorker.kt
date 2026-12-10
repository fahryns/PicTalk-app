package com.pictalk.pictalk.widget

import android.content.Context
import android.util.Log
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.ListenableWorker
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import org.json.JSONObject
import java.io.File
import java.util.concurrent.TimeUnit

/** Outcome of one widget feed refresh, surfaced to Flutter's refresh button. */
data class WidgetSyncResult(
    val ok: Boolean,
    val message: String?,
    val hasPhoto: Boolean,
    val sourceLabel: String?,
)

/**
 * Fetches the newest visible PAP for the widget source, caches its thumbnail on
 * disk and repaints every widget instance. Runs on a 30 minute schedule and
 * whenever the app asks for an immediate refresh.
 */
class WidgetSyncWorker(
    appContext: Context,
    params: WorkerParameters,
) : CoroutineWorker(appContext, params) {

    override suspend fun doWork(): ListenableWorker.Result {
        val result = performSync(applicationContext)
        if (result.ok) return ListenableWorker.Result.success()

        // A missing session or a permanent 4xx will not fix itself by retrying.
        val shouldRetry = runAttemptCount < 2 &&
            result.message?.contains("Sign in", ignoreCase = true) != true
        return if (shouldRetry) ListenableWorker.Result.retry()
        else ListenableWorker.Result.success()
    }

    companion object {
        private const val TAG = "PicTalkWidgetSync"
        private const val THUMB_DIRECTORY = "widget_thumbs"
        private const val UNIQUE_SYNC = "pictalk_widget_sync"
        private const val UNIQUE_PERIODIC = "pictalk_widget_periodic"

        /**
         * Performs a full fetch + thumbnail cache + repaint synchronously. Called
         * by [WidgetSyncWorker] and by the foreground "Refresh widget now"
         * method channel so Flutter can await a real repaint instead of only
         * enqueuing background work.
         */
        fun performSync(context: Context): WidgetSyncResult {
            val store = WidgetStore(context)
            // The in-widget refresh button optimistically paints "SYNC"; from
            // here on the real status is authoritative.
            store.setRefreshing(false)
            val sessions = WidgetSessionStore(context)
            val session = sessions.load()

            if (session == null) {
                store.clearUserData()
                WidgetRenderer.updateAll(context)
                return WidgetSyncResult(
                    ok = false,
                    message = "Sign in again to refresh the widget",
                    hasPhoto = false,
                    sourceLabel = null,
                )
            }

            val api = WidgetApi(context)
            val token = api.accessToken()
            if (token == null) {
                store.setLastError("Sign in again to refresh the widget")
                WidgetRenderer.updateAll(context)
                return WidgetSyncResult(
                    ok = false,
                    message = "Sign in again to refresh the widget",
                    hasPhoto = false,
                    sourceLabel = store.sourceLabel(),
                )
            }

            return try {
                val feed = api.fetchFeed(session, token)
                cacheThumbnail(context, api, feed)
                store.saveFeed(feed)
                WidgetRenderer.updateAll(context)

                val latest = feed.optJSONObject("latest")
                val label = feed.optJSONObject("preference")
                    ?.optString("label")
                    ?.ifEmpty { null }
                    ?: store.sourceLabel()
                WidgetSyncResult(
                    ok = true,
                    message = null,
                    hasPhoto = latest != null && latest.optString("id").isNotEmpty(),
                    sourceLabel = label,
                )
            } catch (error: Throwable) {
                Log.w(TAG, "Widget sync failed", error)
                val message = error.message ?: "Could not refresh the widget"
                store.setLastError(message)
                WidgetRenderer.updateAll(context)
                WidgetSyncResult(
                    ok = false,
                    message = message,
                    hasPhoto = false,
                    sourceLabel = store.sourceLabel(),
                )
            }
        }

        private fun cacheThumbnail(context: Context, api: WidgetApi, feed: JSONObject) {
            val latest = feed.optJSONObject("latest") ?: return
            val photoId = latest.optString("id")
            if (photoId.isEmpty()) return

            val directory = File(context.filesDir, THUMB_DIRECTORY).apply { mkdirs() }
            val target = File(directory, "$photoId.jpg")

            val thumbUrl = if (latest.isNull("thumb_url")) "" else latest.optString("thumb_url")
            if (thumbUrl.isNotEmpty()) {
                val bytes = api.download(thumbUrl)
                if (bytes != null && bytes.isNotEmpty()) {
                    try {
                        target.writeBytes(bytes)
                    } catch (error: Throwable) {
                        Log.w(TAG, "Could not cache widget thumbnail", error)
                    }
                }
            }

            if (target.exists()) {
                latest.put("local_thumb", target.absolutePath)
            } else {
                latest.remove("local_thumb")
            }

            directory.listFiles()?.forEach { file ->
                if (file.isFile && file.name != target.name && file.name.endsWith(".jpg")) {
                    file.delete()
                }
            }
        }

        private val networkConstraints: Constraints
            get() = Constraints.Builder()
                .setRequiredNetworkType(NetworkType.CONNECTED)
                .build()

        fun enqueueNow(context: Context) {
            val request = OneTimeWorkRequestBuilder<WidgetSyncWorker>()
                .setConstraints(networkConstraints)
                .setBackoffCriteria(
                    BackoffPolicy.EXPONENTIAL,
                    30,
                    TimeUnit.SECONDS,
                )
                .build()
            WorkManager.getInstance(context.applicationContext)
                .enqueueUniqueWork(UNIQUE_SYNC, ExistingWorkPolicy.REPLACE, request)
        }

        fun schedulePeriodic(context: Context) {
            val request = PeriodicWorkRequestBuilder<WidgetSyncWorker>(30, TimeUnit.MINUTES)
                .setConstraints(networkConstraints)
                .build()
            WorkManager.getInstance(context.applicationContext)
                .enqueueUniquePeriodicWork(
                    UNIQUE_PERIODIC,
                    ExistingPeriodicWorkPolicy.KEEP,
                    request,
                )
        }
    }
}
