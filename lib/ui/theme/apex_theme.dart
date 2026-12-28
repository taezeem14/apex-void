import 'package:flutter/material.dart';

/// Monochromatic deep purple palette and sharp motorsport tokens for APEX//VOID.
abstract final class ApexColors {
  static const Color voidBg = Color(0xFF0A0512);
  static const Color surface = Color(0xFF140B24);
  static const Color surfacePanel = Color(0xDD140B24);
  static const Color surfaceElevated = Color(0xFF1F1236);
  static const Color border = Color(0xFF3E2766);
  static const Color borderBright = Color(0xFF6B48A8);
  static const Color primary = Color(0xFF9D6BFF);
  static const Color primaryDim = Color(0xFF2B184F);
  static const Color textPrimary = Color(0xFFEAE3F7);
  static const Color textMuted = Color(0xFF9E8EB8);
  static const Color accent = Color(0xFFFF4D6D);
  static const Color accentDim = Color(0xFF3A1220);
}

/// Shared motion durations and corner cuts for sharp telemetry geometry.
abstract final class ApexMetrics {
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration standard = Duration(milliseconds: 160);
  static const double cutSmall = 6.0;
  static const double cutMedium = 8.0;
  static const double cutLarge = 12.0;

  static const BorderRadius sharpRadius = BorderRadius.zero;

  static BeveledRectangleBorder chamferBorder({
    double cut = cutSmall,
    Color borderColor = ApexColors.border,
    double borderWidth = 1.0,
    bool asymmetric = true,
  }) {
    final radius = asymmetric
        ? BorderRadius.only(
            topLeft: Radius.circular(cut),
            bottomRight: Radius.circular(cut),
          )
        : BorderRadius.all(Radius.circular(cut));
    return BeveledRectangleBorder(
      borderRadius: radius,
      side: borderWidth > 0 && borderColor.a > 0
          ? BorderSide(color: borderColor, width: borderWidth)
          : BorderSide.none,
    );
  }

  static ShapeDecoration panelDecoration({
    Color color = ApexColors.surfacePanel,
    Color borderColor = ApexColors.border,
    double cut = cutMedium,
    double borderWidth = 1.0,
    bool asymmetric = true,
  }) {
    return ShapeDecoration(
      color: color,
      shape: chamferBorder(
        cut: cut,
        borderColor: borderColor,
        borderWidth: borderWidth,
        asymmetric: asymmetric,
      ),
    );
  }
}

/// Crisp system-font typography with tabular monospace numerals for telemetry.
/// Uses no network font downloads so the game remains fully offline-safe.
abstract final class ApexTextStyles {
  static const List<FontFeature> tabular = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static const List<String> _monoFallback = <String>[
    'RobotoMono',
    'ui-monospace',
    'Consolas',
    'Courier New',
  ];

  static const TextStyle wordmark = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w800,
    letterSpacing: 3.2,
    height: 1.0,
    color: ApexColors.textPrimary,
  );

  static const TextStyle displayTitle = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w800,
    letterSpacing: 2.2,
    height: 1.1,
    color: ApexColors.textPrimary,
  );

  static const TextStyle sectionTag = TextStyle(
    fontSize: 10,
    fontWeight: FontWeight.w700,
    letterSpacing: 2.0,
    height: 1.1,
    color: ApexColors.textMuted,
  );

  static const TextStyle buttonLabel = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.8,
    height: 1.0,
    color: ApexColors.textPrimary,
  );

  static const TextStyle body = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.2,
    height: 1.45,
    color: ApexColors.textMuted,
  );

  static const TextStyle monoLabel = TextStyle(
    fontFamily: 'monospace',
    fontFamilyFallback: _monoFallback,
    fontSize: 10,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.4,
    height: 1.2,
    color: ApexColors.textMuted,
    fontFeatures: tabular,
  );

  static const TextStyle monoValue = TextStyle(
    fontFamily: 'monospace',
    fontFamilyFallback: _monoFallback,
    fontSize: 13,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.6,
    height: 1.15,
    color: ApexColors.textPrimary,
    fontFeatures: tabular,
  );

  static const TextStyle monoHero = TextStyle(
    fontFamily: 'monospace',
    fontFamilyFallback: _monoFallback,
    fontSize: 20,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.8,
    height: 1.0,
    color: ApexColors.textPrimary,
    fontFeatures: tabular,
  );

  static const TextStyle monoDiagnostic = TextStyle(
    fontFamily: 'monospace',
    fontFamilyFallback: _monoFallback,
    fontSize: 11,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.2,
    height: 1.4,
    color: ApexColors.textPrimary,
    fontFeatures: tabular,
  );
}

/// Material 3 deep purple theme builder for APEX//VOID.
abstract final class ApexTheme {
  static ThemeData dark() {
    const colorScheme = ColorScheme.dark(
      primary: ApexColors.primary,
      onPrimary: ApexColors.voidBg,
      primaryContainer: ApexColors.primaryDim,
      onPrimaryContainer: ApexColors.textPrimary,
      secondary: ApexColors.borderBright,
      onSecondary: ApexColors.textPrimary,
      secondaryContainer: ApexColors.surfaceElevated,
      onSecondaryContainer: ApexColors.textPrimary,
      error: ApexColors.accent,
      onError: ApexColors.voidBg,
      errorContainer: ApexColors.accentDim,
      onErrorContainer: ApexColors.accent,
      surface: ApexColors.surface,
      onSurface: ApexColors.textPrimary,
      surfaceContainerLowest: ApexColors.voidBg,
      surfaceContainerLow: ApexColors.surface,
      surfaceContainer: ApexColors.surfaceElevated,
      surfaceContainerHigh: Color(0xFF281745),
      surfaceContainerHighest: Color(0xFF321E57),
      onSurfaceVariant: ApexColors.textMuted,
      outline: ApexColors.border,
      outlineVariant: Color(0xFF2A1947),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: ApexColors.voidBg,
      canvasColor: ApexColors.voidBg,
      splashColor: ApexColors.primary.withValues(alpha: 0.16),
      highlightColor: ApexColors.primary.withValues(alpha: 0.08),
      focusColor: ApexColors.primary.withValues(alpha: 0.20),
      dividerTheme: const DividerThemeData(
        color: ApexColors.border,
        thickness: 1,
        space: 1,
      ),
      iconTheme: const IconThemeData(color: ApexColors.textPrimary, size: 16),
      textTheme: const TextTheme(
        displaySmall: ApexTextStyles.displayTitle,
        headlineSmall: ApexTextStyles.wordmark,
        titleMedium: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.4,
          color: ApexColors.textPrimary,
        ),
        bodyMedium: ApexTextStyles.body,
        labelLarge: ApexTextStyles.buttonLabel,
        labelSmall: ApexTextStyles.sectionTag,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: ApexColors.primary,
          foregroundColor: ApexColors.voidBg,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: ApexMetrics.chamferBorder(
            borderColor: Colors.transparent,
            borderWidth: 0,
          ),
          textStyle: ApexTextStyles.buttonLabel,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ApexColors.textPrimary,
          side: const BorderSide(color: ApexColors.border),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: ApexMetrics.chamferBorder(),
          textStyle: ApexTextStyles.buttonLabel,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ApexColors.primary,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: const RoundedRectangleBorder(
            borderRadius: ApexMetrics.sharpRadius,
          ),
          textStyle: ApexTextStyles.buttonLabel,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: ApexMetrics.panelDecoration(
          color: ApexColors.surfaceElevated,
          cut: 4,
        ),
        textStyle: ApexTextStyles.monoLabel.copyWith(
          color: ApexColors.textPrimary,
        ),
      ),
    );
  }
}
