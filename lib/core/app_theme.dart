import 'package:material_ui/material_ui.dart';

/// Design tokens & Material 3 theme for NHOM8 HAIR STUDIO (3D Sculptural Art).
abstract final class AppColors {
  // Core 4-color brand quartet
  static const Color cobaltBlue = Color(0xFF263DDF);
  static const Color coral = Color(0xFFFF785B);
  static const Color coralPressed = Color(0xFFFA6A4B);
  static const Color coralTextOnLight = Color(0xFFB8381E);
  static const Color coralSoft = Color(0xFFFFE8E2);

  static const Color warmIvory = Color(0xFFFFF5E3);
  static const Color cardIvory = Color(0xFFFFFDF9);
  static const Color heroGradientStart = Color(0xFFFFFDF7);
  static const Color subtleSand = Color(0xFFF3E7CF);
  static const Color elevatedWhite = Color(0xFFFFFFFF);

  static const Color deepInk = Color(0xFF17256F);
  static const Color textSecondary = Color(0xFF2D3D8E);
  static const Color textMuted = Color(0xFF44518F);
  static const Color textDisabled = Color(0xFF5E6896);

  static const Color onCobaltMuted = Color(0xFFE8ECFF);
  static const Color primarySoft = Color(0xFFE8ECFF);
  static const Color divider = Color(0xFFD7DDF5);
  static const Color borderStrong = Color(0xFF6B78B4);
  static const Color scrim = Color(0x9417256F);

  // Semantic colors (WCAG 2.1 AA verified)
  static const Color successSolid = Color(0xFF15803D);
  static const Color successSurface = Color(0xFFDCFCE7);
  static const Color successText = Color(0xFF166534);
  static const Color successBorder = Color(0xFF86EFAC);

  static const Color warningSolid = Color(0xFFB45309);
  static const Color warningSurface = Color(0xFFFEF3C7);
  static const Color warningText = Color(0xFF7C2D12);
  static const Color warningBorder = Color(0xFFFCD34D);

  static const Color errorSolid = Color(0xFFB91C1C);
  static const Color errorSurface = Color(0xFFFEE2E2);
  static const Color errorText = Color(0xFF991B1B);
  static const Color errorBorder = Color(0xFFFCA5A5);

  static const Color infoSolid = Color(0xFF1D4ED8);
  static const Color infoSurface = Color(0xFFE8ECFF);
  static const Color infoText = Color(0xFF17256F);
  static const Color infoBorder = Color(0xFF93C5FD);

  static const Color neutralSolid = Color(0xFF4B5563);
  static const Color neutralSurface = Color(0xFFE5E7EB);
  static const Color neutralText = Color(0xFF1F2937);
  static const Color neutralBorder = Color(0xFFD1D5DB);
}

abstract final class AppRadii {
  static const double xs = 8;
  static const double sm = 10;
  static const double md = 15;
  static const double lg = 22;
  static const double xl = 30;
}

abstract final class AppTheme {
  static ThemeData build() {
    const colorScheme = ColorScheme.light(
      primary: AppColors.cobaltBlue,
      onPrimary: AppColors.warmIvory,
      primaryContainer: AppColors.primarySoft,
      onPrimaryContainer: AppColors.deepInk,
      secondary: AppColors.coral,
      onSecondary: AppColors.deepInk,
      secondaryContainer: AppColors.coralSoft,
      onSecondaryContainer: AppColors.deepInk,
      surface: AppColors.warmIvory,
      onSurface: AppColors.deepInk,
      surfaceContainerHighest: AppColors.subtleSand,
      error: AppColors.errorSolid,
      onError: Colors.white,
      outline: AppColors.borderStrong,
      outlineVariant: AppColors.divider,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.warmIvory,
      fontFamilyFallback: const ['Be Vietnam Pro', 'Inter', 'Roboto', 'sans-serif'],
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.warmIvory,
        foregroundColor: AppColors.deepInk,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          color: AppColors.deepInk,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.cardIvory,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          side: BorderSide(
            color: AppColors.cobaltBlue.withValues(alpha: 0.16),
            width: 1.5,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.cardIvory,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.cardIvory,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.deepInk,
        contentTextStyle: const TextStyle(
          color: AppColors.warmIvory,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w900,
          letterSpacing: -1.0,
          color: AppColors.deepInk,
        ),
        headlineSmall: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: AppColors.deepInk,
        ),
        titleLarge: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          color: AppColors.deepInk,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
          color: AppColors.deepInk,
        ),
        bodyLarge: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: AppColors.deepInk,
        ),
        bodyMedium: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          color: AppColors.textSecondary,
        ),
        labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppColors.deepInk,
        ),
        labelMedium: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.textMuted,
        ),
      ),
    );
  }
}
