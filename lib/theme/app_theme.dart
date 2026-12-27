import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_layout.dart';
import 'app_palette.dart';

/// The app's light or dark theme, coloured with the user's [accent]. The
/// dark one wears [palette], one of [appThemes] (classic by default).
///
/// Both share the same structure; only the palette differs. Ink ripples
/// stay transparent: tappable cards give feedback by shrinking instead
/// (see `Pressable`), and rows (`ListTile`, `InkWell`) by darkening under
/// the finger, with no ripple.
ThemeData buildAppTheme(Brightness brightness, Color accent, {AppPalette? palette}) {
  final isLight = brightness == Brightness.light;
  final dark = palette ?? appThemes[classicTheme]!;
  final background = isLight ? const Color(0xFFD8D8DC) : dark.background;
  final surface = isLight ? const Color(0xFFE2E2E6) : dark.surface;

  OutlineInputBorder inputBorder([BorderSide side = BorderSide.none]) =>
      OutlineInputBorder(borderRadius: AppRadius.mdAll, borderSide: side);

  return ThemeData(
    brightness: brightness,
    extensions: [
      isLight
          ? const AppColors.light()
          : const AppColors.dark().copyWith(textSecondary: dark.textSecondary, textTertiary: dark.textTertiary),
    ],
    visualDensity: VisualDensity.compact,
    splashColor: Colors.transparent,
    highlightColor: isLight ? const Color(0x12000000) : const Color(0x16FFFFFF),
    scaffoldBackgroundColor: background,
    colorScheme: isLight
        ? ColorScheme.light(
            primary: accent,
            // Every accent is saturated enough to carry white, in both themes.
            onPrimary: Colors.white,
            surface: surface,
            surfaceContainerHighest: const Color(0xFFD0D0D4),
            outline: const Color(0xFFB8B8BC),
            onSurface: const Color(0xFF1A1A2E),
            onSurfaceVariant: Colors.black54,
          )
        : ColorScheme.dark(
            primary: accent,
            onPrimary: Colors.white,
            surface: surface,
            surfaceContainerLow: surface,
            surfaceContainerHighest: dark.raised,
            outlineVariant: dark.line,
            outline: dark.strongLine,
            onSurface: dark.text,
            onSurfaceVariant: dark.textSecondary,
          ),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      foregroundColor: isLight ? const Color(0xFF1A1A2E) : null,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: isLight ? const Color(0xFFEFEFF1) : surface,
      height: 64,
      indicatorColor: Colors.transparent,
      overlayColor: WidgetStateProperty.all(Colors.transparent),
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? accent : Colors.grey,
          )),
      labelTextStyle: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected)
          ? TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w600)
          : const TextStyle(color: Colors.grey, fontSize: 11)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: accent,
      unselectedLabelColor: Colors.grey,
      indicatorColor: accent,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: isLight ? const Color(0xFFE5E7F2) : dark.raised,
      labelStyle: TextStyle(fontSize: 11, color: isLight ? const Color(0xFF1A1A2E) : null),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.pillAll),
      side: isLight ? const BorderSide(color: Color(0xFFD0D2E4)) : null,
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
      margin: EdgeInsets.zero,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isLight ? const Color(0xFFE8EAF4) : dark.raised,
      border: inputBorder(),
      enabledBorder: inputBorder(),
      focusedBorder: inputBorder(BorderSide(color: accent, width: 1)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      hintStyle: const TextStyle(color: Colors.grey),
    ),
    listTileTheme: ListTileThemeData(
      tileColor: surface,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.smAll),
    ),
    dividerTheme: DividerThemeData(
      color: isLight ? const Color(0xFFD0D2E4) : dark.raised,
      thickness: 1,
      space: 0,
    ),
    dialogTheme: isLight
        ? const DialogThemeData(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
          )
        : null,
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
      // A message wears the text's colour, the opposite of the page's.
      actionTextColor: _readableOn(isLight ? const Color(0xFF1A1A2E) : dark.text, accent),
    ),
    // One transition everywhere: Android follows the predictive back
    // gesture, iOS keeps its native swipe-back slide.
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
    }),
    fontFamily: 'Roboto',
  );
}

/// [color], moved towards black or white just enough to be read on
/// [background] (WCAG AA for text).
Color _readableOn(Color background, Color color) {
  const minContrast = 4.5;
  final backgroundLuminance = background.computeLuminance();
  final target = backgroundLuminance > 0.5 ? Colors.black : Colors.white;
  for (var step = 0; step < 20; step++) {
    final candidate = Color.lerp(color, target, step / 20)!;
    final luminance = candidate.computeLuminance();
    final lighter = math.max(luminance, backgroundLuminance);
    final darker = math.min(luminance, backgroundLuminance);
    if ((lighter + 0.05) / (darker + 0.05) >= minContrast) return candidate;
  }
  return target;
}
