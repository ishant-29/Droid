import 'package:flutter/material.dart';
import 'app_palette.dart';

class AppTheme {
  static ThemeData _build(AppPalette p, Brightness b) {
    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: ColorScheme(
        brightness: b,
        primary: p.azure,
        onPrimary: p.textOnAccent,
        secondary: p.cyan,
        onSecondary: p.textOnAccent,
        surface: p.canvasRaised,
        onSurface: p.textStrong,
        error: p.error,
        onError: Colors.white,
      ),
      scaffoldBackgroundColor: p.canvas,
      extensions: [p],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: p.textStrong,
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: p.textStrong),
      ),
      cardTheme: CardThemeData(
        color: p.glassBg,
        elevation: 0,
        margin: const EdgeInsets.all(8),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(20)),
          side: BorderSide(color: p.glassStroke, width: 1),
        ),
        shadowColor: p.cardShadow,
      ),
      dividerTheme: DividerThemeData(color: p.divider, thickness: 1, space: 24),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.azure,
          foregroundColor: p.textOnAccent,
          minimumSize: const Size(88, 48),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.textStrong,
          side: BorderSide(color: p.glassStroke, width: 1),
          minimumSize: const Size(88, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.glassBg,
        labelStyle: TextStyle(color: p.textMuted),
        hintStyle: TextStyle(color: p.textFaint),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.glassStroke),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.glassStroke),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.azure, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          color: p.textStrong,
          fontWeight: FontWeight.bold,
          fontSize: 24,
          letterSpacing: -0.5,
        ),
        titleLarge: TextStyle(
          color: p.textStrong,
          fontWeight: FontWeight.w700,
          fontSize: 18,
        ),
        titleMedium: TextStyle(
          color: p.textStrong,
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
        bodyLarge: TextStyle(color: p.textStrong, fontSize: 16),
        bodyMedium: TextStyle(color: p.textBody, fontSize: 14),
        bodySmall: TextStyle(color: p.textMuted, fontSize: 12),
      ),
    );
  }

  static ThemeData get darkTheme => _build(AppPalette.dark, Brightness.dark);
  static ThemeData get lightTheme => _build(AppPalette.light, Brightness.light);
}
