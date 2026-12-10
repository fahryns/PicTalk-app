package com.pictalk.pictalk.widget

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Repaints widgets as soon as the device finishes booting (or the app is
 * updated). RemoteViews bitmaps are not persisted by the launcher, so without
 * this the home-screen widget would sit on its initial "Loading photo…" layout
 * until the app is opened or the periodic worker runs.
 */
class WidgetBootReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            -> {
                val appContext = context.applicationContext
                // No refresh can be running across a reboot, so drop any flag
                // left behind by a process that was killed mid-sync.
                WidgetStore(appContext).setRefreshing(false)
                WidgetRenderer.updateAll(appContext)
                WidgetSyncWorker.enqueueNow(appContext)
            }
        }
    }
}
