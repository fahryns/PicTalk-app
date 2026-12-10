package com.pictalk.pictalk.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle

/** Shared implementation for the two widget sizes. */
abstract class BasePicTalkWidgetProvider : AppWidgetProvider() {

    protected abstract val small: Boolean

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (widgetId in appWidgetIds) {
            appWidgetManager.updateAppWidget(
                widgetId,
                WidgetRenderer.build(context, widgetId, small),
            )
        }
        WidgetSyncWorker.enqueueNow(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        appWidgetManager.updateAppWidget(
            appWidgetId,
            WidgetRenderer.build(context, appWidgetId, small),
        )
    }

    override fun onEnabled(context: Context) {
        WidgetSyncWorker.schedulePeriodic(context)
        WidgetSyncWorker.enqueueNow(context)
    }

    override fun onDisabled(context: Context) {
        WidgetSyncWorker.enqueueNow(context)
    }
}

class PicTalkWidgetSmallProvider : BasePicTalkWidgetProvider() {
    override val small: Boolean = true
}

class PicTalkWidgetLargeProvider : BasePicTalkWidgetProvider() {
    override val small: Boolean = false
}
