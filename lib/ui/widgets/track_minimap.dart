import 'dart:math' as math;

import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter/material.dart';

/// Compact sharp-bordered track minimap rendering the closed spline circuit,
/// start/finish marker, AI opponents, and highlighted player arrow.
class TrackMinimap extends StatelessWidget {
  const TrackMinimap({
    required this.track,
    required this.playerState,
    required this.aiStates,
    this.colorBlindSafe = false,
    this.size = 112.0,
    super.key,
  });

  final SplineTrack track;
  final VehicleState playerState;
  final List<VehicleState> aiStates;
  final bool colorBlindSafe;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: ApexMetrics.panelDecoration(
        color: ApexColors.voidBg.withValues(alpha: 0.72),
        borderColor: ApexColors.borderBright,
        cut: ApexMetrics.cutSmall,
      ),
      padding: const EdgeInsets.all(8),
      child: CustomPaint(
        painter: _MinimapPainter(
          track: track,
          playerX: playerState.position.x,
          playerZ: playerState.position.z,
          aiPositions: <Offset>[
            for (final ai in aiStates) Offset(ai.position.x, ai.position.z),
          ],
          colorBlindSafe: colorBlindSafe,
        ),
      ),
    );
  }
}

class _MinimapPainter extends CustomPainter {
  const _MinimapPainter({
    required this.track,
    required this.playerX,
    required this.playerZ,
    required this.aiPositions,
    required this.colorBlindSafe,
  });

  final SplineTrack track;
  final double playerX;
  final double playerZ;
  final List<Offset> aiPositions;
  final bool colorBlindSafe;

  @override
  void paint(Canvas canvas, Size size) {
    final samples = track.samples;
    if (samples.length < 3) return;

    var minX = samples.first.position.x;
    var maxX = minX;
    var minZ = samples.first.position.z;
    var maxZ = minZ;
    for (var i = 1; i < samples.length; i += 2) {
      final p = samples[i].position;
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.z < minZ) minZ = p.z;
      if (p.z > maxZ) maxZ = p.z;
    }

    final spanX = math.max(1.0, maxX - minX);
    final spanZ = math.max(1.0, maxZ - minZ);
    final scale = math.min(size.width / spanX, size.height / spanZ) * 0.90;
    final offX = (size.width - spanX * scale) * 0.5;
    final offY = (size.height - spanZ * scale) * 0.5;

    Offset toCanvas(double x, double z) =>
        Offset(offX + (x - minX) * scale, offY + (z - minZ) * scale);

    final path = Path();
    final first = toCanvas(samples.first.position.x, samples.first.position.z);
    path.moveTo(first.dx, first.dy);
    for (var i = 2; i < samples.length; i += 2) {
      final pt = toCanvas(samples[i].position.x, samples[i].position.z);
      path.lineTo(pt.dx, pt.dy);
    }
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..color = ApexColors.borderBright
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.0
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = ApexColors.surfaceElevated
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeJoin = StrokeJoin.round,
    );

    // Start/finish tick.
    canvas.drawCircle(first, 3.0, Paint()..color = ApexColors.textPrimary);

    // AI rival dots.
    final aiColor = colorBlindSafe
        ? const Color(0xFFFFB74D)
        : ApexColors.textMuted;
    final aiPaint = Paint()..color = aiColor;
    for (final p in aiPositions) {
      canvas.drawCircle(toCanvas(p.dx, p.dy), 2.5, aiPaint);
    }

    // Player marker (diamond for high contrast & color-blind accessibility).
    final pl = toCanvas(playerX, playerZ);
    final playerColor = colorBlindSafe
        ? const Color(0xFF00E5FF)
        : ApexColors.primary;
    final diamond = Path()
      ..moveTo(pl.dx, pl.dy - 4.5)
      ..lineTo(pl.dx + 4.5, pl.dy)
      ..lineTo(pl.dx, pl.dy + 4.5)
      ..lineTo(pl.dx - 4.5, pl.dy)
      ..close();
    canvas.drawPath(diamond, Paint()..color = playerColor);
    canvas.drawPath(
      diamond,
      Paint()
        ..color = ApexColors.textPrimary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant _MinimapPainter oldDelegate) => true;
}