import 'package:flutter/material.dart';

abstract final class AppColors {
  static const ember = Color(0xFFE85D2A);
  static const ink = Color(0xFF171412);
  static const paper = Color(0xFFF7F3EE);
  static const graphite = Color(0xFF292522);
  static const steel = Color(0xFF6D6A66);
}

abstract final class AppTheme {
  static ThemeData get light => _theme(
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.ember,
      brightness: Brightness.light,
      surface: AppColors.paper,
    ),
    scaffoldBackgroundColor: AppColors.paper,
  );

  static ThemeData get dark => _theme(
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.ember,
      brightness: Brightness.dark,
      surface: AppColors.ink,
    ),
    scaffoldBackgroundColor: AppColors.ink,
  );

  static ThemeData _theme({
    required ColorScheme colorScheme,
    required Color scaffoldBackgroundColor,
  }) {
    final isDark = colorScheme.brightness == Brightness.dark;
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBackgroundColor,
      fontFamily: 'Microsoft YaHei',
    );

    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: isDark ? Colors.white : AppColors.ink,
        displayColor: isDark ? Colors.white : AppColors.ink,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: base.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: isDark ? Colors.white : AppColors.ink,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: isDark ? AppColors.graphite : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        margin: EdgeInsets.zero,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(112, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(112, 48),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      dialogTheme: const DialogThemeData(
        actionsPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppColors.graphite : Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: isDark ? AppColors.graphite : Colors.white,
        indicatorColor: AppColors.ember.withValues(alpha: 0.18),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          return TextStyle(
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          );
        }),
      ),
    );
  }
}
