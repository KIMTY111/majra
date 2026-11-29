import 'package:flutter/material.dart';

/// Majra art direction: "midnight desert". Deep ink background, warm paper
/// text, amber + oasis-teal accents. Arabic-first typography: Changa for
/// display, IBM Plex Sans Arabic for body.
class Mj {
  static const bg = Color(0xFF0C0E14);
  static const surface = Color(0xFF141824);
  static const card = Color(0xFF1A2030);
  static const cardSoft = Color(0xFF222A3D);
  static const ink = Color(0xFFF5F1E8);
  static const sub = Color(0xFF9BA4B5);
  static const faint = Color(0xFF5D6678);
  static const amber = Color(0xFFE8A33D);
  static const teal = Color(0xFF34BFA6);
  static const rose = Color(0xFFE85D75);
  static const line = Color(0xFF262E42);

  static const display = 'Changa';
  static const body = 'PlexAr';

  static ThemeData theme() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(
        surface: surface,
        primary: amber,
        secondary: teal,
        onSurface: ink,
        onPrimary: Color(0xFF1A1206),
        surfaceContainerHighest: cardSoft,
      ),
      textTheme: base.textTheme.apply(fontFamily: body, bodyColor: ink, displayColor: ink),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg, elevation: 0, centerTitle: false,
        titleTextStyle: TextStyle(fontFamily: display, fontWeight: FontWeight.w800, fontSize: 26, color: ink),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: amber.withValues(alpha: 0.16),
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontFamily: body, fontSize: 11, fontWeight: FontWeight.w500)),
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? amber : sub)),
      ),
      dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 1),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: cardSoft,
        contentTextStyle: const TextStyle(fontFamily: body, color: ink),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        behavior: SnackBarBehavior.floating,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: card,
        hintStyle: const TextStyle(color: faint, fontFamily: body),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      ),
    );
  }

  static TextStyle h({double size = 18, Color color = ink, int weight = 700}) => TextStyle(
    fontFamily: display, fontSize: size, color: color,
    fontWeight: FontWeight.values.firstWhere((w) => w.index == weight - 1,
        orElse: () => FontWeight.w700),
    height: 1.3,
  );
}
