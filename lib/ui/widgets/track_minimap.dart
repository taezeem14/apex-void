import 'dart:math' as math;

import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter/material.dart';

/// Compact *SuperTuxKart* / *HexGL*-inspired minimap with glowing spline loop,
/// rival pips, and directional player chevron arrow.
class TrackMinimap extends StatelessWidget {
  const TrackMinimap({
    required this.track,
    required this.playerState,
    required this.aiStates,
    this.colorBlindSafe = false,
    this.size = 104.0,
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
        color: ApexColors.voidBg.withValues(alpha: 0.78),
        borderColor: ApexColors.cyan.withValues(alpha: 0.65),
        cut: ApexMetrics.cutSmall,
      ),
      padding: const EdgeInsets.all(8),
      child: CustomPaint(
        painter: _MinimapPainter(
          track: track,
          playerX: playerState.position.x,
          playerZ: playerState.position.z,
          playerHeading: math.atan2(
            playerState.forward.x,
            -playerState.forward.z,
          ),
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
    required this.playerHeading,
    required this.aiPositions,
    required this.colorBlindSafe,
  });

  final SplineTrack track;
  final double playerX;
  final double playerZ;
  final double playerHeading;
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
    final scale = math.min(size.width / spanX, size.height / spanZ) * 0.88;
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

    // Outer glow stroke.
    canvas.drawPath(
      path,
      Paint()
        ..color = ApexColors.cyan.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.0
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = ApexColors.primary.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeJoin = StrokeJoin.round,
    );

    // Start/finish marker.
    canvas.drawCircle(first, 3.0, Paint()..color = Colors.white);

    // AI rival dots.
    final aiPaint = Paint()
      ..color = colorBlindSafe ? ApexColors.amber : ApexColors.accent;
    for (final p in aiPositions) {
      canvas.drawCircle(toCanvas(p.dx, p.dy), 2.4, aiPaint);
    }

    // Directional player arrow.
    final pl = toCanvas(playerX, playerZ);
    canvas.save();
    canvas.translate(pl.dx, pl.dy);
    canvas.rotate(playerHeading);
    final arrow = Path()
      ..moveTo(0, -5.5)
      ..lineTo(4.2, 4.0)
      ..lineTo(0, 1.8)
      ..lineTo(-4.2, 4.0)
      ..close();
    canvas.drawPath(
      arrow,
      Paint()..color = colorBlindSafe ? ApexColors.cyan : ApexColors.acid,
    );
    canvas.drawPath(
      arrow,
      Paint()
        ..color = ApexColors.voidBg
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MinimapPainter oldDelegate) => true;
}
