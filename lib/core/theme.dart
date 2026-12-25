import 'package:material_ui/material_ui.dart';

abstract final class Fonts {
  static const arabic = 'AmiriQuran';
  static const body = 'Inter';
}

abstract final class Palette {
  static const background = Color(0xFFF6F3EC);
  static const surface = Color(0xFFFFFFFF);
  static const text = Color(0xFF1F2A28);
  static const muted = Color(0xFF5F6965);
  static const primary = Color(0xFF1F5C4D);
  static const accent = Color(0xFFB08A3C);
  static const outline = Color(0xFFDDD7CA);

  static const darkBackground = Color(0xFF141A19);
  static const darkSurface = Color(0xFF1C2422);
  static const darkText = Color(0xFFECE8DF);
  static const darkMuted = Color(0xFFA3ABA7);
  static const darkPrimary = Color(0xFF7FB8A6);
  static const darkAccent = Color(0xFFD2B06A);
  static const darkOutline = Color(0xFF33403C);
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme(
    brightness: b,
    primary: dark ? Palette.darkPrimary : Palette.primary,
    onPrimary: dark ? Palette.darkBackground : Colors.white,
    secondary: dark ? Palette.darkAccent : Palette.accent,
    onSecondary: dark ? Palette.darkBackground : Colors.white,
    error: dark ? const Color(0xFFF2B8B5) : const Color(0xFFB3261E),
    onError: dark ? const Color(0xFF601410) : Colors.white,
    surface: dark ? Palette.darkSurface : Palette.surface,
    onSurface: dark ? Palette.darkText : Palette.text,
    onSurfaceVariant: dark ? Palette.darkMuted : Palette.muted,
    outline: dark ? Palette.darkOutline : Palette.outline,
    outlineVariant: dark ? Palette.darkOutline : Palette.outline,
    surfaceContainerLowest: dark ? Palette.darkBackground : Palette.background,
    surfaceContainerLow: dark ? Palette.darkSurface : Palette.surface,
    surfaceContainer: dark ? Palette.darkSurface : Palette.surface,
    surfaceContainerHigh: dark ? const Color(0xFF243030) : const Color(0xFFFBF9F4),
    surfaceContainerHighest: dark ? const Color(0xFF2A3634) : const Color(0xFFEFEBE1),
  );
  final text = dark ? Palette.darkText : Palette.text;
  final muted = dark ? Palette.darkMuted : Palette.muted;
  TextStyle style(double size, [FontWeight w = FontWeight.w400, Color? c]) =>
      TextStyle(fontFamily: Fonts.body, fontSize: size, fontWeight: w, height: 1.5, color: c ?? text);

  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    fontFamily: Fonts.body,
    scaffoldBackgroundColor: dark ? Palette.darkBackground : Palette.background,
    dividerColor: scheme.outline,
    textTheme: TextTheme(
      headlineSmall: style(24, FontWeight.w700),
      titleLarge: style(20, FontWeight.w600),
      titleMedium: style(16, FontWeight.w600),
      titleSmall: style(14, FontWeight.w600),
      bodyLarge: style(16),
      bodyMedium: style(15),
      bodySmall: style(13, FontWeight.w400, muted),
      labelLarge: style(14, FontWeight.w600),
      labelMedium: style(12, FontWeight.w600),
      labelSmall: style(11, FontWeight.w600, muted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? Palette.darkBackground : Palette.background,
      foregroundColor: text,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: style(20, FontWeight.w600),
    ),
    chipTheme: ChipThemeData(
      side: BorderSide(color: scheme.outline),
      labelStyle: style(13, FontWeight.w600),
      selectedColor: scheme.primary.withValues(alpha: 0.14),
      checkmarkColor: scheme.primary,
      shape: const StadiumBorder(),
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: scheme.outline),
      ),
    ),
  );
}
