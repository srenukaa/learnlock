import 'package:flutter/material.dart';

import 'app_colors.dart';

/// LearnLock theme — soft yellow canvas, frosted-glass cards, pill buttons.
/// Light = pale yellow bg, Dark = near-black with same accent pop.
abstract final class AppTheme {
  static ThemeData get light => _theme(Brightness.light);
  static ThemeData get dark => _theme(Brightness.dark);

  static ThemeData _theme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final ink = isDark ? AppColors.inkDark : AppColors.ink;
    final inkSoft = isDark ? AppColors.inkSoftDark : AppColors.inkSoft;
    final muted = isDark ? AppColors.mutedDark : AppColors.muted;
    final surface = isDark ? AppColors.paperDark : AppColors.paper;
    final canvas = isDark ? AppColors.canvasDark : AppColors.canvas;
    final line = isDark ? AppColors.lineDark : AppColors.line;
    final lineStrong = isDark ? AppColors.lineStrongDark : AppColors.lineStrong;

    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.accent,
      brightness: brightness,
    ).copyWith(
      primary: isDark ? AppColors.accent : AppColors.ink,
      onPrimary: isDark ? AppColors.ink : Colors.white,
      secondary: AppColors.accent,
      onSecondary: AppColors.ink,
      tertiary: AppColors.violet,
      onTertiary: Colors.white,
      surface: surface,
      onSurface: ink,
      surfaceContainerHighest: isDark ? AppColors.paperMutedDark : AppColors.paperMuted,
      onSurfaceVariant: muted,
      outline: lineStrong,
      outlineVariant: line,
      error: isDark ? AppColors.dangerDark : AppColors.danger,
      onError: Colors.white,
      scrim: Colors.black54,
    );

    // Pill / stadium button radius
    const buttonRadius = 999.0;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      splashFactory: InkSparkle.splashFactory,
      textTheme: _textTheme(ink, inkSoft, muted),
      iconTheme: IconThemeData(color: ink, size: 22),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        titleTextStyle: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w800,
          color: ink,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: line, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(scheme.primary),
          foregroundColor: WidgetStatePropertyAll(scheme.onPrimary),
          overlayColor: WidgetStatePropertyAll(scheme.onPrimary.withValues(alpha: 0.08)),
          minimumSize: const WidgetStatePropertyAll(Size(0, 56)),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 28, vertical: 16)),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(buttonRadius))),
          side: const WidgetStatePropertyAll(BorderSide.none),
          elevation: const WidgetStatePropertyAll(0),
          textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 0.2)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(surface),
          foregroundColor: WidgetStatePropertyAll(ink),
          minimumSize: const WidgetStatePropertyAll(Size(0, 56)),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 22, vertical: 14)),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(buttonRadius))),
          side: WidgetStatePropertyAll(BorderSide(color: lineStrong, width: 1.2)),
          textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 0.2)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(ink),
          overlayColor: WidgetStatePropertyAll(ink.withValues(alpha: 0.06)),
          textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: const WidgetStatePropertyAll(AppColors.accent),
          foregroundColor: const WidgetStatePropertyAll(AppColors.ink),
          minimumSize: const WidgetStatePropertyAll(Size(0, 56)),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(buttonRadius))),
          side: const WidgetStatePropertyAll(BorderSide.none),
          textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        labelStyle: TextStyle(color: ink, fontWeight: FontWeight.w700, fontSize: 13),
        side: BorderSide(color: lineStrong, width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        hintStyle: TextStyle(color: muted, fontWeight: FontWeight.w500),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: lineStrong, width: 1)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: lineStrong, width: 1)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: ink, width: 1.4)),
        prefixIconColor: muted,
        suffixIconColor: muted,
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        showDragHandle: true,
        dragHandleColor: lineStrong,
        dragHandleSize: const Size(40, 4),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: TextStyle(color: isDark ? AppColors.canvasDark : Colors.white, fontWeight: FontWeight.w600, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 8,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: AppColors.accent,
        linearTrackColor: line,
        circularTrackColor: line,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: ink,
        textColor: ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.accent,
        inactiveTrackColor: line,
        thumbColor: AppColors.accent,
        overlayColor: AppColors.accent.withValues(alpha: 0.12),
        trackHeight: 6,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? AppColors.accent : surface),
          foregroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? AppColors.ink : ink),
          side: WidgetStatePropertyAll(BorderSide(color: lineStrong, width: 1)),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(999))),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.accent : Colors.white),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.ink : lineStrong),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    );
  }

  // Display = editorial, tight, heavy. Body = clean sans.
  static TextTheme _textTheme(Color ink, Color inkSoft, Color muted) => TextTheme(
        displayLarge: TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: ink, height: 0.95, letterSpacing: -1.2),
        displaySmall: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: ink, height: 1.0, letterSpacing: -0.9),
        headlineLarge: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: ink, height: 1.1, letterSpacing: -0.6),
        headlineMedium: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: ink, height: 1.15, letterSpacing: -0.5),
        headlineSmall: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: ink, height: 1.2, letterSpacing: -0.3),
        titleLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink, height: 1.25, letterSpacing: -0.2),
        titleMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ink, height: 1.3, letterSpacing: -0.1),
        titleSmall: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: inkSoft, letterSpacing: 0.4),
        bodyLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: inkSoft, height: 1.5),
        bodyMedium: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: inkSoft, height: 1.55),
        bodySmall: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: muted, height: 1.5),
        labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: ink, letterSpacing: 0.2),
        labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: muted, letterSpacing: 0.6),
        labelSmall: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: muted, letterSpacing: 0.8),
      );
}
