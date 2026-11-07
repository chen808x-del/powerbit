import 'package:flutter/material.dart';

/// Plate-coded colors borrowed from calibrated powerlifting discs.
abstract final class AppColors {
  static const chalk = Color(0xFFE9EAE4);
  static const carbon = Color(0xFF121719);
  static const plateBlue = Color(0xFF2C62FF);
  static const collarRed = Color(0xFFD9483B);
  static const loadingYellow = Color(0xFFF2C94C);
  static const plateGreen = Color(0xFF2F7D5B);

  static const surface = Color(0xFFF9FAF6);
  static const surfaceMuted = Color(0xFFDDE0D9);
  static const steel = Color(0xFF626B6D);
  static const darkSurface = Color(0xFF1A2225);
  static const darkSurfaceMuted = Color(0xFF2A3437);

  // Compatibility aliases for existing feature code.
  static const ember = plateBlue;
  static const ink = carbon;
  static const paper = chalk;
  static const graphite = darkSurface;
}

abstract final class AppType {
  static const dataSmall = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontWeight: FontWeight.w600,
    fontSize: 13,
    letterSpacing: 0.2,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const data = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontWeight: FontWeight.w600,
    fontSize: 16,
    height: 1.1,
    letterSpacing: 0.1,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const dataLarge = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontWeight: FontWeight.w700,
    fontSize: 30,
    height: 0.95,
    letterSpacing: -0.4,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const dataHero = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontWeight: FontWeight.w700,
    fontSize: 46,
    height: 0.9,
    letterSpacing: -1,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

abstract final class AppMotion {
  static const quick = Duration(milliseconds: 160);
  static const standard = Duration(milliseconds: 320);
  static const deliberate = Duration(milliseconds: 420);

  static Duration respectingReducedMotion(
    BuildContext context,
    Duration duration,
  ) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
  }
}

abstract final class AppTheme {
  static ThemeData get light => _theme(brightness: Brightness.light);

  static ThemeData get dark => _theme(brightness: Brightness.dark);

  static ThemeData _theme({required Brightness brightness}) {
    final isDark = brightness == Brightness.dark;
    final background = isDark ? AppColors.carbon : AppColors.chalk;
    final surface = isDark ? AppColors.darkSurface : AppColors.surface;
    final surfaceMuted = isDark
        ? AppColors.darkSurfaceMuted
        : AppColors.surfaceMuted;
    final text = isDark ? const Color(0xFFF3F4EE) : AppColors.carbon;
    final secondaryText = isDark ? const Color(0xFFB8C0BE) : AppColors.steel;

    final scheme = ColorScheme(
      brightness: brightness,
      primary: AppColors.plateBlue,
      onPrimary: Colors.white,
      secondary: AppColors.loadingYellow,
      onSecondary: AppColors.carbon,
      error: AppColors.collarRed,
      onError: Colors.white,
      surface: surface,
      onSurface: text,
      surfaceContainerHighest: surfaceMuted,
      onSurfaceVariant: secondaryText,
      outline: isDark ? const Color(0xFF465155) : const Color(0xFFB8BDB5),
      outlineVariant: isDark
          ? const Color(0xFF303A3D)
          : const Color(0xFFD1D5CD),
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: isDark ? AppColors.chalk : AppColors.carbon,
      onInverseSurface: isDark ? AppColors.carbon : AppColors.chalk,
      inversePrimary: AppColors.plateBlue,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      fontFamily: 'NotoSansSC',
      fontFamilyFallback: const ['Microsoft YaHei', 'sans-serif'],
    );
    final textTheme = base.textTheme
        .apply(bodyColor: text, displayColor: text)
        .copyWith(
          displayLarge: AppType.dataHero.copyWith(color: text),
          displayMedium: AppType.dataHero.copyWith(color: text, fontSize: 38),
          headlineLarge: base.textTheme.headlineLarge?.copyWith(
            fontWeight: FontWeight.w900,
            letterSpacing: -1.2,
            height: 1.05,
            color: text,
          ),
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w900,
            letterSpacing: -0.7,
            color: text,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: text,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: text,
          ),
          bodyLarge: base.textTheme.bodyLarge?.copyWith(
            height: 1.5,
            color: text,
          ),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(
            height: 1.5,
            color: text,
          ),
          labelLarge: base.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: text),
        titleTextStyle: textTheme.titleLarge?.copyWith(fontSize: 22),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: isDark ? const Color(0xFF303A3D) : const Color(0xFFD6D9D1),
          ),
        ),
        margin: EdgeInsets.zero,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(112, 54),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          backgroundColor: AppColors.plateBlue,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(112, 52),
          foregroundColor: text,
          side: BorderSide(color: scheme.outline),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(112, 54),
          foregroundColor: AppColors.plateBlue,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceMuted,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        labelStyle: TextStyle(
          color: text,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
      dialogTheme: const DialogThemeData(
        actionsPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        labelStyle: TextStyle(color: secondaryText),
        hintStyle: TextStyle(color: secondaryText),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.plateBlue, width: 2),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 76,
        elevation: 0,
        backgroundColor: AppColors.carbon,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.plateBlue,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          return IconThemeData(
            color: states.contains(WidgetState.selected)
                ? Colors.white
                : const Color(0xFFA9B1AF),
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          return TextStyle(
            color: states.contains(WidgetState.selected)
                ? Colors.white
                : const Color(0xFFA9B1AF),
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w600,
            fontSize: 12,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? AppColors.chalk : AppColors.carbon,
        contentTextStyle: TextStyle(
          color: isDark ? AppColors.carbon : AppColors.chalk,
          fontWeight: FontWeight.w600,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
