import 'package:flutter/material.dart';

import 'data/models/timetable_models.dart';
import 'data/services/api_service.dart';
import 'data/services/background_sync_service.dart';
import 'data/services/local_cache_service.dart';
import 'data/services/notification_service.dart';
import 'ui/core/theme.dart';
import 'ui/features/auth/auth_screen.dart';
import 'ui/features/home/home_shell.dart';
import 'ui/features/splash/gvn_splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize timezone (Asia/Kolkata), notification channels, exact alarm plugin,
  // and deferrable WorkManager periodic sync.
  await NotificationService.instance.init();
  await BackgroundSyncService.initializeAndRegister();

  final api = ApiService();
  await api.init();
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

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final splashMin = Future<void>.delayed(const Duration(milliseconds: 1150));
    if (widget.api.hasToken) {
      final cachedUser = await widget.cache.loadUser();
      if (cachedUser != null) {
        _user = cachedUser;
      } else {
        try {
          _user = await widget.api.fetchMe();
          await widget.cache.saveUser(_user!);
        } catch (_) {
          // Offline without cached user -> remain on auth screen
        }
      }
    }
    await splashMin;
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smart Timetable AI · GVN',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      ),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: _checking
            ? const GvnSplashScreen(key: ValueKey('splash'))
            : _user == null
                ? AuthScreen(
                    key: const ValueKey('auth'),
                    api: widget.api,
                    onAuthenticated: (u) async {
                      await widget.cache.saveUser(u);
                      if (mounted) setState(() => _user = u);
                    },
                  )
                : HomeShell(
                    key: const ValueKey('home'),
                    api: widget.api,
                    cache: widget.cache,
                    initialUser: _user!,
                    onLoggedOut: () => setState(() => _user = null),
                  ),
      ),
    );
  }
}
