import 'package:flutter/material.dart';

/// Emerald Aurora palette — calm, modern luxury aesthetic with deep forest-obsidian
/// headers, luminous teal-emerald accents, warm champagne-gold highlights, and crisp alabaster cards.
class AppTheme {
  static const Color bg = Color(0xFFF3F7F6);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSolid = Color(0xFFFFFFFF);
  static const Color midnight = Color(0xFF062422);
  static const Color midnightEnd = Color(0xFF0D7E76);
  static const Color border = Color(0xFFDCE6E3);
  static const Color textPrimary = Color(0xFF0B1F1D);
  static const Color textSecondary = Color(0xFF3E5653);
  static const Color textMuted = Color(0xFF5F7874);
  static const Color accent = Color(0xFF0D7E76);
  static const Color accentBright = Color(0xFF14B8A6);
  static const Color accentSoft = Color(0x1A0D7E76);
  static const Color gold = Color(0xFFD99A26);
  static const Color goldSoft = Color(0x20F5B942);
  static const Color green = Color(0xFF059669);
  static const Color greenSoft = Color(0x1A059669);
  static const Color amber = Color(0xFFB45309);
  static const Color amberSoft = Color(0x1CD97706);
  static const Color red = Color(0xFFDC2626);
  static const Color redSoft = Color(0x18DC2626);

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF052320), Color(0xFF0A4B46), Color(0xFF0D7E76), Color(0xFF0F766E)],
  );

  static const LinearGradient cardGradientDark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF041C1A), Color(0xFF083A36), Color(0xFF0D6E66), Color(0xFF062623)],
  );

  static const LinearGradient navGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xEC062422), Color(0xEC0B3632)],
  );

  static ThemeData get lightTheme {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.light,
      surface: surfaceSolid,
      primary: accent,
      secondary: gold,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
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
          color: textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        iconTheme: IconThemeData(color: textPrimary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF6FAF9),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: accent, width: 1.7),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: midnight,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: const BorderSide(color: border),
          backgroundColor: surfaceSolid,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: const BorderSide(color: border),
        backgroundColor: surfaceSolid,
      ),
      navigationBarTheme: NavigationBarThemeData(
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 10.8,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected ? Colors.white : const Color(0xFF9AC2BD),
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 21,
            color: selected ? Colors.white : const Color(0xFF9AC2BD),
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: midnight,
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
