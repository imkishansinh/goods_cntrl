import 'package:flutter/material.dart';

/// GoodsCntrl Material 3 Expressive design system (Cobalt & Amber).
abstract final class AppTheme {
  // Core M3 Expressive Tonal Palette
  static const primaryCobalt = Color(0xFF005AC1);
  static const primaryContainerBlue = Color(0xFFD8E2FF);
  static const secondarySlate = Color(0xFF4A5D7A);
  static const secondaryContainerSlate = Color(0xFFDCE2F9);
  static const tertiaryAmber = Color(0xFFD96B00);
  static const tertiaryContainerAmber = Color(0xFFFFE0B2);

  static const lightSurface = Color(0xFFF9F9FC);
  static const lightSurfaceContainer = Color(0xFFEDEEF4);
  static const lightSurfaceContainerHigh = Color(0xFFE2E5EE);
  static const lightOnSurface = Color(0xFF14171F);
  static const lightOnSurfaceVariant = Color(0xFF525866);
  static const lightOutlineVariant = Color(0xFFD5DAE4);

  static ThemeData get light {
    final base = ColorScheme.fromSeed(
      seedColor: primaryCobalt,
      brightness: Brightness.light,
    );

    final colorScheme = base.copyWith(
      primary: primaryCobalt,
      onPrimary: Colors.white,
      primaryContainer: primaryContainerBlue,
      onPrimaryContainer: const Color(0xFF001A41),
      secondary: secondarySlate,
      onSecondary: Colors.white,
      secondaryContainer: secondaryContainerSlate,
      onSecondaryContainer: const Color(0xFF182436),
      tertiary: tertiaryAmber,
      onTertiary: Colors.white,
      tertiaryContainer: tertiaryContainerAmber,
      onTertiaryContainer: const Color(0xFF3E1C00),
      surface: lightSurface,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF3F4F8),
      surfaceContainer: lightSurfaceContainer,
      surfaceContainerHigh: lightSurfaceContainerHigh,
      surfaceContainerHighest: const Color(0xFFD8DCE6),
      onSurface: lightOnSurface,
      onSurfaceVariant: lightOnSurfaceVariant,
      outlineVariant: lightOutlineVariant,
    );

    return _buildTheme(colorScheme);
  }

  static ThemeData get dark {
    final base = ColorScheme.fromSeed(
      seedColor: primaryCobalt,
      brightness: Brightness.dark,
    );

    final colorScheme = base.copyWith(
      primary: const Color(0xFFA8C7FA),
      onPrimary: const Color(0xFF002F6C),
      primaryContainer: const Color(0xFF004596),
      onPrimaryContainer: primaryContainerBlue,
      secondary: const Color(0xFFB3C5E5),
      onSecondary: const Color(0xFF1D2F49),
      secondaryContainer: const Color(0xFF344662),
      onSecondaryContainer: secondaryContainerSlate,
      tertiary: const Color(0xFFFFB870),
      onTertiary: const Color(0xFF4C2300),
      tertiaryContainer: const Color(0xFF6D3500),
      onTertiaryContainer: tertiaryContainerAmber,
      surface: const Color(0xFF111318),
      surfaceContainerLowest: const Color(0xFF181B22),
      surfaceContainerLow: const Color(0xFF1B1F27),
      surfaceContainer: const Color(0xFF212530),
      surfaceContainerHigh: const Color(0xFF2B303D),
      surfaceContainerHighest: const Color(0xFF353B4A),
      onSurface: const Color(0xFFF1F3F9),
      onSurfaceVariant: const Color(0xFFA6AEBF),
      outlineVariant: const Color(0xFF313746),
    );

    return _buildTheme(colorScheme);
  }

  static ThemeData _buildTheme(ColorScheme colorScheme) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colorScheme.surface,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        titleTextStyle: TextStyle(
          color: colorScheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
        color: colorScheme.surfaceContainerLowest,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceContainerLowest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: const StadiumBorder(),
          side: BorderSide(color: colorScheme.outlineVariant),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        elevation: 2,
        shape: const StadiumBorder(),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colorScheme.surfaceContainerLowest,
        indicatorColor: colorScheme.primaryContainer,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
          );
        }),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        selectedColor: colorScheme.primaryContainer,
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        thickness: 1,
      ),
    );
  }
}
