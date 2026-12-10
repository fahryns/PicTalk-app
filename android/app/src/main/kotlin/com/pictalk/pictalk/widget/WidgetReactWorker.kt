package com.pictalk.pictalk.widget

import android.content.Context
import android.util.Log
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.ListenableWorker
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf

/**
 * Sends an in-widget reaction through the widget-react Edge Function.
 *
 * The RPC toggles a reaction, so this worker never retries: a retried request
 * could toggle twice. On failure it simply asks the sync worker to reconcile.
 */
class WidgetReactWorker(
    appContext: Context,
    params: WorkerParameters,
) : CoroutineWorker(appContext, params) {

    override suspend fun doWork(): ListenableWorker.Result {
        val context = applicationContext
        val photoId = inputData.getString(KEY_PHOTO_ID)
        val emoji = inputData.getString(KEY_EMOJI)
        if (photoId.isNullOrEmpty() || emoji.isNullOrEmpty()) {
            return ListenableWorker.Result.success()
        }

        val store = WidgetStore(context)
        val session = WidgetSessionStore(context).load()
            ?: return ListenableWorker.Result.success()
        val api = WidgetApi(context)
        val token = api.accessToken()
            ?: return ListenableWorker.Result.success()

        return try {
            val result = api.react(session, token, photoId, emoji)
            val myReaction = if (result.isNull("my_reaction")) {
                null
            } else {
                result.optString("my_reaction").ifEmpty { null }
            }
            store.applyReactionResult(photoId, myReaction, result.optJSONObject("counts"))
            WidgetRenderer.updateAll(context)
            WidgetSyncWorker.enqueueNow(context)
            ListenableWorker.Result.success()
        } catch (error: Throwable) {
            Log.w(TAG, "Widget reaction failed", error)
            store.setLastError(error.message ?: "Reaction could not be saved")
            WidgetRenderer.updateAll(context)
            WidgetSyncWorker.enqueueNow(context)
            ListenableWorker.Result.success()
        }
    }

    companion object {
        private const val TAG = "PicTalkWidgetReact"
        private const val KEY_PHOTO_ID = "photo_id"
        private const val KEY_EMOJI = "emoji"

        fun enqueue(context: Context, photoId: String, emoji: String) {
            val request = OneTimeWorkRequestBuilder<WidgetReactWorker>()
                .setConstraints(
                    Constraints.Builder()
                        .setRequiredNetworkType(NetworkType.CONNECTED)
                        .build(),
                )
                .setInputData(
                    workDataOf(
                        KEY_PHOTO_ID to photoId,
                        KEY_EMOJI to emoji,
                    ),
                )
                .build()
            WorkManager.getInstance(context.applicationContext)
                .enqueueUniqueWork(
                    "pictalk_widget_react_${System.currentTimeMillis()}",
                    ExistingWorkPolicy.KEEP,
                    request,
                )
        }
    }
}
