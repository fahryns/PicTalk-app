package com.pictalk.pictalk.widget

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Handles taps that should not open the app: reactions and the refresh button.
 */
class WidgetActionReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            WidgetActions.ACTION_REACT -> {
                val photoId = intent.getStringExtra(WidgetActions.EXTRA_PHOTO_ID)
                val emoji = intent.getStringExtra(WidgetActions.EXTRA_EMOJI)
                if (photoId.isNullOrEmpty() || emoji.isNullOrEmpty()) return

                val store = WidgetStore(context)
                if (store.applyReaction(photoId, emoji)) {
                    WidgetRenderer.updateAll(context)
                }
                WidgetReactWorker.enqueue(context, photoId, emoji)
            }

            WidgetActions.ACTION_REFRESH -> {
                // Perform the network fetch off the main thread and repaint as
                // soon as it finishes, instead of waiting for WorkManager.
                val pending = goAsync()
                val appContext = context.applicationContext
                val store = WidgetStore(appContext)
                store.setRefreshing(true)
                WidgetRenderer.updateAll(appContext)
                Thread {
                    try {
                        WidgetSyncWorker.performSync(appContext)
                    } finally {
                        store.setRefreshing(false)
                        WidgetRenderer.updateAll(appContext)
                        pending.finish()
                    }
                }.start()
            }
        }
    }
}
