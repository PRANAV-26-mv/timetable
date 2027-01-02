import 'package:flutter/material.dart';

import 'data/models/festival_garden_models.dart';
import 'data/models/timetable_models.dart';
import 'data/services/api_service.dart';
import 'data/services/background_sync_service.dart';
import 'data/services/local_cache_service.dart';
import 'data/services/notification_service.dart';
import 'ui/core/app_feedback.dart';
import 'ui/core/theme.dart';
import 'ui/features/auth/auth_screen.dart';
import 'ui/features/home/home_shell.dart';
import 'ui/features/splash/gvn_splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Safe startup init so a transient plugin issue never freezes on launch
  try {
    await AppTheme.loadThemeMode();
  } catch (_) {}
  try {
    await FestivalGardenCache.loadAnimationPref();
  } catch (_) {}
  try {
    await AppFeedback.load();
  } catch (_) {}
  try {
    await NotificationService.instance.init();
  } catch (_) {}
  try {
    await BackgroundSyncService.initializeAndRegister();
  } catch (_) {}

  final api = ApiService();
  try {
    await api.init();
  } catch (_) {}
  final cache = LocalCacheService();

  runApp(SmartTimetableApp(api: api, cache: cache));
}

class SmartTimetableApp extends StatefulWidget {
  const SmartTimetableApp({
    super.key,
    required this.api,
    required this.cache,
  });

  final ApiService api;
  final LocalCacheService cache;

  @override
  State<SmartTimetableApp> createState() => _SmartTimetableAppState();
}

class _SmartTimetableAppState extends State<SmartTimetableApp> {
  bool _checking = true;
  UserProfile? _user;
  String? _logoutNotice;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final splashMin = Future<void>.delayed(const Duration(milliseconds: 1100));
    try {
      if (widget.api.hasToken) {
        final cachedUser = await widget.cache.loadUser();
        if (cachedUser != null) {
          _user = cachedUser;
          AppTheme.setRole(
            isSuperAdmin: _user!.isSuperAdmin,
            isAdmin: _user!.isAdmin,
            assignedTheme: _user!.assignedTheme,
          );
        } else {
          // Bound startup network check so Render cold-start never traps user on splash
          _user = await widget.api.fetchMe().timeout(const Duration(seconds: 3));
          AppTheme.setRole(
            isSuperAdmin: _user!.isSuperAdmin,
            isAdmin: _user!.isAdmin,
            assignedTheme: _user!.assignedTheme,
          );
          await widget.cache.saveUser(_user!);
        }
      }
    } on ApiException catch (e) {
      if (e.isServicePaused) {
        await widget.api.setToken(null);
        await widget.cache.clearAll();
        await NotificationService.instance.cancelAllScheduled();
        _user = null;
        _logoutNotice = e.message;
      }
    } catch (_) {
      // Offline / slow server -> proceed cleanly to AuthScreen without hanging
    }
    await splashMin;
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AppTheme.revisionNotifier,
      builder: (context, _, _) => ValueListenableBuilder<ThemeMode>(
        valueListenable: AppTheme.themeModeNotifier,
        builder: (context, themeMode, _) => MaterialApp(
          title: 'Daymark',
          debugShowCheckedModeBanner: false,
          themeMode: themeMode,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeAnimationDuration: const Duration(milliseconds: 280),
          themeAnimationCurve: Curves.easeOutCubic,
          scrollBehavior: const MaterialScrollBehavior().copyWith(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          ),
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 380),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: _checking
                ? const GvnSplashScreen(key: ValueKey('splash'))
                : _user == null
                    ? AuthScreen(
                        key: const ValueKey('auth'),
                        api: widget.api,
                        initialNotice: _logoutNotice,
                        onAuthenticated: (u) async {
                          AppTheme.setRole(
                            isSuperAdmin: u.isSuperAdmin,
                            isAdmin: u.isAdmin,
                            assignedTheme: u.assignedTheme,
                          );
                          await widget.cache.saveUser(u);
                          if (mounted) {
                            setState(() {
                              _user = u;
                              _logoutNotice = null;
                            });
                          }
                        },
                      )
                    : HomeShell(
                        key: ValueKey('home_${AppTheme.current.kind.name}_${AppTheme.accentPreset.name}'),
                        api: widget.api,
                        cache: widget.cache,
                        initialUser: _user!,
                        onLoggedOut: ({String? notice}) {
                          AppTheme.setRole();
                          setState(() {
                            _user = null;
                            _logoutNotice = notice;
                          });
                        },
                      ),
          ),
        ),
      ),
    );
  }
}
