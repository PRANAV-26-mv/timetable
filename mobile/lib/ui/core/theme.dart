import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum UserRoleKind { student, admin, superAdmin }

enum AccentPreset {
  auto('Auto', Color(0xFF5942D4)),
  daymark('Indigo', Color(0xFF5942D4)),
  ocean('Ocean', Color(0xFF1C3D72)),
  emerald('Emerald', Color(0xFF0B6E58)),
  rose('Rose', Color(0xFF9F1D48)),
  sunset('Sunset', Color(0xFFC2590A));

  const AccentPreset(this.label, this.swatch);
  final String label;
  final Color swatch;
}

class RolePalette {
  const RolePalette({
    required this.kind,
    required this.label,
    required this.bg,
    required this.bgTop,
    required this.bgBottom,
    required this.surface,
    required this.midnight,
    required this.midnightEnd,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentBright,
    required this.accentSoft,
    required this.ringColor,
    required this.navTint,
    required this.heroGradient,
    required this.cardGradientDark,
  });

  final UserRoleKind kind;
  final String label;
  final Color bg;
  final Color bgTop;
  final Color bgBottom;
  final Color surface;
  final Color midnight;
  final Color midnightEnd;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentBright;
  final Color accentSoft;
  final Color ringColor;
  final Color navTint;
  final LinearGradient heroGradient;
  final LinearGradient cardGradientDark;

  /// Normal User / Student — Midnight Ocean × Coral Sunset
  static const RolePalette student = RolePalette(
    kind: UserRoleKind.student,
    label: 'STUDENT',
    bg: Color(0xFFF4F6FA),
    bgTop: Color(0xFFFCEEE9),
    bgBottom: Color(0xFFEEF3FB),
    surface: Color(0xFFFFFFFF),
    midnight: Color(0xFF0B132B),
    midnightEnd: Color(0xFFD94F3D),
    border: Color(0xFFE3E6EF),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textMuted: Color(0xFF64748B),
    accent: Color(0xFFD94F3D),
    accentBright: Color(0xFFFF8A75),
    accentSoft: Color(0x18D94F3D),
    ringColor: Color(0xFFFF9B88),
    navTint: Color(0xEE0B132B),
    heroGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF0B132B), Color(0xFF1C3D72), Color(0xFFD94F3D)],
    ),
    cardGradientDark: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF080E20), Color(0xFF16325F), Color(0xFFB63F30), Color(0xFF0B132B)],
    ),
  );

  /// Admin (Share Timetable Only) — Deep Forest × Warm Amber Gold
  static const RolePalette admin = RolePalette(
    kind: UserRoleKind.admin,
    label: 'ADMIN',
    bg: Color(0xFFF3F7F4),
    bgTop: Color(0xFFE6F3EC),
    bgBottom: Color(0xFFFAF4E6),
    surface: Color(0xFFFFFFFF),
    midnight: Color(0xFF0A241E),
    midnightEnd: Color(0xFFB47B1E),
    border: Color(0xFFDCE6DE),
    textPrimary: Color(0xFF0B1F1D),
    textSecondary: Color(0xFF3E5653),
    textMuted: Color(0xFF5F7874),
    accent: Color(0xFF0B6E58),
    accentBright: Color(0xFFF5C76B),
    accentSoft: Color(0x1A0B6E58),
    ringColor: Color(0xFFF5C76B),
    navTint: Color(0xEE0A241E),
    heroGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF0A241E), Color(0xFF0E5A48), Color(0xFFB47B1E)],
    ),
    cardGradientDark: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF071A15), Color(0xFF0D4E3F), Color(0xFF8F6116), Color(0xFF0A241E)],
    ),
  );

  /// Super Admin — Obsidian Charcoal × Rose Copper & Gold
  static const RolePalette superAdmin = RolePalette(
    kind: UserRoleKind.superAdmin,
    label: 'SUPER ADMIN',
    bg: Color(0xFFF9F4F5),
    bgTop: Color(0xFFF6E7EC),
    bgBottom: Color(0xFFF7EFE6),
    surface: Color(0xFFFFFFFF),
    midnight: Color(0xFF160E14),
    midnightEnd: Color(0xFFC26A2E),
    border: Color(0xFFE8DCE0),
    textPrimary: Color(0xFF1E1117),
    textSecondary: Color(0xFF59404A),
    textMuted: Color(0xFF7A5E68),
    accent: Color(0xFF9F1D48),
    accentBright: Color(0xFFE08C55),
    accentSoft: Color(0x189F1D48),
    ringColor: Color(0xFFF7CE76),
    navTint: Color(0xEE160E14),
    heroGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF160E14), Color(0xFF5B1636), Color(0xFFC26A2E)],
    ),
    cardGradientDark: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF110A0F), Color(0xFF47122B), Color(0xFFA05424), Color(0xFF1A0F16)],
    ),
  );
  /// Custom Daymark Indigo × Warm Peach Gold
  static const RolePalette daymarkPreset = RolePalette(
    kind: UserRoleKind.student,
    label: 'DAYMARK',
    bg: Color(0xFFF5F3FC),
    bgTop: Color(0xFFEEE8FD),
    bgBottom: Color(0xFFFFF4E4),
    surface: Color(0xFFFFFFFF),
    midnight: Color(0xFF23164C),
    midnightEnd: Color(0xFF5942D4),
    border: Color(0xFFE3DDF5),
    textPrimary: Color(0xFF16102A),
    textSecondary: Color(0xFF473E63),
    textMuted: Color(0xFF696086),
    accent: Color(0xFF5942D4),
    accentBright: Color(0xFF9B87FF),
    accentSoft: Color(0x1A5942D4),
    ringColor: Color(0xFFFFC87A),
    navTint: Color(0xEE23164C),
    heroGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF23164C), Color(0xFF4833B5), Color(0xFF5942D4)],
    ),
    cardGradientDark: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF180E36), Color(0xFF3E299E), Color(0xFF5942D4), Color(0xFF23164C)],
    ),
  );

  /// Custom Sunset Amber × Charcoal
  static const RolePalette sunsetPreset = RolePalette(
    kind: UserRoleKind.student,
    label: 'SUNSET',
    bg: Color(0xFFFAF5F0),
    bgTop: Color(0xFFFCEFE2),
    bgBottom: Color(0xFFF5EFE9),
    surface: Color(0xFFFFFFFF),
    midnight: Color(0xFF24160F),
    midnightEnd: Color(0xFFC2590A),
    border: Color(0xFFEADED3),
    textPrimary: Color(0xFF1F140E),
    textSecondary: Color(0xFF5B4336),
    textMuted: Color(0xFF7B6052),
    accent: Color(0xFFC2590A),
    accentBright: Color(0xFFFF9E5E),
    accentSoft: Color(0x1AC2590A),
    ringColor: Color(0xFFFFC28A),
    navTint: Color(0xEE24160F),
    heroGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF24160F), Color(0xFF7A3210), Color(0xFFD96D1F)],
    ),
    cardGradientDark: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF1A0F0A), Color(0xFF63280B), Color(0xFFB55415), Color(0xFF24160F)],
    ),
  );
}

/// Role-aware application theme with custom accent presets and true AMOLED pure-black mode.
class AppTheme {
  static const String _kThemeModeKey = 'st_theme_mode';
  static const String _kAmoledKey = 'st_amoled_mode';
  static const String _kAccentKey = 'st_accent_preset';

  static RolePalette _rolePalette = RolePalette.daymarkPreset;
  static RolePalette _active = RolePalette.daymarkPreset;
  static AccentPreset _preset = AccentPreset.auto;

  static final ValueNotifier<ThemeMode> themeModeNotifier = ValueNotifier(ThemeMode.system);
  static final ValueNotifier<bool> amoledNotifier = ValueNotifier(false);
  static final ValueNotifier<int> revisionNotifier = ValueNotifier(0);

  static RolePalette get current => _active;
  static AccentPreset get accentPreset => _preset;

  static void _bumpRevision() => revisionNotifier.value++;

  static void _recomputeActive() {
    _active = switch (_preset) {
      AccentPreset.auto => _rolePalette,
      AccentPreset.daymark => RolePalette.daymarkPreset,
      AccentPreset.ocean => RolePalette.student,
      AccentPreset.emerald => RolePalette.admin,
      AccentPreset.rose => RolePalette.superAdmin,
      AccentPreset.sunset => RolePalette.sunsetPreset,
    };
  }

  static Future<void> loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kThemeModeKey) ?? 'system';
    themeModeNotifier.value = saved == 'dark'
        ? ThemeMode.dark
        : saved == 'light'
            ? ThemeMode.light
            : ThemeMode.system;
    amoledNotifier.value = prefs.getBool(_kAmoledKey) ?? false;
    final savedPreset = prefs.getString(_kAccentKey) ?? 'auto';
    _preset = AccentPreset.values.firstWhere(
      (e) => e.name == savedPreset,
      orElse: () => AccentPreset.auto,
    );
    _recomputeActive();
    _bumpRevision();
  }

  static Future<void> setThemeMode(ThemeMode mode) async {
    themeModeNotifier.value = mode;
    final prefs = await SharedPreferences.getInstance();
    final raw = mode == ThemeMode.dark
        ? 'dark'
        : mode == ThemeMode.light
            ? 'light'
            : 'system';
    await prefs.setString(_kThemeModeKey, raw);
    _bumpRevision();
  }

  static Future<void> setAmoled(bool enabled) async {
    amoledNotifier.value = enabled;
    if (enabled && themeModeNotifier.value != ThemeMode.dark) {
      themeModeNotifier.value = ThemeMode.dark;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAmoledKey, enabled);
    if (enabled) await prefs.setString(_kThemeModeKey, 'dark');
    _bumpRevision();
  }

  static Future<void> setAccentPreset(AccentPreset preset) async {
    _preset = preset;
    _recomputeActive();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAccentKey, preset.name);
    _bumpRevision();
  }

  static bool isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;
  static bool isAmoled(BuildContext context) => isDark(context) && amoledNotifier.value;

  static Color cardBg(BuildContext context) {
    if (!isDark(context)) return surface;
    if (amoledNotifier.value) return const Color(0xFF0C0C10);
    if (_preset == AccentPreset.daymark || (_preset == AccentPreset.auto && _rolePalette.label == 'DAYMARK')) {
      return const Color(0xFF1A1434);
    }
    return switch (_active.kind) {
      UserRoleKind.superAdmin => const Color(0xFF1E121B),
      UserRoleKind.admin => const Color(0xFF0E211C),
      UserRoleKind.student => const Color(0xFF121C30),
    };
  }

  static Color sheetBg(BuildContext context) {
    if (!isDark(context)) return bg;
    if (amoledNotifier.value) return const Color(0xFF000000);
    if (_preset == AccentPreset.daymark || (_preset == AccentPreset.auto && _rolePalette.label == 'DAYMARK')) {
      return const Color(0xFF0E0921);
    }
    return switch (_active.kind) {
      UserRoleKind.superAdmin => const Color(0xFF110A0F),
      UserRoleKind.admin => const Color(0xFF071512),
      UserRoleKind.student => const Color(0xFF09101E),
    };
  }

  static Color cardBorder(BuildContext context) => isDark(context)
      ? (amoledNotifier.value ? const Color(0x22FFFFFF) : const Color(0x28FFFFFF))
      : border;

  static Color inkPrimary(BuildContext context) =>
      isDark(context) ? const Color(0xFFF1F5F9) : textPrimary;

  static Color inkMuted(BuildContext context) =>
      isDark(context) ? const Color(0xFF94A3B8) : textMuted;

  static void setRole({bool isSuperAdmin = false, bool isAdmin = false, String? assignedTheme}) {
    if (isSuperAdmin) {
      _rolePalette = RolePalette.superAdmin;
    } else if (isAdmin) {
      _rolePalette = RolePalette.admin;
    } else {
      _rolePalette = RolePalette.daymarkPreset;
    }
    if (assignedTheme != null) {
      final key = assignedTheme.trim().toLowerCase();
      _preset = AccentPreset.values.firstWhere(
        (e) => e.name == key,
        orElse: () => AccentPreset.auto,
      );
    } else {
      _preset = AccentPreset.auto;
    }
    _recomputeActive();
    _bumpRevision();
  }

  // Neutral readable ink constants (crisp contrast on every role theme)
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSolid = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFE2E8F0);
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textMuted = Color(0xFF64748B);

  // Dynamic role-identity getters (Student=Blue, Admin=Emerald, Super Admin=Violet+Gold)
  static Color get bg => _active.bg;
  static Color get bgTop => _active.bgTop;
  static Color get bgBottom => _active.bgBottom;
  static Color get midnight => _active.midnight;
  static Color get midnightEnd => _active.midnightEnd;
  static Color get accent => _active.accent;
  static Color get accentBright => _active.accentBright;
  static Color get accentSoft => _active.accentSoft;
  static Color get ringColor => _active.ringColor;
  static Color get navTint => _active.navTint;
  static LinearGradient get heroGradient => _active.heroGradient;
  static LinearGradient get cardGradientDark => _active.cardGradientDark;

  // Fixed semantic colors
  static const Color gold = Color(0xFFD99A26);
  static const Color goldSoft = Color(0x20F5B942);
  static const Color green = Color(0xFF059669);
  static const Color greenSoft = Color(0x1A059669);
  static const Color amber = Color(0xFFB45309);
  static const Color amberSoft = Color(0x1CD97706);
  static const Color red = Color(0xFFDC2626);
  static const Color redSoft = Color(0x18DC2626);

  static ThemeData get lightTheme {
    final p = _active;
    final scheme = ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: Brightness.light,
      surface: surfaceSolid,
      primary: p.accent,
      secondary: gold,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: p.textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        iconTheme: IconThemeData(color: p.textPrimary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFFAFBFE),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: p.accent, width: 1.7),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.midnight,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.textPrimary,
          side: BorderSide(color: p.border),
          backgroundColor: surfaceSolid,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: BorderSide(color: p.border),
        backgroundColor: surfaceSolid,
      ),
      navigationBarTheme: NavigationBarThemeData(
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 10.8,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected ? Colors.white : const Color(0xFFAAB4C8),
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 21,
            color: selected ? Colors.white : const Color(0xFFAAB4C8),
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.midnight,
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  static ThemeData get darkTheme {
    final p = _active;
    final amoled = amoledNotifier.value;
    final scaffoldBg = amoled
        ? const Color(0xFF000000)
        : (p.label == 'DAYMARK'
            ? const Color(0xFF0E0921)
            : switch (p.kind) {
                UserRoleKind.superAdmin => const Color(0xFF0E080C),
                UserRoleKind.admin => const Color(0xFF061310),
                UserRoleKind.student => const Color(0xFF080E1C),
              });
    final cardSurface = amoled
        ? const Color(0xFF0C0C10)
        : (p.label == 'DAYMARK'
            ? const Color(0xFF1A1434)
            : switch (p.kind) {
                UserRoleKind.superAdmin => const Color(0xFF1E121B),
                UserRoleKind.admin => const Color(0xFF0E211C),
                UserRoleKind.student => const Color(0xFF121C30),
              });
    final scheme = ColorScheme.fromSeed(
      seedColor: p.accentBright,
      brightness: Brightness.dark,
      surface: cardSurface,
      primary: p.accentBright,
      secondary: gold,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: Color(0xFFF1F5F9),
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        iconTheme: IconThemeData(color: Color(0xFFF1F5F9)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0x16FFFFFF),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: Color(0x28FFFFFF)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: Color(0x28FFFFFF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: p.accentBright, width: 1.7),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFF1F5F9),
          side: const BorderSide(color: Color(0x30FFFFFF)),
          backgroundColor: cardSurface,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: const BorderSide(color: Color(0x28FFFFFF)),
        backgroundColor: cardSurface,
      ),
      navigationBarTheme: NavigationBarThemeData(
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 10.8,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected ? Colors.white : const Color(0xFFAAB4C8),
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 21,
            color: selected ? Colors.white : const Color(0xFFAAB4C8),
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: cardSurface,
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
