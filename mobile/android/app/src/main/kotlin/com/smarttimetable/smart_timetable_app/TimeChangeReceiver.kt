package com.smarttimetable.smart_timetable_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences

/**
 * Listens for device reboot, timezone changes, and clock adjustments.
 * Persists a lightweight flag in FlutterSharedPreferences so the Flutter exact-alarm
 * scheduler reconciles Asia/Kolkata alarms cleanly on next wake/sync.
 * Note: Exact alarms themselves are restored directly by
 * ScheduledNotificationBootReceiver (flutter_local_notifications).
 */
class TimeChangeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (
            action == Intent.ACTION_TIMEZONE_CHANGED ||
            action == Intent.ACTION_TIME_CHANGED ||
            action == Intent.ACTION_BOOT_COMPLETED ||
            action == Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            RichNotificationHelper.restoreAllFromStorage(context)
            val prefs: SharedPreferences =
                context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.edit()
                .putBoolean("flutter.needs_alarm_reschedule", true)
                .putString("flutter.last_system_event", action)
                .apply()
        }
    }
}
