import 'dart:math' as math;

import 'package:apex_void/meta/meta.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:flutter/material.dart';

/// Procedural vector GT supercar showroom card reflecting live paint color,
/// metallic sheen, matte finish, and wheel style inside Garage and Home.
class CarPreviewCard extends StatelessWidget {
  const CarPreviewCard({
    required this.spec,
    this.paint,
    this.wheelStyle = WheelStyle.stockSpoke,
    this.height = 128,
    this.showHeader = false,
    super.key,
  });

  final VehicleSpec spec;
  final CarPaint? paint;
  final WheelStyle wheelStyle;
  final double height;
  final bool showHeader;

  @override
  Widget build(BuildContext context) {
    final activePaint =
        paint ?? CarPaint(colorHex: spec.primaryHex, metallic: 0.65);
    return Container(
      height: height,
      decoration: ApexMetrics.panelDecoration(
        color: ApexColors.voidBg.withValues(alpha: 0.85),
        borderColor: ApexColors.borderBright,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          CustomPaint(
            painter: _CarShowroomPainter(
              bodyColor: Color(activePaint.colorHex),
              metallic: activePaint.metallic,
              matte: activePaint.matte,
              wheelStyle: wheelStyle,
            ),
          ),
          if (showHeader)
            Positioned(
              left: 10,
              top: 8,
              child: Text(
                spec.name,
                style: ApexTextStyles.monoLabel.copyWith(
                  color: ApexColors.acid,
                  fontSize: 9,
                ),
              ),
            ),
          Positioned(
            right: 10,
            bottom: 6,
            child: Text(
              '${activePaint.matte ? "MATTE" : "GLOSS"} // ${wheelStyle.name.toUpperCase()}',
              style: ApexTextStyles.monoLabel.copyWith(
                fontSize: 8,
                color: ApexColors.textMuted.withValues(alpha: 0.85),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CarShowroomPainter extends CustomPainter {
  const _CarShowroomPainter({
    required this.bodyColor,
    required this.metallic,
    required this.matte,
    required this.wheelStyle,
  });

  final Color bodyColor;
  final double metallic;
  final bool matte;
  final WheelStyle wheelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.54;

    // Showroom spotlight glow behind car.
    final halo = Rect.fromCenter(
      center: Offset(cx, cy),
      width: size.width * 0.85,
      height: size.height * 1.1,
    );
    canvas.drawOval(
      halo,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            bodyColor.withValues(alpha: 0.28),
            ApexColors.primary.withValues(alpha: 0.08),
            Colors.transparent,
          ],
        ).createShader(halo),
    );

    // Floor grid lines.
    final gridPaint = Paint()
      ..color = ApexColors.border.withValues(alpha: 0.35)
      ..strokeWidth = 0.8;
    for (var i = 0; i < 6; i++) {
      final y = size.height * (0.58 + i * 0.09);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final carLen = math.min(size.width * 0.68, size.height * 1.95);
    final carH = carLen * 0.27;
    final left = cx - carLen * 0.5;
    final right = cx + carLen * 0.5;
    final baseY = cy + carH * 0.48;

    // Neon underglow shadow.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, baseY + 2),
        width: carLen * 0.96,
        height: carH * 0.34,
      ),
      Paint()
        ..color = bodyColor.withValues(alpha: 0.40)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Grounded contact shadow.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, baseY + 1),
        width: carLen * 0.90,
        height: carH * 0.16,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.72),
    );

    // Aggressive rear GT wing.
    final wingPath = Path()
      ..moveTo(left + carLen * 0.04, baseY - carH * 0.78)
      ..lineTo(left + carLen * 0.10, baseY - carH * 0.78)
      ..lineTo(left + carLen * 0.13, baseY - carH * 0.45)
      ..lineTo(left + carLen * 0.08, baseY - carH * 0.45)
      ..close();
    canvas.drawPath(wingPath, Paint()..color = const Color(0xFF141020));
    canvas.drawRect(
      Rect.fromLTWH(
        left + carLen * 0.01,
        baseY - carH * 0.85,
        carLen * 0.11,
        carH * 0.08,
      ),
      Paint()..color = const Color(0xFF1E1730),
    );

    // Sculpted side-profile GT chassis silhouette.
    final bodyPath = Path()
      ..moveTo(left + carLen * 0.05, baseY - carH * 0.18)
      ..lineTo(left + carLen * 0.08, baseY - carH * 0.56)
      ..lineTo(left + carLen * 0.24, baseY - carH * 0.65)
      ..lineTo(left + carLen * 0.42, baseY - carH * 0.98)
      ..lineTo(left + carLen * 0.60, baseY - carH * 0.96)
      ..lineTo(left + carLen * 0.76, baseY - carH * 0.58)
      ..lineTo(right - carLen * 0.04, baseY - carH * 0.42)
      ..lineTo(right, baseY - carH * 0.18)
      ..lineTo(right - carLen * 0.04, baseY - carH * 0.08)
      ..lineTo(left + carLen * 0.06, baseY - carH * 0.08)
      ..close();

    final darkShade = Color.lerp(bodyColor, Colors.black, 0.52)!;
    final brightShade = matte
        ? Color.lerp(bodyColor, Colors.white, 0.08)!
        : Color.lerp(bodyColor, Colors.white, 0.28 + metallic * 0.26)!;

    canvas.drawPath(
      bodyPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[brightShade, bodyColor, darkShade],
          stops: const <double>[0.0, 0.42, 1.0],
        ).createShader(Rect.fromLTRB(left, baseY - carH, right, baseY)),
    );

    // Metallic crisp edge outline.
    canvas.drawPath(
      bodyPath,
      Paint()
        ..color = Colors.white.withValues(alpha: matte ? 0.18 : 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Racing cabin glass canopy.
    final glassPath = Path()
      ..moveTo(left + carLen * 0.29, baseY - carH * 0.63)
      ..lineTo(left + carLen * 0.43, baseY - carH * 0.90)
      ..lineTo(left + carLen * 0.58, baseY - carH * 0.89)
      ..lineTo(left + carLen * 0.70, baseY - carH * 0.59)
      ..close();
    canvas.drawPath(
      glassPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF4BE8FF),
            Color(0xFF191233),
            Color(0xFF0A0614),
          ],
          stops: <double>[0.0, 0.35, 1.0],
        ).createShader(glassPath.getBounds()),
    );

    // Gloss specular speed streak along the beltline.
    if (!matte) {
      canvas.drawLine(
        Offset(left + carLen * 0.12, baseY - carH * 0.50),
        Offset(right - carLen * 0.08, baseY - carH * 0.34),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.28 + metallic * 0.32)
          ..strokeWidth = 2.0,
      );
    }

    // Glowing headlight & taillight bars.
    canvas.drawRect(
      Rect.fromLTWH(
        right - carLen * 0.07,
        baseY - carH * 0.40,
        carLen * 0.06,
        carH * 0.08,
      ),
      Paint()..color = ApexColors.cyan,
    );
    canvas.drawRect(
      Rect.fromLTWH(
        left + carLen * 0.05,
        baseY - carH * 0.52,
        carLen * 0.04,
        carH * 0.09,
      ),
      Paint()..color = ApexColors.accent,
    );

    // Front & rear wheels with distinct rim styles.
    final wheelR = carH * 0.26;
    _drawWheel(
      canvas,
      Offset(left + carLen * 0.22, baseY - wheelR * 0.38),
      wheelR,
    );
    _drawWheel(
      canvas,
      Offset(right - carLen * 0.22, baseY - wheelR * 0.38),
      wheelR,
    );
  }

  void _drawWheel(Canvas canvas, Offset center, double radius) {
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF0B0A10));
    final rimColor = switch (wheelStyle) {
      WheelStyle.stockSpoke => const Color(0xFFCBD5E1),
      WheelStyle.aeroDish => ApexColors.cyan,
      WheelStyle.meshSplit => ApexColors.amber,
      WheelStyle.deepConcave => const Color(0xFF94A3B8),
      WheelStyle.voidForged => ApexColors.primary,
    };
    canvas.drawCircle(
      center,
      radius * 0.66,
      Paint()
        ..color = rimColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    final spokes = switch (wheelStyle) {
      WheelStyle.stockSpoke => 6,
      WheelStyle.aeroDish => 12,
      WheelStyle.meshSplit => 10,
      WheelStyle.deepConcave => 5,
      WheelStyle.voidForged => 4,
    };
    final spokePaint = Paint()
      ..color = rimColor
      ..strokeWidth = 1.4;
    for (var i = 0; i < spokes; i++) {
      final a = (i / spokes) * math.pi * 2.0;
      canvas.drawLine(
        center,
        Offset(
          center.dx + math.cos(a) * radius * 0.62,
          center.dy + math.sin(a) * radius * 0.62,
        ),
        spokePaint,
      );
    }
    canvas.drawCircle(center, radius * 0.18, Paint()..color = ApexColors.acid);
  }

  @override
  bool shouldRepaint(covariant _CarShowroomPainter oldDelegate) {
    return oldDelegate.bodyColor != bodyColor ||
        oldDelegate.metallic != metallic ||
        oldDelegate.matte != matte ||
        oldDelegate.wheelStyle != wheelStyle;
  }
}
