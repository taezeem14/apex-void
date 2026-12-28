import 'dart:math' as math;

import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:flutter/material.dart';

/// Animated synthwave perspective highway, glowing horizon halo, diagonal
/// racing speedlines, and subtle scanline vignette powering APEX//VOID menus.
///
/// Stops animating cleanly when [reducedMotion] is `true`.
class AnimatedApexBackdrop extends StatefulWidget {
  const AnimatedApexBackdrop({
    required this.child,
    this.reducedMotion = false,
    this.accentColor = ApexColors.cyan,
    this.intensity = 1.0,
    super.key,
  });

  final Widget child;
  final bool reducedMotion;
  final Color accentColor;
  final double intensity;

  @override
  State<AnimatedApexBackdrop> createState() => _AnimatedApexBackdropState();
}

class _AnimatedApexBackdropState extends State<AnimatedApexBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    if (!widget.reducedMotion) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedApexBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reducedMotion != oldWidget.reducedMotion) {
      if (widget.reducedMotion) {
        _controller.stop();
      } else {
        _controller.repeat();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (BuildContext context, _) => CustomPaint(
              painter: _BackdropPainter(
                phase: widget.reducedMotion ? 0.25 : _controller.value,
                accentColor: widget.accentColor,
                intensity: widget.intensity,
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter({
    required this.phase,
    required this.accentColor,
    required this.intensity,
  });

  final double phase;
  final Color accentColor;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final horizonY = h * 0.44;
    final vanishX = w * 0.56;

    // Deep obsidian-to-indigo sky gradient.
    final skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(0xFF05010B),
          Color(0xFF14072E),
          Color(0xFF28104B),
          Color(0xFF090314),
        ],
        stops: <double>[0.0, 0.34, 0.44, 1.0],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, skyPaint);

    // Horizon glow orb.
    final glowRect = Rect.fromCenter(
      center: Offset(vanishX, horizonY),
      width: w * 0.65,
      height: h * 0.55,
    );
    canvas.drawOval(
      glowRect,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            accentColor.withValues(alpha: 0.22 * intensity),
            ApexColors.primary.withValues(alpha: 0.14 * intensity),
            Colors.transparent,
          ],
          stops: const <double>[0.0, 0.42, 1.0],
        ).createShader(glowRect),
    );

    // Crisp sun disc behind horizon with horizontal retro slices.
    final sunRadius = math.min(w, h) * 0.14;
    final sunCenter = Offset(vanishX, horizonY - sunRadius * 0.22);
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, w, horizonY));
    final sunPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          ApexColors.acid.withValues(alpha: 0.45 * intensity),
          ApexColors.accent.withValues(alpha: 0.40 * intensity),
          ApexColors.primary.withValues(alpha: 0.32 * intensity),
        ],
      ).createShader(Rect.fromCircle(center: sunCenter, radius: sunRadius));
    canvas.drawCircle(sunCenter, sunRadius, sunPaint);
    canvas.restore();

    // Horizon laser bar.
    canvas.drawLine(
      Offset(0, horizonY),
      Offset(w, horizonY),
      Paint()
        ..color = accentColor.withValues(alpha: 0.55 * intensity)
        ..strokeWidth = 1.6,
    );

    // Perspective highway grid below the horizon.
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, horizonY, w, h));

    final gridPaint = Paint()
      ..color = ApexColors.primary.withValues(alpha: 0.22 * intensity)
      ..strokeWidth = 1.0;

    // Radiating longitude lines.
    const cols = 14;
    for (var i = -cols; i <= cols; i++) {
      final bottomX = vanishX + i * (w * 0.105);
      canvas.drawLine(
        Offset(vanishX + i * 3.0, horizonY),
        Offset(bottomX, h),
        gridPaint,
      );
    }

    // Approaching latitude lines (perspective squared spacing).
    const rows = 14;
    for (var r = 0; r < rows; r++) {
      final t = (r + phase) / rows;
      final p = t * t;
      final y = horizonY + p * (h - horizonY);
      canvas.drawLine(
        Offset(0, y),
        Offset(w, y),
        Paint()
          ..color = (r.isEven ? accentColor : ApexColors.primary).withValues(
            alpha: (0.06 + 0.28 * p) * intensity,
          )
          ..strokeWidth = 0.8 + p * 1.4,
      );
    }

    // Stylized highway racing shoulders.
    final lanePaint = Paint()
      ..color = ApexColors.acid.withValues(alpha: 0.26 * intensity)
      ..strokeWidth = 2.0;
    canvas.drawLine(
      Offset(vanishX - 8, horizonY),
      Offset(vanishX - w * 0.34, h),
      lanePaint,
    );
    canvas.drawLine(
      Offset(vanishX + 8, horizonY),
      Offset(vanishX + w * 0.34, h),
      lanePaint,
    );
    canvas.restore();

    // Diagonal sweeping motorsport speedlines.
    final speedPaint = Paint()
      ..strokeCap = StrokeCap.butt
      ..strokeWidth = 1.2;
    for (var i = 0; i < 6; i++) {
      final shift = ((phase + i * 0.17) % 1.0) * (w + 320) - 160;
      final y0 = h * (0.12 + (i % 3) * 0.18);
      speedPaint.color = (i.isEven ? accentColor : ApexColors.acid).withValues(
        alpha: 0.10 * intensity,
      );
      canvas.drawLine(
        Offset(shift, y0),
        Offset(shift + 95, y0 - 24),
        speedPaint,
      );
    }

    // Subtle scanline texture for tactile CRT-arcade grit.
    final scanPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.14)
      ..strokeWidth = 1.0;
    for (double y = 0; y < h; y += 5) {
      canvas.drawLine(Offset(0, y), Offset(w, y), scanPaint);
    }

    // Edge vignette keeping foreground cards razor legible.
    final vignette = Paint()
      ..shader = RadialGradient(
        radius: 1.05,
        colors: <Color>[
          Colors.transparent,
          ApexColors.voidBg.withValues(alpha: 0.72),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, vignette);
  }

  @override
  bool shouldRepaint(covariant _BackdropPainter oldDelegate) {
    return oldDelegate.phase != phase ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.intensity != intensity;
  }
}
