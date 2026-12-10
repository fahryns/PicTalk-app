package com.pictalk.pictalk.widget

/** Intent contract shared by the widget, its receiver and MainActivity. */
object WidgetActions {
    const val ACTION_REACT = "com.pictalk.pictalk.widget.REACT"
    const val ACTION_REFRESH = "com.pictalk.pictalk.widget.REFRESH"

    const val EXTRA_PHOTO_ID = "photo_id"
    const val EXTRA_EMOJI = "emoji"
    const val EXTRA_ROUTE = "pictalk_route"
    const val EXTRA_WIDGET_ID = "widget_id"
}
