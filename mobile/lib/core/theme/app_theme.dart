import 'package:flutter/material.dart';

import 'package:mobile/core/theme/colors.dart';

class AppTheme {
  AppTheme._();

  static const _font = 'Poppins';

  static OutlineInputBorder _outline(Color c, [double w = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(seedColor: SepsisColors.teal).copyWith(
      primary: SepsisColors.teal,
      onPrimary: Colors.white,
      secondary: SepsisColors.accent,
      surface: SepsisColors.surface,
      onSurface: SepsisColors.navy,
      error: SepsisColors.high,
      outline: SepsisColors.border,
    );

    final base = ThemeData(
      useMaterial3: true,
      fontFamily: _font,
      colorScheme: scheme,
    );

    final applied = base.textTheme.apply(
      bodyColor: SepsisColors.navy,
      displayColor: SepsisColors.navy,
    );
    final textTheme = applied.copyWith(
      headlineSmall:
          applied.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
      titleLarge: applied.titleLarge?.copyWith(fontWeight: FontWeight.w600),
      titleMedium: applied.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    );

    final shape14 =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    const label = TextStyle(
      fontFamily: _font,
      fontSize: 14,
      fontWeight: FontWeight.w600,
    );

    return base.copyWith(
      scaffoldBackgroundColor: SepsisColors.canvas,
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: SepsisColors.canvas,
        surfaceTintColor: Colors.transparent,
        foregroundColor: SepsisColors.navy,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: _font,
          color: SepsisColors.navy,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        color: SepsisColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: SepsisColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        labelStyle: const TextStyle(color: SepsisColors.muted, fontSize: 14),
        floatingLabelStyle: const TextStyle(color: SepsisColors.teal),
        hintStyle: const TextStyle(color: SepsisColors.muted),
        border: _outline(SepsisColors.border),
        enabledBorder: _outline(SepsisColors.border),
        focusedBorder: _outline(SepsisColors.teal, 1.6),
        errorBorder: _outline(SepsisColors.high),
        focusedErrorBorder: _outline(SepsisColors.high, 1.6),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: SepsisColors.teal,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 52),
          shape: shape14,
          textStyle: label,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: SepsisColors.teal,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(64, 52),
          shape: shape14,
          textStyle: label,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: SepsisColors.navy,
          minimumSize: const Size(64, 52),
          side: const BorderSide(color: SepsisColors.border),
          shape: shape14,
          textStyle: label,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: SepsisColors.teal,
          textStyle: label,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: SepsisColors.teal,
        foregroundColor: Colors.white,
        elevation: 2,
        extendedTextStyle: label,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: SepsisColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: SepsisColors.blueLight,
        height: 66,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final on = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: _font,
            fontSize: 11,
            fontWeight: on ? FontWeight.w600 : FontWeight.w500,
            color: on ? SepsisColors.teal : SepsisColors.muted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? SepsisColors.teal
                  : SepsisColors.muted,
            )),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: SepsisColors.navy,
        contentTextStyle: const TextStyle(fontFamily: _font, color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: SepsisColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: textTheme.titleLarge,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: SepsisColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: SepsisColors.teal,
        linearTrackColor: SepsisColors.blueLight,
      ),
      dividerTheme: const DividerThemeData(
        color: SepsisColors.border,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
