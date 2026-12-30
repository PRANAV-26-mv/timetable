import 'package:workmanager/workmanager.dart';

import 'api_service.dart';
import 'local_cache_service.dart';
import 'notification_service.dart';

const String kPeriodicSyncTaskName = 'st_periodic_timetable_sync';
const String kPeriodicSyncUniqueId = 'st_periodic_timetable_sync_job';

/// Battery-friendly WorkManager callback used ONLY for deferrable background sync.
/// Runs every 12 hours only when connected AND battery is not low, with exponential backoff.
/// Exact-time notification delivery is handled by Android AlarmManager via `NotificationService`.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      final api = ApiService();
      await api.init();
      final cache = LocalCacheService();

      if (!api.hasToken) {
        return true;
      }

      final needsReschedule = await cache.consumeNeedsReschedule();
      final oldHash = await cache.getLastScheduleHash();

      try {
        final me = await api.fetchMe();
        await cache.saveUser(me);
        if (me.servicePaused && !me.isSuperAdmin) {
          await NotificationService.instance.cancelAllScheduled();
          await api.setToken(null);
          await cache.clearAll();
          return true;
        }
        if (me.globalServicePaused || me.servicePaused) {
          await NotificationService.instance.cancelAllScheduled();
          await cache.setLastScheduleHash('PAUSED');
          return true;
        }

        final dashboard = await api.fetchDashboard();
        final settings = await api.fetchSettings();
        await cache.saveDashboard(dashboard.rawJson);
        await cache.saveSettings(settings);

        final newHash =
            '${dashboard.timetableVersion}|${settings.notificationTime}|${settings.androidNotificationsEnabled}|${settings.firstClassReminderEnabled}|${settings.perClassReminderEnabled}|${settings.perClassReminderMinutes}|${dashboard.weeklyClasses}';

        if (needsReschedule || newHash != oldHash) {
          await NotificationService.instance.rescheduleFromDashboard(
            dashboard: dashboard,
            settings: settings,
            cache: cache,
          );
        }
      } on ApiException catch (e) {
        if (e.isServicePaused) {
          await NotificationService.instance.cancelAllScheduled();
          await api.setToken(null);
          await cache.clearAll();
        }
      } catch (_) {
        if (needsReschedule) {
          final cachedDash = await cache.loadDashboard();
          final cachedSettings = await cache.loadSettings();
          if (cachedDash != null && cachedSettings != null) {
            await NotificationService.instance.rescheduleFromDashboard(
              dashboard: cachedDash,
              settings: cachedSettings,
              cache: cache,
            );
          }
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  });
}

class BackgroundSyncService {
  static Future<void> initializeAndRegister() async {
    await Workmanager().initialize(callbackDispatcher);
    await Workmanager().registerPeriodicTask(
      kPeriodicSyncUniqueId,
      kPeriodicSyncTaskName,
      frequency: const Duration(hours: 12),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 15),
      constraints: Constraints(
        networkType: NetworkType.connected,
        requiresBatteryNotLow: true,
      ),
    );
  }
}
