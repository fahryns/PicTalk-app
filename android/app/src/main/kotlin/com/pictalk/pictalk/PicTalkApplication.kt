package com.pictalk.pictalk

import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import com.pictalk.pictalk.widget.WidgetSyncWorker

class PicTalkApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
        // Keeps the home-screen widget fresh even when the Flutter UI is closed.
        WidgetSyncWorker.schedulePeriodic(this)
    }

    /**
     * The push function targets `channel_id: "pictalk"`. Android 8+ drops
     * notifications posted to a channel that does not exist, so create it
     * before Firebase can deliver anything.
     */
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "PicTalk activity",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "New PAPs, reactions, comments and friend requests."
            enableVibration(true)
        }
        manager.createNotificationChannel(channel)
    }

    private companion object {
        const val CHANNEL_ID = "pictalk"
    }
}
