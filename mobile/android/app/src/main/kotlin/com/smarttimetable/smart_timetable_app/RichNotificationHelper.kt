package com.smarttimetable.smart_timetable_app

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Color
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import kotlin.math.abs

/**
 * Native Kotlin RemoteViews engine for Daymark rich notifications.
 * Supports:
 * - 8 themes (Premium Purple, AMOLED Black, Minimal White, Ocean Blue,
 *   Emerald Green, Sunset Orange, Dynamic Subject Colours, System Default)
 * - 10 notification card types with distinct category pills & accent tints
 * - Custom sound & vibration profiles (respecting Android 8+ channel rules)
 * - Lock-screen privacy (public vs private) without bypassing OS lock screen
 * - Auto-removal via setTimeoutAfter for completed classes
 * - Interactive View, Snooze (10m), Done, and Dismiss buttons
 */
object RichNotificationHelper {

    private data class ThemeColors(
        val bg: Int,
        val title: Int,
        val body: Int,
        val muted: Int,
        val accent: Int,
        val btnBg: Int,
    )

    private fun parseColorSafe(hex: String?, fallback: Int): Int {
        if (hex.isNullOrBlank()) return fallback
        return try {
            Color.parseColor(hex.trim())
        } catch (_: Exception) {
            fallback
        }
    }

    private fun resolveSubjectColor(subject: String): Int {
        val palette = intArrayOf(
            Color.parseColor("#5942D4"),
            Color.parseColor("#1C3D72"),
            Color.parseColor("#0B6E58"),
            Color.parseColor("#9F1D48"),
            Color.parseColor("#C2590A"),
            Color.parseColor("#0F766E"),
        )
        return palette[abs(subject.hashCode()) % palette.size]
    }

    private fun typeBadge(type: String): Pair<String, Int> = when (type.lowercase()) {
        "upcoming_class" -> "UPCOMING CLASS" to Color.parseColor("#5942D4")
        "ongoing_class" -> "LIVE NOW" to Color.parseColor("#059669")
        "exam" -> "EXAMINATION" to Color.parseColor("#DC2626")
        "assignment" -> "ASSIGNMENT" to Color.parseColor("#D97706")
        "mess_menu" -> "MESS MENU" to Color.parseColor("#C2590A")
        "holiday" -> "HOLIDAY" to Color.parseColor("#0D9488")
        "cancellation" -> "CANCELLED" to Color.parseColor("#B91C1C")
        "personal_reminder" -> "REMINDER" to Color.parseColor("#2563EB")
        "emergency_alert" -> "EMERGENCY" to Color.parseColor("#DC2626")
        else -> "ANNOUNCEMENT" to Color.parseColor("#7C3AED")
    }

    private fun resolveTheme(
        context: Context,
        theme: String,
        accentHex: String,
        subject: String,
        notifType: String,
    ): ThemeColors {
        val defaultAccent = typeBadge(notifType).second
        val customAccent = parseColorSafe(accentHex, defaultAccent)
        val isNight = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES

        val effectiveTheme = if (theme == "system_default") {
            if (isNight) "amoled_black" else "minimal_white"
        } else {
            theme.lowercase()
        }

        return when (effectiveTheme) {
            "amoled_black" -> ThemeColors(
                bg = Color.parseColor("#000000"),
                title = Color.parseColor("#FFFFFF"),
                body = Color.parseColor("#E2E8F0"),
                muted = Color.parseColor("#94A3B8"),
                accent = customAccent,
                btnBg = Color.parseColor("#26FFFFFF"),
            )
            "minimal_white" -> ThemeColors(
                bg = Color.parseColor("#FFFFFF"),
                title = Color.parseColor("#0F172A"),
                body = Color.parseColor("#334155"),
                muted = Color.parseColor("#64748B"),
                accent = customAccent,
                btnBg = Color.parseColor("#140F172A"),
            )
            "ocean_blue" -> ThemeColors(
                bg = Color.parseColor("#0B1F3F"),
                title = Color.parseColor("#FFFFFF"),
                body = Color.parseColor("#DBEAFE"),
                muted = Color.parseColor("#93C5FD"),
                accent = parseColorSafe(accentHex, Color.parseColor("#38BDF8")),
                btnBg = Color.parseColor("#2EFFFFFF"),
            )
            "emerald_green" -> ThemeColors(
                bg = Color.parseColor("#07271F"),
                title = Color.parseColor("#FFFFFF"),
                body = Color.parseColor("#D1FAE5"),
                muted = Color.parseColor("#6EE7B7"),
                accent = parseColorSafe(accentHex, Color.parseColor("#10B981")),
                btnBg = Color.parseColor("#2EFFFFFF"),
            )
            "sunset_orange" -> ThemeColors(
                bg = Color.parseColor("#2B140C"),
                title = Color.parseColor("#FFFFFF"),
                body = Color.parseColor("#FFEDD5"),
                muted = Color.parseColor("#FDBA74"),
                accent = parseColorSafe(accentHex, Color.parseColor("#F97316")),
                btnBg = Color.parseColor("#2EFFFFFF"),
            )
            "dynamic_subject" -> {
                val dyn = resolveSubjectColor(subject)
                val darkDyn = Color.rgb(
                    (Color.red(dyn) * 0.42).toInt(),
                    (Color.green(dyn) * 0.42).toInt(),
                    (Color.blue(dyn) * 0.42).toInt(),
                )
                ThemeColors(
                    bg = darkDyn,
                    title = Color.parseColor("#FFFFFF"),
                    body = Color.parseColor("#F1F5F9"),
                    muted = Color.parseColor("#CBD5E1"),
                    accent = dyn,
                    btnBg = Color.parseColor("#33FFFFFF"),
                )
            }
            else -> ThemeColors( // premium_purple
                bg = Color.parseColor("#23164C"),
                title = Color.parseColor("#FFFFFF"),
                body = Color.parseColor("#EDE9FE"),
                muted = Color.parseColor("#C4B5FD"),
                accent = customAccent,
                btnBg = Color.parseColor("#30FFFFFF"),
            )
        }
    }

    private fun ensureChannel(
        context: Context,
        soundProfile: String,
        vibrationPattern: String,
        isEmergency: Boolean,
    ): String {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = if (isEmergency) {
            "daymark_emergency_v1"
        } else {
            "daymark_rich_${soundProfile}_${vibrationPattern}_v1"
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && nm.getNotificationChannel(channelId) == null) {
            val importance = when {
                isEmergency || soundProfile == "urgent" -> NotificationManager.IMPORTANCE_HIGH
                soundProfile == "silent" -> NotificationManager.IMPORTANCE_LOW
                else -> NotificationManager.IMPORTANCE_HIGH
            }
            val name = if (isEmergency) "Daymark Emergency Alerts" else "Daymark Rich Cards (${soundProfile.replaceFirstChar { it.uppercase() }})"
            val ch = NotificationChannel(channelId, name, importance).apply {
                description = "Customizable Daymark schedule, class, reminder, and announcement cards."
                when (vibrationPattern) {
                    "off" -> enableVibration(false)
                    "short" -> {
                        enableVibration(true)
                        this.vibrationPattern = longArrayOf(0, 120)
                    }
                    "double" -> {
                        enableVibration(true)
                        this.vibrationPattern = longArrayOf(0, 140, 110, 140)
                    }
                    "pulse" -> {
                        enableVibration(true)
                        this.vibrationPattern = longArrayOf(0, 220, 100, 120, 100, 220)
                    }
                    else -> {
                        enableVibration(true)
                    }
                }
                if (soundProfile == "silent" && !isEmergency) {
                    setSound(null, null)
                } else {
                    val uri = when {
                        isEmergency || soundProfile == "urgent" -> RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                        soundProfile == "chime" || soundProfile == "gentle" ->
                            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                        else -> RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                    }
                    val attrs = AudioAttributes.Builder()
                        .setUsage(if (isEmergency) AudioAttributes.USAGE_ALARM else AudioAttributes.USAGE_NOTIFICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                    setSound(uri, attrs)
                }
            }
            nm.createNotificationChannel(ch)
        }
        return channelId
    }

    fun showRichNotification(
        context: Context,
        notifId: Int,
        title: String,
        timingRoom: String,
        faculty: String,
        countdown: String,
        progress: Int,
        nextClass: String,
        notifType: String,
        theme: String,
        accentHex: String,
        soundProfile: String,
        vibrationPattern: String,
        privacy: String,
        autoTimeoutMs: Long,
        itemKey: String,
    ) {
        val isEmergency = notifType.equals("emergency_alert", ignoreCase = true)
        val channelId = ensureChannel(context, soundProfile, vibrationPattern, isEmergency)
        val colors = resolveTheme(context, theme, accentHex, title, notifType)
        val (badgeText, badgeDefaultColor) = typeBadge(notifType)
        val badgeColor = if (isEmergency || notifType == "exam" || notifType == "cancellation") {
            badgeDefaultColor
        } else {
            colors.accent
        }

        val pkg = context.packageName
        val compact = RemoteViews(pkg, R.layout.notif_card_compact)
        val expanded = RemoteViews(pkg, R.layout.notif_card_expanded)

        fun styleBg(rv: RemoteViews) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                rv.setColorStateList(R.id.notif_root, "setBackgroundTintList", ColorStateList.valueOf(colors.bg))
                rv.setColorStateList(R.id.notif_badge, "setBackgroundTintList", ColorStateList.valueOf(badgeColor))
            } else {
                rv.setInt(R.id.notif_root, "setBackgroundColor", colors.bg)
                rv.setInt(R.id.notif_badge, "setBackgroundColor", badgeColor)
            }
        }

        // Populate Compact Card
        styleBg(compact)
        compact.setTextViewText(R.id.notif_badge, badgeText)
        compact.setTextViewText(R.id.notif_time_meta, timingRoom)
        compact.setTextColor(R.id.notif_time_meta, colors.muted)
        compact.setTextViewText(R.id.notif_title, title)
        compact.setTextColor(R.id.notif_title, colors.title)
        compact.setTextViewText(R.id.notif_subtitle, if (faculty.isNotBlank()) faculty else nextClass)
        compact.setTextColor(R.id.notif_subtitle, colors.body)
        compact.setTextViewText(R.id.notif_countdown, countdown)
        compact.setTextColor(R.id.notif_countdown, if (countdown.isBlank()) Color.TRANSPARENT else colors.accent)
        if (progress in 0..100) {
            compact.setViewVisibility(R.id.notif_progress, View.VISIBLE)
            compact.setProgressBar(R.id.notif_progress, 100, progress, false)
        } else {
            compact.setViewVisibility(R.id.notif_progress, View.GONE)
        }

        // Populate Expanded Card
        styleBg(expanded)
        expanded.setTextViewText(R.id.notif_badge, badgeText)
        expanded.setTextColor(R.id.notif_brand, colors.muted)
        expanded.setTextViewText(R.id.notif_title, title)
        expanded.setTextColor(R.id.notif_title, colors.title)
        expanded.setTextViewText(R.id.notif_countdown, countdown)
        expanded.setTextColor(R.id.notif_countdown, colors.accent)
        expanded.setTextViewText(R.id.notif_timing, timingRoom)
        expanded.setTextColor(R.id.notif_timing, colors.body)
        if (faculty.isNotBlank()) {
            expanded.setViewVisibility(R.id.notif_faculty, View.VISIBLE)
            expanded.setTextViewText(R.id.notif_faculty, faculty)
            expanded.setTextColor(R.id.notif_faculty, colors.muted)
        } else {
            expanded.setViewVisibility(R.id.notif_faculty, View.GONE)
        }
        if (progress in 0..100) {
            expanded.setViewVisibility(R.id.notif_progress, View.VISIBLE)
            expanded.setProgressBar(R.id.notif_progress, 100, progress, false)
        } else {
            expanded.setViewVisibility(R.id.notif_progress, View.GONE)
        }
        if (nextClass.isNotBlank()) {
            expanded.setViewVisibility(R.id.notif_next, View.VISIBLE)
            expanded.setTextViewText(R.id.notif_next, nextClass)
            expanded.setTextColor(R.id.notif_next, colors.body)
        } else {
            expanded.setViewVisibility(R.id.notif_next, View.GONE)
        }

        // Wire Interactive PendingIntents
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val openIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra("open_notif_type", notifType)
        }
        val viewPi = PendingIntent.getActivity(context, notifId * 10 + 1, openIntent, flags)

        fun actionPi(action: String, code: Int): PendingIntent {
            val i = Intent(context, NotificationActionReceiver::class.java).apply {
                this.action = action
                putExtra("notif_id", notifId)
                putExtra("item_key", itemKey)
                putExtra("title", title)
                putExtra("subtitle", timingRoom)
                putExtra("faculty", faculty)
                putExtra("next_class", nextClass)
                putExtra("notif_type", notifType)
                putExtra("theme", theme)
                putExtra("accent_hex", accentHex)
                putExtra("sound_profile", soundProfile)
                putExtra("vibration_pattern", vibrationPattern)
                putExtra("privacy", privacy)
                putExtra("snooze_minutes", 10)
            }
            return PendingIntent.getBroadcast(context, notifId * 10 + code, i, flags)
        }

        val btnIds = intArrayOf(R.id.btn_view, R.id.btn_snooze, R.id.btn_done, R.id.btn_dismiss)
        for (id in btnIds) {
            expanded.setTextColor(id, colors.title)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                expanded.setColorStateList(id, "setBackgroundTintList", ColorStateList.valueOf(colors.btnBg))
            }
        }
        expanded.setOnClickPendingIntent(R.id.btn_view, viewPi)
        expanded.setOnClickPendingIntent(R.id.btn_snooze, actionPi(NotificationActionReceiver.ACTION_SNOOZE, 2))
        expanded.setOnClickPendingIntent(R.id.btn_done, actionPi(NotificationActionReceiver.ACTION_DONE, 3))
        expanded.setOnClickPendingIntent(R.id.btn_dismiss, actionPi(NotificationActionReceiver.ACTION_DISMISS, 4))

        val visibility = if (privacy == "private") {
            NotificationCompat.VISIBILITY_PRIVATE
        } else {
            NotificationCompat.VISIBILITY_PUBLIC
        }

        val builder = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setColor(badgeColor)
            .setContentTitle(title)
            .setContentText(timingRoom)
            .setSubText("Daymark")
            .setTicker(title)
            .setContentIntent(viewPi)
            .setAutoCancel(true)
            .setOngoing(false)
            .setPriority(if (isEmergency) NotificationCompat.PRIORITY_MAX else NotificationCompat.PRIORITY_HIGH)
            .setVisibility(visibility)
            .setCategory(if (isEmergency) NotificationCompat.CATEGORY_ALARM else NotificationCompat.CATEGORY_EVENT)
            .setStyle(NotificationCompat.DecoratedCustomViewStyle())
            .setCustomContentView(compact)
            .setCustomBigContentView(expanded)
            .setCustomHeadsUpContentView(compact)

        if (autoTimeoutMs > 0L) {
            builder.setTimeoutAfter(autoTimeoutMs)
        }

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(notifId, builder.build())
    }

    fun scheduleSnoozed(
        context: Context,
        notifId: Int,
        delayMinutes: Int,
        title: String,
        timingRoom: String,
        faculty: String,
        nextClass: String,
        notifType: String,
        theme: String,
        accentHex: String,
        soundProfile: String,
        vibrationPattern: String,
        privacy: String,
    ) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val triggerMs = System.currentTimeMillis() + (delayMinutes.coerceAtLeast(1) * 60_000L)
        val i = Intent(context, NotificationActionReceiver::class.java).apply {
            action = NotificationActionReceiver.ACTION_FIRE_SNOOZED
            putExtra("notif_id", notifId)
            putExtra("title", title)
            putExtra("subtitle", timingRoom)
            putExtra("faculty", faculty)
            putExtra("next_class", nextClass)
            putExtra("notif_type", notifType)
            putExtra("theme", theme)
            putExtra("accent_hex", accentHex)
            putExtra("sound_profile", soundProfile)
            putExtra("vibration_pattern", vibrationPattern)
            putExtra("privacy", privacy)
        }
        val pi = PendingIntent.getBroadcast(
            context,
            88000 + (notifId % 500),
            i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !am.canScheduleExactAlarms()) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, pi)
        } else {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, pi)
        }
    }
}
