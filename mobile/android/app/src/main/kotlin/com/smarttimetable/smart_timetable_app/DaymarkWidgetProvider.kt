package com.smarttimetable.smart_timetable_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews

/**
 * Battery-efficient Android Home Screen widget showing the current/upcoming
 * class, start time, and remaining duration. Reads cached SharedPreferences
 * only (zero background services or network polling) and opens Daymark on tap.
 */
class DaymarkWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) {
            updateWidget(context, appWidgetManager, id)
        }
    }

    companion object {
        private const val PREFS = "daymark_home_widget"
        private const val KEY_STATUS = "status"
        private const val KEY_TITLE = "title"
        private const val KEY_META = "meta"
        private const val KEY_NEXT = "next"

        fun saveAndRefresh(
            context: Context,
            status: String,
            title: String,
            meta: String,
            next: String,
        ) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString(KEY_STATUS, status)
                .putString(KEY_TITLE, title)
                .putString(KEY_META, meta)
                .putString(KEY_NEXT, next)
                .apply()

            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(ComponentName(context, DaymarkWidgetProvider::class.java))
            for (id in ids) {
                updateWidget(context, mgr, id)
            }
        }

        private fun updateWidget(context: Context, mgr: AppWidgetManager, appWidgetId: Int) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val status = prefs.getString(KEY_STATUS, "TODAY") ?: "TODAY"
            val title = prefs.getString(KEY_TITLE, "Open Daymark to sync") ?: "Open Daymark to sync"
            val meta = prefs.getString(KEY_META, "Tap to view your schedule") ?: "Tap to view your schedule"
            val next = prefs.getString(KEY_NEXT, "") ?: ""

            val views = RemoteViews(context.packageName, R.layout.daymark_widget)
            views.setTextViewText(R.id.widget_status_badge, status)
            views.setTextViewText(R.id.widget_current_title, title)
            views.setTextViewText(R.id.widget_current_meta, meta)
            if (next.isNotBlank()) {
                views.setViewVisibility(R.id.widget_next_line, View.VISIBLE)
                views.setTextViewText(R.id.widget_next_line, next)
            } else {
                views.setViewVisibility(R.id.widget_next_line, View.GONE)
            }

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pi = PendingIntent.getActivity(
                context,
                0,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, pi)

            mgr.updateAppWidget(appWidgetId, views)
        }
    }
}
