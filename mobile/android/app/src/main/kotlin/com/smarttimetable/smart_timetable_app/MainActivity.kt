package com.smarttimetable.smart_timetable_app

import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.media.ToneGenerator
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.view.SoundEffectConstants
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.smarttimetable/android_system"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canScheduleExactAlarms" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
                            result.success(alarmManager.canScheduleExactAlarms())
                        } else {
                            result.success(true)
                        }
                    }

                    "openExactAlarmSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                                data = Uri.parse("package:$packageName")
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                        }
                        result.success(true)
                    }

                    "isIgnoringBatteryOptimizations" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                            result.success(pm.isIgnoringBatteryOptimizations(packageName))
                        } else {
                            result.success(true)
                        }
                    }

                    "requestIgnoreBatteryOptimizations" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                            if (!pm.isIgnoringBatteryOptimizations(packageName)) {
                                val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                    data = Uri.parse("package:$packageName")
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(intent)
                            }
                        }
                        result.success(true)
                    }

                    "openAppNotificationSettings" -> {
                        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                            putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    }

                    "showRichNotification" -> {
                        RichNotificationHelper.showRichNotification(
                            context = this,
                            notifId = call.argument<Int>("id") ?: 8801,
                            title = call.argument<String>("title") ?: "Daymark",
                            timingRoom = call.argument<String>("timingRoom") ?: "",
                            faculty = call.argument<String>("faculty") ?: "",
                            countdown = call.argument<String>("countdown") ?: "",
                            progress = call.argument<Int>("progress") ?: -1,
                            nextClass = call.argument<String>("nextClass") ?: "",
                            notifType = call.argument<String>("notifType") ?: "upcoming_class",
                            theme = call.argument<String>("theme") ?: "premium_purple",
                            accentHex = call.argument<String>("accentHex") ?: "#5942D4",
                            soundProfile = call.argument<String>("soundProfile") ?: "default",
                            vibrationPattern = call.argument<String>("vibrationPattern") ?: "default",
                            privacy = call.argument<String>("privacy") ?: "public",
                            autoTimeoutMs = (call.argument<Number>("autoTimeoutMs") ?: 0L).toLong(),
                            itemKey = call.argument<String>("itemKey") ?: "",
                        )
                        result.success(true)
                    }

                    "cancelRichNotification" -> {
                        val id = call.argument<Int>("id") ?: 0
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        if (id != 0) nm.cancel(id)
                        result.success(true)
                    }

                    "consumeCompletedActionIds" -> {
                        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        val raw = prefs.getString("flutter.completed_notif_keys", "") ?: ""
                        prefs.edit().remove("flutter.completed_notif_keys").apply()
                        val list = raw.split(",").filter { it.isNotBlank() }
                        result.success(list)
                    }

                    "scheduleRichAlarm" -> {
                        RichNotificationHelper.scheduleRichAt(
                            context = this,
                            notifId = call.argument<Int>("id") ?: 1000,
                            triggerAtMs = (call.argument<Number>("triggerAtMs") ?: 0L).toLong(),
                            repeatMode = call.argument<String>("repeatMode") ?: "once",
                            title = call.argument<String>("title") ?: "Daymark",
                            timingRoom = call.argument<String>("timingRoom") ?: "",
                            faculty = call.argument<String>("faculty") ?: "",
                            countdown = call.argument<String>("countdown") ?: "",
                            progress = call.argument<Int>("progress") ?: -1,
                            nextClass = call.argument<String>("nextClass") ?: "",
                            notifType = call.argument<String>("notifType") ?: "upcoming_class",
                            theme = call.argument<String>("theme") ?: "premium_purple",
                            accentHex = call.argument<String>("accentHex") ?: "#5942D4",
                            soundProfile = call.argument<String>("soundProfile") ?: "default",
                            vibrationPattern = call.argument<String>("vibrationPattern") ?: "default",
                            privacy = call.argument<String>("privacy") ?: "public",
                            autoTimeoutMs = (call.argument<Number>("autoTimeoutMs") ?: 0L).toLong(),
                            itemKey = call.argument<String>("itemKey") ?: "",
                        )
                        result.success(true)
                    }

                    "cancelRichRange" -> {
                        val minId = call.argument<Int>("minId") ?: 0
                        val maxId = call.argument<Int>("maxId") ?: 0
                        RichNotificationHelper.cancelRange(this, minId, maxId)
                        result.success(true)
                    }

                    "cancelAllRichAlarms" -> {
                        RichNotificationHelper.cancelAllScheduled(this)
                        result.success(true)
                    }

                    "countRichAlarms" -> {
                        result.success(RichNotificationHelper.countScheduled(this))
                    }

                    "setNotificationStyleMode" -> {
                        val mode = call.argument<String>("mode") ?: "rich"
                        RichNotificationHelper.setActiveStyleMode(this, mode)
                        result.success(true)
                    }

                    "updateHomeWidget" -> {
                        DaymarkWidgetProvider.saveAndRefresh(
                            context = this,
                            status = call.argument<String>("status") ?: "TODAY",
                            title = call.argument<String>("title") ?: "Open Daymark to sync",
                            meta = call.argument<String>("meta") ?: "",
                            next = call.argument<String>("next") ?: "",
                        )
                        result.success(true)
                    }

                    "playFxSound" -> {
                        val kind = call.argument<String>("kind") ?: "click"
                        result.success(true) // return immediately so UI never blocks
                        if (kind == "click") {
                            runOnUiThread {
                                try {
                                    window.decorView.playSoundEffect(SoundEffectConstants.CLICK)
                                } catch (_: Exception) {}
                            }
                            return@setMethodCallHandler
                        }
                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        if (am.ringerMode == AudioManager.RINGER_MODE_NORMAL) {
                            Thread {
                                try {
                                    val tg = ToneGenerator(AudioManager.STREAM_MUSIC, 65)
                                    when (kind) {
                                        "celebrate" -> {
                                            tg.startTone(ToneGenerator.TONE_PROP_ACK, 90)
                                            Thread.sleep(95)
                                            tg.startTone(ToneGenerator.TONE_PROP_BEEP2, 130)
                                            Thread.sleep(150)
                                        }
                                        "level_up" -> {
                                            tg.startTone(ToneGenerator.TONE_PROP_ACK, 80)
                                            Thread.sleep(85)
                                            tg.startTone(ToneGenerator.TONE_PROP_BEEP, 80)
                                            Thread.sleep(85)
                                            tg.startTone(ToneGenerator.TONE_PROP_BEEP2, 180)
                                            Thread.sleep(200)
                                        }
                                        "water" -> {
                                            tg.startTone(ToneGenerator.TONE_PROP_BEEP, 85)
                                            Thread.sleep(100)
                                        }
                                        else -> {
                                            tg.startTone(ToneGenerator.TONE_PROP_ACK, 55)
                                            Thread.sleep(70)
                                        }
                                    }
                                    tg.release()
                                } catch (_: Exception) {
                                }
                            }.start()
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
