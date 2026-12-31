package com.smarttimetable.smart_timetable_app

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Handles interactive buttons on Daymark's native RemoteViews notifications:
 * - ACTION_DISMISS: removes notification immediately
 * - ACTION_DONE: removes notification & records completed key so it won't re-appear
 * - ACTION_SNOOZE: dismisses & reschedules exact 10-minute AlarmManager wakeup
 * - ACTION_FIRE_SNOOZED: renders the snoozed rich notification card outside the app
 */
class NotificationActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        val notifId = intent.getIntExtra("notif_id", 0)
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        when (action) {
            ACTION_DISMISS -> {
                if (notifId != 0) nm.cancel(notifId)
            }

            ACTION_DONE -> {
                if (notifId != 0) nm.cancel(notifId)
                val itemKey = intent.getStringExtra("item_key") ?: notifId.toString()
                val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                val prev = prefs.getString("flutter.completed_notif_keys", "") ?: ""
                val items = prev.split(",").filter { it.isNotBlank() }.toMutableSet()
                items.add(itemKey)
                prefs.edit().putString("flutter.completed_notif_keys", items.joinToString(",")).apply()
            }

            ACTION_SNOOZE -> {
                if (notifId != 0) nm.cancel(notifId)
                val title = intent.getStringExtra("title") ?: "Reminder"
                val subtitle = intent.getStringExtra("subtitle") ?: ""
                val faculty = intent.getStringExtra("faculty") ?: ""
                val nextClass = intent.getStringExtra("next_class") ?: ""
                val notifType = intent.getStringExtra("notif_type") ?: "personal_reminder"
                val theme = intent.getStringExtra("theme") ?: "premium_purple"
                val accentHex = intent.getStringExtra("accent_hex") ?: "#5942D4"
                val soundProfile = intent.getStringExtra("sound_profile") ?: "default"
                val vibrationPattern = intent.getStringExtra("vibration_pattern") ?: "default"
                val privacy = intent.getStringExtra("privacy") ?: "public"
                val minutes = intent.getIntExtra("snooze_minutes", 10)

                RichNotificationHelper.scheduleSnoozed(
                    context = context,
                    notifId = notifId,
                    delayMinutes = minutes,
                    title = title,
                    timingRoom = subtitle,
                    faculty = faculty,
                    nextClass = nextClass,
                    notifType = notifType,
                    theme = theme,
                    accentHex = accentHex,
                    soundProfile = soundProfile,
                    vibrationPattern = vibrationPattern,
                    privacy = privacy,
                )
            }

            ACTION_FIRE_SCHEDULED -> {
                if (notifId != 0) {
                    RichNotificationHelper.fireScheduledFromStorage(context, notifId)
                }
            }

            ACTION_FIRE_SNOOZED -> {
                RichNotificationHelper.showRichNotification(
                    context = context,
                    notifId = if (notifId != 0) notifId else 8801,
                    title = intent.getStringExtra("title") ?: "Snoozed Reminder",
                    timingRoom = intent.getStringExtra("subtitle") ?: "",
                    faculty = intent.getStringExtra("faculty") ?: "",
                    countdown = "Snoozed",
                    progress = -1,
                    nextClass = intent.getStringExtra("next_class") ?: "",
                    notifType = intent.getStringExtra("notif_type") ?: "personal_reminder",
                    theme = intent.getStringExtra("theme") ?: "premium_purple",
                    accentHex = intent.getStringExtra("accent_hex") ?: "#5942D4",
                    soundProfile = intent.getStringExtra("sound_profile") ?: "default",
                    vibrationPattern = intent.getStringExtra("vibration_pattern") ?: "default",
                    privacy = intent.getStringExtra("privacy") ?: "public",
                    autoTimeoutMs = 0L,
                    itemKey = intent.getStringExtra("item_key") ?: "snoozed_$notifId",
                )
            }
        }
    }

    companion object {
        const val ACTION_DISMISS = "com.smarttimetable.ACTION_DISMISS"
        const val ACTION_DONE = "com.smarttimetable.ACTION_DONE"
        const val ACTION_SNOOZE = "com.smarttimetable.ACTION_SNOOZE"
        const val ACTION_FIRE_SNOOZED = "com.smarttimetable.ACTION_FIRE_SNOOZED"
        const val ACTION_FIRE_SCHEDULED = "com.smarttimetable.ACTION_FIRE_SCHEDULED"
    }
}
