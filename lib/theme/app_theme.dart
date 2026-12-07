import 'package:flutter/material.dart';

class AppTheme {
  static const Color accent = Color(0xFF1DB954);
  static const Color accentLight = Color(0xFF1ED760);
  static const Color accentDark = Color(0xFF169C46);
  static const Color accentGlow = Color(0x661DB954);
  static const Color accentText = Color(0xFF000000);

  static const Color secondary = Color(0xFF00BCD4);
  static const Color secondaryGlow = Color(0x4D00BCD4);

  static const Color success = Color(0xFF4CAF50);
  static const Color warning = Color(0xFFFFA000);
  static const Color error = Color(0xFFF44336);

  static const Color bg0 = Color(0xFF0D0D0D);
  static const Color bg1 = Color(0xFF121212);
  static const Color bg2 = Color(0xFF1A1A1A);
  static const Color bg3 = Color(0xFF222222);
  static const Color bg4 = Color(0xFF2A2A2A);

  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFB3B3B3);
  static const Color textMuted = Color(0xFF808080);
  static const Color textDim = Color(0xFF555555);

  static const Color shadowDark = Color(0xB8000000);
  static const Color shadowLight = Color(0x0EFFFFFF);
  static const Color borderNeu = Color(0x09FFFFFF);

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bg0,
      primaryColor: accent,
      colorScheme: const ColorScheme.dark(
        primary: accent,
        onPrimary: accentText,
        secondary: secondary,
        onSecondary: accentText,
        error: error,
        onError: textPrimary,
        surface: bg0,
        surfaceContainerLow: bg1,
        surfaceContainer: bg2,
        surfaceContainerHigh: bg3,
        surfaceContainerHighest: bg4,
        onSurface: textPrimary,
        outline: bg4,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg0,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.bold,
          letterSpacing: -0.5,
        ),
      ),
      tabBarTheme: const TabBarThemeData(
        dividerColor: Colors.transparent, // Полностью убирает полоску под табами!
        indicatorColor: accent,
        indicatorSize: TabBarIndicatorSize.label,
        labelColor: accentLight,
        unselectedLabelColor: textSecondary,
        labelStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        unselectedLabelStyle: TextStyle(fontWeight: FontWeight.normal, fontSize: 14),
      ),
      cardTheme: CardThemeData(
        color: bg2,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: accentText,
          elevation: 0,
          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }
}
