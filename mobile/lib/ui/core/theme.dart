import 'package:flutter/material.dart';

enum UserRoleKind { student, admin, superAdmin }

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

  /// Normal User / Student — Sapphire Breeze (cool blue & crisp pearl)
  static const RolePalette student = RolePalette(
    kind: UserRoleKind.student,
    label: 'STUDENT',
    bg: Color(0xFFF2F6FC),
    bgTop: Color(0xFFE6EFFB),
    bgBottom: Color(0xFFF2F6FC),
    surface: Color(0xFFFFFFFF),
    midnight: Color(0xFF0C1A36),
    midnightEnd: Color(0xFF1D4ED8),
    border: Color(0xFFDBE5F3),
    textPrimary: Color(0xFF0B162E),
    textSecondary: Color(0xFF3E506E),
    textMuted: Color(0xFF64748B),
    accent: Color(0xFF2563EB),
    accentBright: Color(0xFF60A5FA),
    accentSoft: Color(0x182563EB),
    ringColor: Color(0xFF93C5FD),
    navTint: Color(0xEE0C1A36),
    heroGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF0B1933), Color(0xFF17367A), Color(0xFF2563EB)],
    ),
    cardGradientDark: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF081226), Color(0xFF122C63), Color(0xFF1D4ED8), Color(0xFF0B1933)],
    ),
  );

  /// Admin (Share Timetable Only) — Emerald Aurora (deep forest & teal)
  static const RolePalette admin = RolePalette(
    kind: UserRoleKind.admin,
    label: 'ADMIN',
    bg: Color(0xFFF2F7F6),
    bgTop: Color(0xFFE4F2EE),
    bgBottom: Color(0xFFF0F6F5),
    surface: Color(0xFFFFFFFF),
    midnight: Color(0xFF062422),
    midnightEnd: Color(0xFF0D7E76),
    border: Color(0xFFD9E6E2),
    textPrimary: Color(0xFF0B1F1D),
    textSecondary: Color(0xFF3E5653),
    textMuted: Color(0xFF5F7874),
    accent: Color(0xFF0D7E76),
    accentBright: Color(0xFF2DD4BF),
    accentSoft: Color(0x1A0D7E76),
    ringColor: Color(0xFF5EEAD4),
    navTint: Color(0xEE062422),
    heroGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF052320), Color(0xFF0A4B46), Color(0xFF0D7E76)],
    ),
    cardGradientDark: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF041C1A), Color(0xFF083A36), Color(0xFF0D6E66), Color(0xFF062623)],
    ),
  );

  /// Super Admin — Imperial Obsidian & Champagne Gold (deep royal violet & gold)
  static const RolePalette superAdmin = RolePalette(
    kind: UserRoleKind.superAdmin,
    label: 'SUPER ADMIN',
    bg: Color(0xFFF6F4FB),
    bgTop: Color(0xFFECE6F8),
    bgBottom: Color(0xFFF5F2FA),
    surface: Color(0xFFFFFFFF),
    midnight: Color(0xFF160B2B),
    midnightEnd: Color(0xFF5B21B6),
    border: Color(0xFFE2DAF0),
    textPrimary: Color(0xFF190F2E),
    textSecondary: Color(0xFF4C3E66),
    textMuted: Color(0xFF6B5D85),
    accent: Color(0xFF6D28D9),
    accentBright: Color(0xFFA78BFA),
    accentSoft: Color(0x186D28D9),
    ringColor: Color(0xFFF5C76B),
    navTint: Color(0xEE160B2B),
    heroGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF120824), Color(0xFF32146E), Color(0xFF6D28D9)],
    ),
    cardGradientDark: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF0E061D), Color(0xFF281058), Color(0xFF5B21B6), Color(0xFF1A0B33)],
    ),
  );
}

/// Role-aware application theme. Call [AppTheme.setRole] whenever the signed-in user changes.
class AppTheme {
  static RolePalette _active = RolePalette.student;

  static RolePalette get current => _active;

  static void setRole({bool isSuperAdmin = false, bool isAdmin = false}) {
    if (isSuperAdmin) {
      _active = RolePalette.superAdmin;
    } else if (isAdmin) {
      _active = RolePalette.admin;
    } else {
      _active = RolePalette.student;
    }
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
}
