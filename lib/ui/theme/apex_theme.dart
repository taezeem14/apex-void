import 'package:flutter/material.dart';

/// Bundled SIL OFL 1.1 racing font family names (declared in `pubspec.yaml`).
abstract final class ApexFonts {
  static const String display = 'RussoOne';
  static const String ui = 'ChakraPetch';
  static const String mono = 'SpaceMono';
}

/// High-contrast cyber-motorsport palette inspired by *WipEout*, *HexGL*, and
/// *Asphalt* arcade racers.
abstract final class ApexColors {
  static const Color voidBg = Color(0xFF06020D);
  static const Color surface = Color(0xFF100720);
  static const Color surfacePanel = Color(0xE0100720);
  static const Color surfaceElevated = Color(0xFF1A0D33);
  static const Color border = Color(0xFF3E266B);
  static const Color borderBright = Color(0xFF7B52C7);

  /// Electric violet primary brand tone.
  static const Color primary = Color(0xFFA46CFF);
  static const Color primaryDim = Color(0xFF28144D);

  /// Signal cyan for telemetry, nitro, active modes, and 2D arcade highlights.
  static const Color cyan = Color(0xFF00E5FF);
  static const Color cyanDim = Color(0xFF0A2E3A);

  /// Acid lime-gold for hero CTAs, P1 position, GO! banner, and credits.
  static const Color acid = Color(0xFFD9FF3F);
  static const Color acidDim = Color(0xFF2B330C);

  /// Warm amber for warnings & secondary podium ranks.
  static const Color amber = Color(0xFFFFB703);

  /// Hazard crimson for braking, wrong-way banners, drift, and redline.
  static const Color accent = Color(0xFFFF335C);
  static const Color accentDim = Color(0xFF3D0E1B);

  static const Color textPrimary = Color(0xFFF3EEFC);
  static const Color textMuted = Color(0xFFA594C4);
}

/// Shared motion durations, skews, and chamfer geometry tokens.
abstract final class ApexMetrics {
  static const Duration fast = Duration(milliseconds: 110);
  static const Duration standard = Duration(milliseconds: 160);
  static const double cutSmall = 6.0;
  static const double cutMedium = 9.0;
  static const double cutLarge = 14.0;
  static const double slantX = -0.14;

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
    Color? glowColor,
    double glowAlpha = 0.24,
    double glowBlur = 14.0,
  }) {
    return ShapeDecoration(
      color: color,
      shape: chamferBorder(
        cut: cut,
        borderColor: borderColor,
        borderWidth: borderWidth,
        asymmetric: asymmetric,
      ),
      shadows: glowColor != null
          ? <BoxShadow>[
              BoxShadow(
                color: glowColor.withValues(alpha: glowAlpha),
                blurRadius: glowBlur,
              ),
            ]
          : null,
    );
  }
}

/// Reusable horizontal skew wrapper for dynamic motorsport card/label geometry.
class ApexSlant extends StatelessWidget {
  const ApexSlant({
    required this.child,
    this.angle = ApexMetrics.slantX,
    super.key,
  });

  final Widget child;
  final double angle;

  @override
  Widget build(BuildContext context) {
    return Transform(transform: Matrix4.skewX(angle), child: child);
  }
}

/// Diagonal hazard-stripe bar painter inspired by *WipEout* warning strips.
class HazardStripePainter extends CustomPainter {
  const HazardStripePainter({
    this.color = ApexColors.accent,
    this.background = Colors.transparent,
    this.stripeWidth = 8.0,
    this.opacity = 0.22,
  });

  final Color color;
  final Color background;
  final double stripeWidth;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (background.a > 0) {
      canvas.drawRect(Offset.zero & size, Paint()..color = background);
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final paint = Paint()..color = color.withValues(alpha: opacity);
    final step = stripeWidth * 2.0;
    for (double x = -size.height; x < size.width + size.height; x += step) {
      final path = Path()
        ..moveTo(x, size.height)
        ..lineTo(x + stripeWidth, size.height)
        ..lineTo(x + stripeWidth + size.height, 0)
        ..lineTo(x + size.height, 0)
        ..close();
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant HazardStripePainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.stripeWidth != stripeWidth ||
        oldDelegate.opacity != opacity;
  }
}

/// Bundled offline racing typography (`RussoOne`, `ChakraPetch`, `SpaceMono`).
abstract final class ApexTextStyles {
  static const List<FontFeature> tabular = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static const TextStyle wordmark = TextStyle(
    fontFamily: ApexFonts.display,
    fontSize: 18,
    fontWeight: FontWeight.w400,
    letterSpacing: 2.6,
    height: 1.0,
    color: ApexColors.textPrimary,
  );

  static const TextStyle displayTitle = TextStyle(
    fontFamily: ApexFonts.display,
    fontSize: 28,
    fontWeight: FontWeight.w400,
    letterSpacing: 2.0,
    height: 1.05,
    color: ApexColors.textPrimary,
  );

  static const TextStyle cardTitle = TextStyle(
    fontFamily: ApexFonts.ui,
    fontSize: 15,
    fontWeight: FontWeight.w700,
    fontStyle: FontStyle.italic,
    letterSpacing: 1.2,
    height: 1.05,
    color: ApexColors.textPrimary,
  );

  static const TextStyle sectionTag = TextStyle(
    fontFamily: ApexFonts.ui,
    fontSize: 10,
    fontWeight: FontWeight.w700,
    letterSpacing: 2.0,
    height: 1.15,
    color: ApexColors.textMuted,
  );

  static const TextStyle buttonLabel = TextStyle(
    fontFamily: ApexFonts.ui,
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.6,
    height: 1.0,
    color: ApexColors.textPrimary,
  );

  static const TextStyle body = TextStyle(
    fontFamily: ApexFonts.ui,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.25,
    height: 1.38,
    color: ApexColors.textMuted,
  );

  static const TextStyle monoLabel = TextStyle(
    fontFamily: ApexFonts.mono,
    fontSize: 10,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.2,
    height: 1.2,
    color: ApexColors.textMuted,
    fontFeatures: tabular,
  );

  static const TextStyle monoValue = TextStyle(
    fontFamily: ApexFonts.mono,
    fontSize: 13,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.5,
    height: 1.15,
    color: ApexColors.textPrimary,
    fontFeatures: tabular,
  );

  static const TextStyle monoHero = TextStyle(
    fontFamily: ApexFonts.display,
    fontSize: 22,
    fontWeight: FontWeight.w400,
    letterSpacing: 1.0,
    height: 1.0,
    color: ApexColors.textPrimary,
    fontFeatures: tabular,
  );

  static const TextStyle monoDiagnostic = TextStyle(
    fontFamily: ApexFonts.mono,
    fontSize: 11,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.2,
    height: 1.4,
    color: ApexColors.textPrimary,
    fontFeatures: tabular,
  );
}

/// Material 3 cyber-motorsport theme builder for APEX//VOID.
abstract final class ApexTheme {
  static ThemeData dark() {
    const colorScheme = ColorScheme.dark(
      primary: ApexColors.primary,
      onPrimary: ApexColors.voidBg,
      primaryContainer: ApexColors.primaryDim,
      onPrimaryContainer: ApexColors.textPrimary,
      secondary: ApexColors.cyan,
      onSecondary: ApexColors.voidBg,
      secondaryContainer: ApexColors.cyanDim,
      onSecondaryContainer: ApexColors.textPrimary,
      tertiary: ApexColors.acid,
      onTertiary: ApexColors.voidBg,
      error: ApexColors.accent,
      onError: ApexColors.voidBg,
      errorContainer: ApexColors.accentDim,
      onErrorContainer: ApexColors.accent,
      surface: ApexColors.surface,
      onSurface: ApexColors.textPrimary,
      surfaceContainerLowest: ApexColors.voidBg,
      surfaceContainerLow: ApexColors.surface,
      surfaceContainer: ApexColors.surfaceElevated,
      surfaceContainerHigh: Color(0xFF231342),
      surfaceContainerHighest: Color(0xFF2E1A54),
      onSurfaceVariant: ApexColors.textMuted,
      outline: ApexColors.border,
      outlineVariant: Color(0xFF271745),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: ApexFonts.ui,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: ApexColors.voidBg,
      canvasColor: ApexColors.voidBg,
      splashColor: ApexColors.cyan.withValues(alpha: 0.16),
      highlightColor: ApexColors.primary.withValues(alpha: 0.10),
      focusColor: ApexColors.cyan.withValues(alpha: 0.22),
      dividerTheme: const DividerThemeData(
        color: ApexColors.border,
        thickness: 1,
        space: 1,
      ),
      iconTheme: const IconThemeData(color: ApexColors.textPrimary, size: 16),
      textTheme: const TextTheme(
        displaySmall: ApexTextStyles.displayTitle,
        headlineSmall: ApexTextStyles.wordmark,
        titleMedium: ApexTextStyles.cardTitle,
        bodyMedium: ApexTextStyles.body,
        labelLarge: ApexTextStyles.buttonLabel,
        labelSmall: ApexTextStyles.sectionTag,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: ApexColors.acid,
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
          side: const BorderSide(color: ApexColors.borderBright),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: ApexMetrics.chamferBorder(),
          textStyle: ApexTextStyles.buttonLabel,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: ApexColors.cyan,
        inactiveTrackColor: ApexColors.voidBg,
        thumbColor: ApexColors.acid,
        overlayColor: ApexColors.cyan.withValues(alpha: 0.18),
        trackHeight: 4,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: ApexMetrics.panelDecoration(
          color: ApexColors.surfaceElevated,
          borderColor: ApexColors.cyan,
          cut: 4,
        ),
        textStyle: ApexTextStyles.monoLabel.copyWith(
          color: ApexColors.textPrimary,
        ),
      ),
    );
  }
}
