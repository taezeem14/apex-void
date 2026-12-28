import 'dart:math' as math;

import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Playable 60 FPS neon-arcade 2D follow-camera canvas renderer.
///
/// Driven by the exact same 120 Hz [VehiclePhysics], [AiField], and
/// [SplineTrack] simulation as the 3D `RaceScene`, guaranteeing zero white
/// screens on Android 9 devices whose GPU driver breaks Flutter GPU / Impeller.
class Arcade2dRaceView extends StatelessWidget {
  const Arcade2dRaceView({
    required this.frameTick,
    required this.track,
    required this.biome,
    required this.weather,
    required this.playerState,
    required this.playerSpec,
    required this.playerPaintColor,
    required this.aiCars,
    required this.reducedMotion,
    super.key,
  });

  final ValueListenable<int> frameTick;
  final SplineTrack track;
  final BiomeType biome;
  final WeatherType weather;
  final VehicleState playerState;
  final VehicleSpec playerSpec;
  final Color playerPaintColor;
  final List<VehiclePhysics> aiCars;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ValueListenableBuilder<int>(
        valueListenable: frameTick,
        builder: (BuildContext context, int tick, _) => CustomPaint(
          painter: _Arcade2dPainter(
            tick: tick,
            track: track,
            biome: biome,
            weather: weather,
            playerState: playerState,
            playerColor: playerPaintColor,
            aiCars: aiCars,
            reducedMotion: reducedMotion,
          ),
        ),
      ),
    );
  }
}

class _Arcade2dPainter extends CustomPainter {
  const _Arcade2dPainter({
    required this.tick,
    required this.track,
    required this.biome,
    required this.weather,
    required this.playerState,
    required this.playerColor,
    required this.aiCars,
    required this.reducedMotion,
  });

  final int tick;
  final SplineTrack track;
  final BiomeType biome;
  final WeatherType weather;
  final VehicleState playerState;
  final Color playerColor;
  final List<VehiclePhysics> aiCars;
  final bool reducedMotion;

  @override
  void paint(Canvas canvas, Size size) {
    final samples = track.samples;
    if (samples.length < 4) {
      canvas.drawRect(Offset.zero & size, Paint()..color = ApexColors.voidBg);
      return;
    }

    final palette = paletteForBiome(biome).withWeather(weather);
    final bgColor = switch (biome) {
      BiomeType.coastal => const Color(0xFF0A2438),
      BiomeType.mountain => const Color(0xFF141B29),
      BiomeType.neonCity => const Color(0xFF070212),
    };
    final kerbA = Color(palette.kerbAHex);
    final kerbB = Color(palette.kerbBHex);
    final accent = Color(palette.accentHex);

    canvas.drawRect(Offset.zero & size, Paint()..color = bgColor);

    final speedRatio = (playerState.speedKmh.abs() / 260.0).clamp(0.0, 1.0);
    // Slightly zoomed out at top speed for thrilling arcade readability.
    final pixelsPerMeter =
        (size.shortestSide / 62.0) * (1.0 - speedRatio * 0.24);

    // Heading in XZ plane matching VehicleState.forward.
    final fx = playerState.forward.x;
    final fz = playerState.forward.z;
    final heading = math.atan2(fx, -fz);

    final anchorX = size.width * 0.5;
    final anchorY = size.height * 0.64;

    canvas.save();
    canvas.translate(anchorX, anchorY);
    if (!reducedMotion && playerState.isBoosting) {
      final jx = math.sin(tick * 1.9) * 2.2;
      final jy = math.cos(tick * 2.3) * 1.8;
      canvas.translate(jx, jy);
    }
    canvas.rotate(-heading);
    canvas.scale(pixelsPerMeter, pixelsPerMeter);
    canvas.translate(-playerState.position.x, -playerState.position.z);

    // Subtle world grid for crisp speed sensation.
    _drawWorldGrid(
      canvas,
      playerState.position.x,
      playerState.position.z,
      accent,
    );

    // Outer barrier / runoff ribbon.
    final roadPath = Path();
    final first = samples.first.position;
    roadPath.moveTo(first.x, first.z);
    for (var i = 1; i < samples.length; i++) {
      final p = samples[i].position;
      roadPath.lineTo(p.x, p.z);
    }
    roadPath.close();

    final roadWidth = samples.first.halfWidth * 2.0;
    final barrierWidth = roadWidth + samples.first.runoffWidth * 2.0 + 1.8;

    // Barrier glow.
    canvas.drawPath(
      roadPath,
      Paint()
        ..color = accent.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = barrierWidth + 1.4
        ..strokeJoin = StrokeJoin.round,
    );
    // Runoff apron.
    canvas.drawPath(
      roadPath,
      Paint()
        ..color = const Color(0xFF1E1A2B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = barrierWidth
        ..strokeJoin = StrokeJoin.round,
    );
    // Alternating neon kerb outline (solid dark + dashed light).
    canvas.drawPath(
      roadPath,
      Paint()
        ..color = kerbA
        ..style = PaintingStyle.stroke
        ..strokeWidth = roadWidth + 1.9
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      roadPath,
      Paint()
        ..color = kerbB.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = roadWidth + 1.1
        ..strokeJoin = StrokeJoin.round,
    );
    // Dark asphalt deck.
    canvas.drawPath(
      roadPath,
      Paint()
        ..color = weather == WeatherType.rain
            ? const Color(0xFF131826)
            : const Color(0xFF1A1624)
        ..style = PaintingStyle.stroke
        ..strokeWidth = roadWidth
        ..strokeJoin = StrokeJoin.round,
    );

    // Center dashed racing line & kerb stripes around the track.
    final dashPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.34)
      ..strokeWidth = 0.26;
    for (var i = 0; i < samples.length; i += 4) {
      final a = samples[i];
      final b = samples[(i + 2) % samples.length];
      canvas.drawLine(
        Offset(a.position.x, a.position.z),
        Offset(b.position.x, b.position.z),
        dashPaint,
      );
      // Alternating kerb stripes.
      if ((i ~/ 4).isEven) {
        for (final side in const <double>[-1.0, 1.0]) {
          final lat = side * (a.halfWidth + 0.45);
          canvas.drawLine(
            Offset(
              a.position.x + a.right.x * lat,
              a.position.z + a.right.z * lat,
            ),
            Offset(
              b.position.x + b.right.x * lat,
              b.position.z + b.right.z * lat,
            ),
            Paint()
              ..color = kerbA
              ..strokeWidth = 0.9,
          );
        }
      }
    }

    // Checkered start/finish line across sample 0.
    _drawStartLine(canvas, samples.first);

    // AI cars.
    for (final ai in aiCars) {
      _drawCar(
        canvas,
        state: ai.state,
        bodyColor: Color(ai.spec.primaryHex),
        isPlayer: false,
      );
    }

    // Player car rendered on top with headlights and boost plumes.
    _drawCar(
      canvas,
      state: playerState,
      bodyColor: playerColor,
      isPlayer: true,
    );

    canvas.restore();

    // Weather overlays in screen space.
    if (weather == WeatherType.rain) {
      _drawRainOverlay(canvas, size);
    } else if (weather == WeatherType.fog) {
      final fog = Paint()
        ..shader = RadialGradient(
          radius: 0.85,
          colors: <Color>[
            Colors.transparent,
            const Color(0xFF9EB4C8).withValues(alpha: 0.38),
          ],
        ).createShader(Offset.zero & size);
      canvas.drawRect(Offset.zero & size, fog);
    }

    // High-speed vignette lines when boosting.
    if (playerState.isBoosting || speedRatio > 0.72) {
      final lineAlpha = playerState.isBoosting ? 0.35 : (speedRatio - 0.72);
      final streakPaint = Paint()
        ..color =
            (playerState.isBoosting ? ApexColors.cyan : ApexColors.primary)
                .withValues(alpha: lineAlpha)
        ..strokeWidth = 1.6;
      for (var i = 0; i < 10; i++) {
        final angle = (i / 10) * math.pi * 2.0 + (tick * 0.08);
        final r1 = size.shortestSide * 0.38;
        final r2 = size.longestSide * 0.62;
        canvas.drawLine(
          Offset(
            size.width * 0.5 + math.cos(angle) * r1,
            size.height * 0.5 + math.sin(angle) * r1,
          ),
          Offset(
            size.width * 0.5 + math.cos(angle) * r2,
            size.height * 0.5 + math.sin(angle) * r2,
          ),
          streakPaint,
        );
      }
    }
  }

  void _drawWorldGrid(Canvas canvas, double px, double pz, Color accent) {
    const step = 16.0;
    const span = 128.0;
    final startX = (px / step).floor() * step - span;
    final startZ = (pz / step).floor() * step - span;
    final paint = Paint()
      ..color = accent.withValues(
        alpha: biome == BiomeType.neonCity ? 0.14 : 0.07,
      )
      ..strokeWidth = 0.18;

    for (var x = startX; x <= px + span; x += step) {
      canvas.drawLine(Offset(x, pz - span), Offset(x, pz + span), paint);
    }
    for (var z = startZ; z <= pz + span; z += step) {
      canvas.drawLine(Offset(px - span, z), Offset(px + span, z), paint);
    }
  }

  void _drawStartLine(Canvas canvas, TrackSample s) {
    const cols = 10;
    final width = s.halfWidth * 2.0;
    final tile = width / cols;
    final angle = math.atan2(s.right.z, s.right.x);
    canvas.save();
    canvas.translate(s.position.x, s.position.z);
    canvas.rotate(angle);
    for (var r = 0; r < 2; r++) {
      for (var c = 0; c < cols; c++) {
        final white = (r + c).isEven;
        canvas.drawRect(
          Rect.fromLTWH(
            -width * 0.5 + c * tile,
            (r - 1) * tile * 0.65,
            tile,
            tile * 0.65,
          ),
          Paint()..color = white ? Colors.white : const Color(0xFF0A0612),
        );
      }
    }
    canvas.restore();
  }

  void _drawCar(
    Canvas canvas, {
    required VehicleState state,
    required Color bodyColor,
    required bool isPlayer,
  }) {
    final carAngle = math.atan2(state.forward.x, -state.forward.z);
    canvas.save();
    canvas.translate(state.position.x, state.position.z);
    canvas.rotate(carAngle);

    const w = 2.05;
    const l = 4.45;

    // Headlight cones for player in neon/rain/fog or subtle for all cars.
    if (isPlayer ||
        biome == BiomeType.neonCity ||
        weather != WeatherType.clear) {
      final cone = Path()
        ..moveTo(-w * 0.36, -l * 0.45)
        ..lineTo(-w * 1.45, -l * 3.8)
        ..lineTo(w * 1.45, -l * 3.8)
        ..lineTo(w * 0.36, -l * 0.45)
        ..close();
      canvas.drawPath(
        cone,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: <Color>[
              const Color(0xFFE0FAFF).withValues(alpha: isPlayer ? 0.30 : 0.14),
              Colors.transparent,
            ],
          ).createShader(cone.getBounds()),
      );
    }

    // Twin neon nitro flames when boosting.
    if (state.isBoosting) {
      final flameLen = 1.6 + (tick.isEven ? 0.9 : 0.25);
      for (final sx in const <double>[-0.36, 0.36]) {
        canvas.drawOval(
          Rect.fromLTWH(sx - 0.24, l * 0.46, 0.48, flameLen),
          Paint()..color = ApexColors.cyan.withValues(alpha: 0.9),
        );
      }
    }

    // Contact shadow.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-w * 0.56, -l * 0.46, w * 1.12, l * 1.02),
        const Radius.circular(0.45),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.55),
    );

    // Tyres.
    final tyrePaint = Paint()..color = const Color(0xFF0A0A0D);
    for (final tx in const <double>[-w * 0.53, w * 0.37]) {
      canvas.drawRect(Rect.fromLTWH(tx, -l * 0.36, 0.32, 0.85), tyrePaint);
      canvas.drawRect(Rect.fromLTWH(tx, l * 0.16, 0.32, 0.85), tyrePaint);
    }

    // Car body.
    final bodyRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-w * 0.5, -l * 0.5, w, l),
      const Radius.circular(0.42),
    );
    canvas.drawRRect(bodyRect, Paint()..color = bodyColor);

    // Center racing stripe.
    canvas.drawRect(
      const Rect.fromLTWH(-0.18, -l * 0.48, 0.36, l * 0.96),
      Paint()..color = Colors.white.withValues(alpha: 0.45),
    );

    // Windshield canopy.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-w * 0.36, -l * 0.18, w * 0.72, l * 0.42),
        const Radius.circular(0.28),
      ),
      Paint()..color = const Color(0xFF0D081B),
    );

    // Rear wing.
    canvas.drawRect(
      const Rect.fromLTWH(-w * 0.54, l * 0.38, w * 1.08, 0.30),
      Paint()..color = const Color(0xFF1A1428),
    );

    // Brake glow lights.
    final tailColor = state.brakeApplied > 0.1
        ? const Color(0xFFFF1744)
        : const Color(0xAAFF335C);
    canvas.drawRect(
      const Rect.fromLTWH(-w * 0.42, l * 0.44, 0.46, 0.18),
      Paint()..color = tailColor,
    );
    canvas.drawRect(
      const Rect.fromLTWH(w * 0.42 - 0.46, l * 0.44, 0.46, 0.18),
      Paint()..color = tailColor,
    );

    // Player highlight ring for effortless visual tracking in packs.
    if (isPlayer) {
      canvas.drawRRect(
        bodyRect,
        Paint()
          ..color = ApexColors.acid.withValues(alpha: 0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.14,
      );
    }

    canvas.restore();
  }

  void _drawRainOverlay(Canvas canvas, Size size) {
    final rainPaint = Paint()
      ..color = const Color(0xFFBCE6FF).withValues(alpha: 0.28)
      ..strokeWidth = 1.1;
    final offset = (tick * 27.0) % size.height;
    for (var i = 0; i < 36; i++) {
      final x = ((i * 97 + tick * 7) % size.width.toInt()).toDouble();
      final y = ((i * 131 + offset) % size.height);
      canvas.drawLine(Offset(x, y), Offset(x - 6, y + 22), rainPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _Arcade2dPainter oldDelegate) => true;
}
