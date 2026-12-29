import 'dart:math' as math;

import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Universal 60 FPS behind-the-car 3D perspective racing renderer built on
/// pure Flutter Canvas (zero Impeller / Vulkan / `flutter_scene` dependency).
///
/// Projects real [SplineTrack] road ribbons, banking, elevation, alternating
/// kerbs, barriers, start gantry arch, biome scenery (palm trees, alpine pines,
/// glowing neon skyscrapers + overhead arches), 7 AI rival cars, and the
/// player's GT supercar driven by the exact same 120 Hz [VehiclePhysics].
class Arcade3dRaceView extends StatelessWidget {
  const Arcade3dRaceView({
    required this.frameTick,
    required this.track,
    required this.biome,
    required this.weather,
    required this.playerState,
    required this.playerPaintColor,
    required this.aiCars,
    required this.cameraMode,
    required this.reducedMotion,
    super.key,
  });

  final ValueListenable<int> frameTick;
  final SplineTrack track;
  final BiomeType biome;
  final WeatherType weather;
  final VehicleState playerState;
  final Color playerPaintColor;
  final List<VehiclePhysics> aiCars;
  final CameraMode cameraMode;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ValueListenableBuilder<int>(
        valueListenable: frameTick,
        builder: (BuildContext context, int tick, _) => CustomPaint(
          painter: _Arcade3dPainter(
            tick: tick,
            track: track,
            biome: biome,
            weather: weather,
            playerState: playerState,
            playerColor: playerPaintColor,
            aiCars: aiCars,
            cameraMode: cameraMode,
            reducedMotion: reducedMotion,
          ),
        ),
      ),
    );
  }
}

/// Reusable projected point container for zero-clutter road projection.
class _ProjPt {
  const _ProjPt(this.x, this.y, this.z, this.scale);
  final double x;
  final double y;
  final double z;
  final double scale;
}

class _DrawItem {
  const _DrawItem(this.depth, this.draw);
  final double depth;
  final void Function(Canvas canvas) draw;
}

class _Arcade3dPainter extends CustomPainter {
  const _Arcade3dPainter({
    required this.tick,
    required this.track,
    required this.biome,
    required this.weather,
    required this.playerState,
    required this.playerColor,
    required this.aiCars,
    required this.cameraMode,
    required this.reducedMotion,
  });

  static const int _drawSegments = 95;
  static const double _nearClip = 0.6;

  final int tick;
  final SplineTrack track;
  final BiomeType biome;
  final WeatherType weather;
  final VehicleState playerState;
  final Color playerColor;
  final List<VehiclePhysics> aiCars;
  final CameraMode cameraMode;
  final bool reducedMotion;

  @override
  void paint(Canvas canvas, Size size) {
    final samples = track.samples;
    final n = samples.length;
    if (n < 6 || size.width < 10 || size.height < 10) {
      canvas.drawRect(Offset.zero & size, Paint()..color = ApexColors.voidBg);
      return;
    }

    final palette = paletteForBiome(biome).withWeather(weather);
    final w = size.width;
    final h = size.height;
    final speedRatio = (playerState.speedKmh.abs() / 280.0).clamp(0.0, 1.0);
    final isHood = cameraMode == CameraMode.hood;
    final isCockpit = cameraMode == CameraMode.cockpitLite;

    // Camera basis in XZ derived from player car position & forward direction.
    final px = playerState.position.x;
    final py = playerState.position.y;
    final pz = playerState.position.z;
    var fx = playerState.forward.x;
    var fz = playerState.forward.z;
    final fLen = math.sqrt(fx * fx + fz * fz);
    if (fLen > 1e-4) {
      fx /= fLen;
      fz /= fLen;
    } else {
      fx = 0.0;
      fz = -1.0;
    }
    // Right vector in right-handed Y-up: right = forward × up = (-fz, 0, fx).
    final rx = -fz;
    final rz = fx;

    final camBack = isHood || isCockpit ? -0.35 : 6.4;
    final camHeight = isHood
        ? 1.15
        : isCockpit
        ? 1.05
        : 2.85;
    final camX = px - fx * camBack;
    final camY = py + camHeight;
    final camZ = pz - fz * camBack;

    // Subtle pitch offset so horizon feels crisp & exhilarating.
    final horizonY = isHood || isCockpit ? h * 0.44 : h * 0.40;
    final fovScale =
        (1.0 - speedRatio * 0.14 - (playerState.isBoosting ? 0.07 : 0.0));
    final focal = w * 0.56 * fovScale;
    final heading = math.atan2(fx, -fz);

    final shakeX = !reducedMotion && playerState.isBoosting
        ? math.sin(tick * 2.1) * 2.4
        : 0.0;
    final shakeY = !reducedMotion && playerState.isBoosting
        ? math.cos(tick * 2.7) * 1.6
        : 0.0;
    final centerX = w * 0.5 + shakeX;
    final baseHorizonY = horizonY + shakeY;

    _ProjPt? project(double wx, double wy, double wz) {
      final dx = wx - camX;
      final dy = wy - camY;
      final dz = wz - camZ;
      final depth = dx * fx + dz * fz;
      if (depth <= _nearClip) return null;
      final side = dx * rx + dz * rz;
      final inv = focal / depth;
      return _ProjPt(centerX + side * inv, baseHorizonY - dy * inv, depth, inv);
    }

    // 1. Sky + sun + scrolling biome skyline silhouette.
    _drawSky(canvas, size, baseHorizonY, heading, palette);

    // 2. Ground base fill below horizon.
    final groundColor = switch (biome) {
      BiomeType.coastal => const Color(0xFF0E2C45),
      BiomeType.mountain => const Color(0xFF1A2433),
      BiomeType.neonCity => const Color(0xFF0A0418),
    };
    canvas.drawRect(
      Rect.fromLTRB(0, baseHorizonY, w, h),
      Paint()..color = groundColor,
    );

    // Subtle biome terrain gradient for depth.
    final groundGlow = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(palette.fogHex).withValues(alpha: 0.52),
          groundColor,
          Color.lerp(groundColor, Colors.black, 0.45)!,
        ],
        stops: const <double>[0.0, 0.25, 1.0],
      ).createShader(Rect.fromLTRB(0, baseHorizonY, w, h));
    canvas.drawRect(Rect.fromLTRB(0, baseHorizonY, w, h), groundGlow);

    // 3. Find closest track sample and step forward.
    final startIdx = track.findClosestSampleIndex(px, pz);
    final fogColor = Color(palette.fogHex);
    final kerbA = Color(palette.kerbAHex);
    final kerbB = Color(palette.kerbBHex);
    final accent = Color(palette.accentHex);
    final roadBaseA = weather == WeatherType.rain
        ? const Color(0xFF192030)
        : const Color(0xFF201A2C);
    final roadBaseB = weather == WeatherType.rain
        ? const Color(0xFF131926)
        : const Color(0xFF171322);
    final barrierA = Color(palette.barrierHex);
    final barrierB = Color.lerp(barrierA, Colors.black, 0.30)!;
    final fogDist = weather == WeatherType.fog
        ? 110.0
        : weather == WeatherType.rain
        ? 190.0
        : 270.0;

    final props = <_DrawItem>[];

    // Draw road segments strictly back-to-front so hills occlude cleanly.
    for (var step = _drawSegments; step >= 0; step--) {
      final idxA = (startIdx + step) % n;
      final idxB = (startIdx + step + 1) % n;
      final sA = samples[idxA];
      final sB = samples[idxB];

      final hwA = sA.halfWidth;
      final hwB = sB.halfWidth;
      final rwA = sA.runoffWidth;
      final rwB = sB.runoffWidth;

      final pLA = project(
        sA.position.x - sA.right.x * hwA,
        sA.position.y,
        sA.position.z - sA.right.z * hwA,
      );
      final pRA = project(
        sA.position.x + sA.right.x * hwA,
        sA.position.y,
        sA.position.z + sA.right.z * hwA,
      );
      final pLB = project(
        sB.position.x - sB.right.x * hwB,
        sB.position.y,
        sB.position.z - sB.right.z * hwB,
      );
      final pRB = project(
        sB.position.x + sB.right.x * hwB,
        sB.position.y,
        sB.position.z + sB.right.z * hwB,
      );

      if (pLA == null || pRA == null || pLB == null || pRB == null) continue;
      if (pLA.y < -120 && pLB.y < -120) continue;
      if (pLA.y > h + 200 && pLB.y > h + 200) continue;

      final avgDepth = (pLA.z + pLB.z) * 0.5;
      final fogT = (avgDepth / fogDist).clamp(0.0, 1.0);
      final fogSmooth = fogT * fogT;
      final stripeEven = ((idxA ~/ 2) & 1) == 0;

      // Outer runoff shoulders.
      final pOutLA = project(
        sA.position.x - sA.right.x * (hwA + rwA),
        sA.position.y,
        sA.position.z - sA.right.z * (hwA + rwA),
      );
      final pOutRA = project(
        sA.position.x + sA.right.x * (hwA + rwA),
        sA.position.y,
        sA.position.z + sA.right.z * (hwA + rwA),
      );
      final pOutLB = project(
        sB.position.x - sB.right.x * (hwB + rwB),
        sB.position.y,
        sB.position.z - sB.right.z * (hwB + rwB),
      );
      final pOutRB = project(
        sB.position.x + sB.right.x * (hwB + rwB),
        sB.position.y,
        sB.position.z + sB.right.z * (hwB + rwB),
      );

      if (pOutLA != null &&
          pOutRA != null &&
          pOutLB != null &&
          pOutRB != null) {
        final runoffColor = Color.lerp(
          stripeEven ? const Color(0xFF282238) : const Color(0xFF1F1A2C),
          fogColor,
          fogSmooth,
        )!;
        _quad(canvas, pOutLA, pOutRA, pOutRB, pOutLB, runoffColor);

        // Side containment barriers.
        final pWallTopLA = project(
          sA.position.x - sA.right.x * (hwA + rwA),
          sA.position.y + 1.15,
          sA.position.z - sA.right.z * (hwA + rwA),
        );
        final pWallTopLB = project(
          sB.position.x - sB.right.x * (hwB + rwB),
          sB.position.y + 1.15,
          sB.position.z - sB.right.z * (hwB + rwB),
        );
        final pWallTopRA = project(
          sA.position.x + sA.right.x * (hwA + rwA),
          sA.position.y + 1.15,
          sA.position.z + sA.right.z * (hwA + rwA),
        );
        final pWallTopRB = project(
          sB.position.x + sB.right.x * (hwB + rwB),
          sB.position.y + 1.15,
          sB.position.z + sB.right.z * (hwB + rwB),
        );
        final wColor = Color.lerp(
          stripeEven ? barrierA : barrierB,
          fogColor,
          fogSmooth,
        )!;
        if (pWallTopLA != null && pWallTopLB != null) {
          _quad(canvas, pOutLA, pWallTopLA, pWallTopLB, pOutLB, wColor);
        }
        if (pWallTopRA != null && pWallTopRB != null) {
          _quad(canvas, pOutRA, pOutRB, pWallTopRB, pWallTopRA, wColor);
        }
        // Emissive rail line along barrier tops.
        final railColor = Color.lerp(
          stripeEven ? accent : barrierB,
          fogColor,
          fogSmooth * 0.85,
        )!;
        if (pWallTopLA != null && pWallTopLB != null && avgDepth < 180) {
          canvas.drawLine(
            Offset(pWallTopLA.x, pWallTopLA.y),
            Offset(pWallTopLB.x, pWallTopLB.y),
            Paint()
              ..color = railColor
              ..strokeWidth = (pWallTopLA.scale * 0.16).clamp(1.0, 4.0),
          );
        }
        if (pWallTopRA != null && pWallTopRB != null && avgDepth < 180) {
          canvas.drawLine(
            Offset(pWallTopRA.x, pWallTopRA.y),
            Offset(pWallTopRB.x, pWallTopRB.y),
            Paint()
              ..color = railColor
              ..strokeWidth = (pWallTopRA.scale * 0.16).clamp(1.0, 4.0),
          );
        }
      }

      // Alternating kerbs flanking the asphalt ribbon.
      const kerbW = 0.95;
      final pKLA = project(
        sA.position.x - sA.right.x * (hwA + kerbW),
        sA.position.y + 0.04,
        sA.position.z - sA.right.z * (hwA + kerbW),
      );
      final pKLB = project(
        sB.position.x - sB.right.x * (hwB + kerbW),
        sB.position.y + 0.04,
        sB.position.z - sB.right.z * (hwB + kerbW),
      );
      final pKRA = project(
        sA.position.x + sA.right.x * (hwA + kerbW),
        sA.position.y + 0.04,
        sA.position.z + sA.right.z * (hwA + kerbW),
      );
      final pKRB = project(
        sB.position.x + sB.right.x * (hwB + kerbW),
        sB.position.y + 0.04,
        sB.position.z + sB.right.z * (hwB + kerbW),
      );
      final kerbColor = Color.lerp(
        stripeEven ? kerbA : kerbB,
        fogColor,
        fogSmooth,
      )!;
      if (pKLA != null && pKLB != null) {
        _quad(canvas, pKLA, pLA, pLB, pKLB, kerbColor);
      }
      if (pKRA != null && pKRB != null) {
        _quad(canvas, pRA, pKRA, pKRB, pRB, kerbColor);
      }

      // Main banked asphalt deck.
      final roadColor = Color.lerp(
        stripeEven ? roadBaseA : roadBaseB,
        fogColor,
        fogSmooth,
      )!;
      _quad(canvas, pLA, pRA, pRB, pLB, roadColor);

      // Start/finish checkered stripe on sample 0..1.
      if (idxA == 0 || idxA == 1) {
        _drawStartBand(canvas, sA, sB, project, fogColor, fogSmooth);
      }

      // Dashed center racing stripe.
      if (stripeEven) {
        final pCA = project(sA.position.x, sA.position.y + 0.02, sA.position.z);
        final pCB = project(sB.position.x, sB.position.y + 0.02, sB.position.z);
        if (pCA != null && pCB != null) {
          canvas.drawLine(
            Offset(pCA.x, pCA.y),
            Offset(pCB.x, pCB.y),
            Paint()
              ..color = Color.lerp(
                Colors.white.withValues(alpha: 0.72),
                fogColor,
                fogSmooth,
              )!
              ..strokeWidth = (pCA.scale * 0.24).clamp(1.0, 6.0),
          );
        }
      }

      // Queue biome roadside props & start gantry for painter's depth sorting.
      if (idxA == 0) {
        final pGantryL = project(
          sA.position.x - sA.right.x * (hwA + rwA),
          sA.position.y,
          sA.position.z - sA.right.z * (hwA + rwA),
        );
        final pGantryR = project(
          sA.position.x + sA.right.x * (hwA + rwA),
          sA.position.y,
          sA.position.z + sA.right.z * (hwA + rwA),
        );
        final pTopL = project(
          sA.position.x - sA.right.x * (hwA + rwA),
          sA.position.y + 7.4,
          sA.position.z - sA.right.z * (hwA + rwA),
        );
        final pTopR = project(
          sA.position.x + sA.right.x * (hwA + rwA),
          sA.position.y + 7.4,
          sA.position.z + sA.right.z * (hwA + rwA),
        );
        if (pGantryL != null &&
            pGantryR != null &&
            pTopL != null &&
            pTopR != null) {
          props.add(
            _DrawItem(
              avgDepth,
              (Canvas c) =>
                  _drawStartGantry(c, pGantryL, pGantryR, pTopL, pTopR, accent),
            ),
          );
        }
      }

      if (idxA % 6 == 0) {
        for (final side in const <double>[-1.0, 1.0]) {
          final lat = side * (hwA + rwA + 3.6);
          final wx = sA.position.x + sA.right.x * lat;
          final wy = sA.position.y;
          final wz = sA.position.z + sA.right.z * lat;
          final base = project(wx, wy, wz);
          if (base != null && base.x > -180 && base.x < w + 180) {
            final depth = base.z;
            final alpha = (1.0 - (depth / fogDist)).clamp(0.15, 1.0);
            props.add(
              _DrawItem(
                depth,
                (Canvas c) =>
                    _drawBiomeProp(c, base, idxA, side, alpha, accent),
              ),
            );
          }
        }
      }

      // Neon City overhead glowing light arches every 24 samples.
      if (biome == BiomeType.neonCity && idxA > 0 && idxA % 24 == 0) {
        final pAL = project(
          sA.position.x - sA.right.x * (hwA + rwA),
          sA.position.y + 7.2,
          sA.position.z - sA.right.z * (hwA + rwA),
        );
        final pAR = project(
          sA.position.x + sA.right.x * (hwA + rwA),
          sA.position.y + 7.2,
          sA.position.z + sA.right.z * (hwA + rwA),
        );
        final pBL = project(
          sA.position.x - sA.right.x * (hwA + rwA),
          sA.position.y,
          sA.position.z - sA.right.z * (hwA + rwA),
        );
        final pBR = project(
          sA.position.x + sA.right.x * (hwA + rwA),
          sA.position.y,
          sA.position.z + sA.right.z * (hwA + rwA),
        );
        if (pAL != null && pAR != null && pBL != null && pBR != null) {
          final archColor = ((idxA ~/ 24).isEven)
              ? ApexColors.cyan
              : const Color(0xFFFF2E63);
          props.add(
            _DrawItem(
              avgDepth,
              (Canvas c) => _drawNeonArch(
                c,
                pBL,
                pBR,
                pAL,
                pAR,
                Color.lerp(archColor, fogColor, fogSmooth * 0.7)!,
              ),
            ),
          );
        }
      }
    }

    // 4. Queue AI cars for depth-sorted rendering.
    for (final ai in aiCars) {
      final s = ai.state;
      final pt = project(s.position.x, s.position.y - 0.35, s.position.z);
      if (pt != null && pt.z < fogDist && pt.x > -150 && pt.x < w + 150) {
        final col = Color(ai.spec.primaryHex);
        props.add(
          _DrawItem(
            pt.z,
            (Canvas c) => _drawCarRear(
              c,
              pt: pt,
              bodyColor: col,
              isBoosting: s.isBoosting,
              isBraking: s.brakeApplied > 0.1,
              isDrifting: s.isDrifting,
              isPlayer: false,
            ),
          ),
        );
      }
    }

    // Draw all sorted props + AI cars far-to-near.
    props.sort((_DrawItem a, _DrawItem b) => b.depth.compareTo(a.depth));
    for (final item in props) {
      item.draw(canvas);
    }

    // 5. Player car in chase mode (or cockpit dash frame).
    if (!isHood && !isCockpit) {
      final steerLean = -playerState.steerAngleRad * 26.0;
      final playerPt = _ProjPt(
        w * 0.5 + steerLean + shakeX,
        h * 0.84 + shakeY,
        camBack,
        focal / camBack,
      );
      _drawCarRear(
        canvas,
        pt: playerPt,
        bodyColor: playerColor,
        isBoosting: playerState.isBoosting,
        isBraking: playerState.brakeApplied > 0.1,
        isDrifting: playerState.isDrifting,
        isPlayer: true,
      );
    } else if (isCockpit) {
      _drawCockpitFrame(canvas, size);
    }

    // 6. Weather & high-speed screen FX.
    if (weather == WeatherType.rain) {
      _drawRain(canvas, size);
    }
    if (playerState.isBoosting || speedRatio > 0.68) {
      _drawSpeedLines(canvas, size, speedRatio);
    }
  }

  void _drawSky(
    Canvas canvas,
    Size size,
    double horizonY,
    double heading,
    BiomePalette palette,
  ) {
    final w = size.width;
    final skyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(palette.skyZenithHex),
          Color(palette.skyHorizonHex),
          Color(palette.fogHex),
        ],
        stops: const <double>[0.0, 0.72, 1.0],
      ).createShader(Rect.fromLTRB(0, 0, w, horizonY + 12));
    canvas.drawRect(Rect.fromLTRB(0, 0, w, horizonY + 12), skyPaint);

    // Scrolling retro sun / moon synced to car heading.
    final sunShift = ((heading / (math.pi * 2.0)) * w * 1.4) % (w * 1.2);
    final sunX = w * 0.5 - sunShift + (sunShift > w * 0.6 ? w * 1.2 : 0);
    final sunR = math.min(w, size.height) * 0.14;
    final sunCenter = Offset(sunX, horizonY - sunR * 0.35);
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, w, horizonY));
    canvas.drawCircle(
      sunCenter,
      sunR,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: biome == BiomeType.neonCity
              ? const <Color>[
                  ApexColors.acid,
                  ApexColors.accent,
                  ApexColors.primary,
                ]
              : <Color>[
                  Color(palette.sunHex),
                  Color(palette.accentHex).withValues(alpha: 0.7),
                ],
        ).createShader(Rect.fromCircle(center: sunCenter, radius: sunR)),
    );

    // Distant biome parallax silhouette along the horizon.
    final silOffset = (heading * 140.0) % w;
    final silColor = switch (biome) {
      BiomeType.coastal => const Color(0xFF143554),
      BiomeType.mountain => const Color(0xFF1B2436),
      BiomeType.neonCity => const Color(0xFF120726),
    };
    final silPaint = Paint()..color = silColor;
    if (biome == BiomeType.neonCity) {
      for (var i = -1; i < 22; i++) {
        final bx = (i * 58.0 - (silOffset % 58.0));
        final bh = 22.0 + ((i * 37).abs() % 56);
        canvas.drawRect(Rect.fromLTWH(bx, horizonY - bh, 46, bh), silPaint);
      }
    } else if (biome == BiomeType.mountain) {
      final path = Path()..moveTo(0, horizonY);
      for (var x = 0.0; x <= w + 60; x += 48) {
        final peak = 26.0 + math.sin((x + silOffset) * 0.018) * 32.0;
        path.lineTo(x, horizonY - peak.abs() - 10);
      }
      path
        ..lineTo(w, horizonY)
        ..close();
      canvas.drawPath(path, silPaint);
    } else {
      // Coastal sparkling horizon line.
      canvas.drawRect(
        Rect.fromLTRB(0, horizonY - 6, w, horizonY),
        Paint()..color = ApexColors.cyan.withValues(alpha: 0.35),
      );
    }
    canvas.restore();
  }

  void _quad(
    Canvas canvas,
    _ProjPt a,
    _ProjPt b,
    _ProjPt c,
    _ProjPt d,
    Color color,
  ) {
    final path = Path()
      ..moveTo(a.x, a.y)
      ..lineTo(b.x, b.y)
      ..lineTo(c.x, c.y)
      ..lineTo(d.x, d.y)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _drawStartBand(
    Canvas canvas,
    TrackSample sA,
    TrackSample sB,
    _ProjPt? Function(double, double, double) project,
    Color fogColor,
    double fogSmooth,
  ) {
    const cols = 8;
    for (var c = 0; c < cols; c++) {
      final t0 = -1.0 + (c / cols) * 2.0;
      final t1 = -1.0 + ((c + 1) / cols) * 2.0;
      final p0 = project(
        sA.position.x + sA.right.x * sA.halfWidth * t0,
        sA.position.y + 0.03,
        sA.position.z + sA.right.z * sA.halfWidth * t0,
      );
      final p1 = project(
        sA.position.x + sA.right.x * sA.halfWidth * t1,
        sA.position.y + 0.03,
        sA.position.z + sA.right.z * sA.halfWidth * t1,
      );
      final p2 = project(
        sB.position.x + sB.right.x * sB.halfWidth * t1,
        sB.position.y + 0.03,
        sB.position.z + sB.right.z * sB.halfWidth * t1,
      );
      final p3 = project(
        sB.position.x + sB.right.x * sB.halfWidth * t0,
        sB.position.y + 0.03,
        sB.position.z + sB.right.z * sB.halfWidth * t0,
      );
      if (p0 != null && p1 != null && p2 != null && p3 != null) {
        final col = Color.lerp(
          c.isEven ? Colors.white : const Color(0xFF0A0612),
          fogColor,
          fogSmooth,
        )!;
        _quad(canvas, p0, p1, p2, p3, col);
      }
    }
  }

  void _drawStartGantry(
    Canvas canvas,
    _ProjPt bl,
    _ProjPt br,
    _ProjPt tl,
    _ProjPt tr,
    Color accent,
  ) {
    final w = (bl.scale * 0.85).clamp(2.0, 26.0);
    final pillarPaint = Paint()
      ..color = const Color(0xFF1F1A30)
      ..strokeWidth = w;
    canvas.drawLine(Offset(bl.x, bl.y), Offset(tl.x, tl.y), pillarPaint);
    canvas.drawLine(Offset(br.x, br.y), Offset(tr.x, tr.y), pillarPaint);
    final beamW = (tl.scale * 1.45).clamp(4.0, 38.0);
    canvas.drawLine(
      Offset(tl.x, tl.y),
      Offset(tr.x, tr.y),
      Paint()
        ..color = const Color(0xFF150E24)
        ..strokeWidth = beamW,
    );
    canvas.drawLine(
      Offset(tl.x, tl.y),
      Offset(tr.x, tr.y),
      Paint()
        ..color = ApexColors.acid
        ..strokeWidth = (beamW * 0.25).clamp(1.5, 6.0),
    );
  }

  void _drawNeonArch(
    Canvas canvas,
    _ProjPt bl,
    _ProjPt br,
    _ProjPt tl,
    _ProjPt tr,
    Color color,
  ) {
    final stroke = (bl.scale * 0.36).clamp(1.2, 8.0);
    final p = Paint()
      ..color = color
      ..strokeWidth = stroke;
    canvas.drawLine(Offset(bl.x, bl.y), Offset(tl.x, tl.y), p);
    canvas.drawLine(Offset(br.x, br.y), Offset(tr.x, tr.y), p);
    canvas.drawLine(Offset(tl.x, tl.y), Offset(tr.x, tr.y), p);
  }

  void _drawBiomeProp(
    Canvas canvas,
    _ProjPt base,
    int idx,
    double side,
    double alpha,
    Color accent,
  ) {
    final s = base.scale;
    if (biome == BiomeType.neonCity) {
      // Glowing cyber tower block.
      final tw = (s * 7.2).clamp(3.0, 140.0);
      final th = (s * (20.0 + (idx % 3) * 10.0)).clamp(8.0, 340.0);
      final rect = Rect.fromLTWH(base.x - tw * 0.5, base.y - th, tw, th);
      canvas.drawRect(
        rect,
        Paint()..color = const Color(0xFF140C29).withValues(alpha: alpha),
      );
      canvas.drawRect(
        Rect.fromLTWH(
          side < 0 ? rect.right - tw * 0.14 : rect.left,
          rect.top + th * 0.18,
          (tw * 0.14).clamp(1.5, 10.0),
          th * 0.62,
        ),
        Paint()
          ..color = (idx % 12 == 0 ? ApexColors.cyan : const Color(0xFFFF2E63))
              .withValues(alpha: alpha * 0.85),
      );
    } else if (biome == BiomeType.mountain) {
      // Snow-dusted pine tree.
      final th = (s * 8.2).clamp(6.0, 180.0);
      final tw = th * 0.42;
      final tree = Path()
        ..moveTo(base.x, base.y - th)
        ..lineTo(base.x - tw * 0.5, base.y - th * 0.12)
        ..lineTo(base.x + tw * 0.5, base.y - th * 0.12)
        ..close();
      canvas.drawPath(
        tree,
        Paint()..color = const Color(0xFF1C4736).withValues(alpha: alpha),
      );
      canvas.drawLine(
        Offset(base.x, base.y - th * 0.12),
        Offset(base.x, base.y),
        Paint()
          ..color = const Color(0xFF4A3326).withValues(alpha: alpha)
          ..strokeWidth = (s * 0.5).clamp(1.0, 10.0),
      );
    } else {
      // Coastal palm tree or glowing lamp post.
      final th = (s * 7.8).clamp(6.0, 165.0);
      canvas.drawLine(
        Offset(base.x, base.y),
        Offset(base.x + side * th * 0.12, base.y - th),
        Paint()
          ..color = const Color(0xFF6B4F35).withValues(alpha: alpha)
          ..strokeWidth = (s * 0.45).clamp(1.0, 10.0),
      );
      final topX = base.x + side * th * 0.12;
      final topY = base.y - th;
      final frondPaint = Paint()
        ..color = const Color(0xFF288A4E).withValues(alpha: alpha)
        ..strokeWidth = (s * 0.42).clamp(1.2, 8.0);
      for (var i = -2; i <= 2; i++) {
        canvas.drawLine(
          Offset(topX, topY),
          Offset(topX + i * th * 0.22, topY + (i.abs() * 0.08 + 0.08) * th),
          frondPaint,
        );
      }
    }
  }

  void _drawCarRear(
    Canvas canvas, {
    required _ProjPt pt,
    required Color bodyColor,
    required bool isBoosting,
    required bool isBraking,
    required bool isDrifting,
    required bool isPlayer,
  }) {
    final s = isPlayer ? (pt.scale * 1.15) : pt.scale;
    final cw = (s * 2.05).clamp(8.0, 260.0);
    final ch = cw * 0.56;
    final cx = pt.x;
    final botY = pt.y;

    // Ground contact shadow.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, botY + ch * 0.04),
        width: cw * 1.12,
        height: ch * 0.26,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.62),
    );

    // Wide rear tyres.
    final tyrePaint = Paint()..color = const Color(0xFF0A0A0D);
    final tyreW = cw * 0.21;
    final tyreH = ch * 0.42;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - cw * 0.50, botY - tyreH * 0.85, tyreW, tyreH),
        Radius.circular(tyreW * 0.22),
      ),
      tyrePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          cx + cw * 0.50 - tyreW,
          botY - tyreH * 0.85,
          tyreW,
          tyreH,
        ),
        Radius.circular(tyreW * 0.22),
      ),
      tyrePaint,
    );

    // Lower chassis body.
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - cw * 0.48, botY - ch * 0.72, cw * 0.96, ch * 0.58),
      Radius.circular(ch * 0.18),
    );
    final shadeDark = Color.lerp(bodyColor, Colors.black, 0.42)!;
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[bodyColor, shadeDark],
        ).createShader(bodyRect.outerRect),
    );

    // Greenhouse cabin / rear glass.
    final cab = Path()
      ..moveTo(cx - cw * 0.34, botY - ch * 0.68)
      ..lineTo(cx - cw * 0.24, botY - ch * 1.06)
      ..lineTo(cx + cw * 0.24, botY - ch * 1.06)
      ..lineTo(cx + cw * 0.34, botY - ch * 0.68)
      ..close();
    canvas.drawPath(cab, Paint()..color = const Color(0xFF140D28));
    canvas.drawPath(
      cab,
      Paint()
        ..color = ApexColors.cyan.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Rear GT wing.
    canvas.drawRect(
      Rect.fromLTWH(cx - cw * 0.49, botY - ch * 0.92, cw * 0.98, ch * 0.10),
      Paint()..color = const Color(0xFF181129),
    );

    // Taillight glow strip + brake flare.
    final tailColor = isBraking ? const Color(0xFFFF1744) : ApexColors.accent;
    final tailH = ch * (isBraking ? 0.15 : 0.10);
    final tailPaint = Paint()..color = tailColor;
    canvas.drawRect(
      Rect.fromLTWH(cx - cw * 0.44, botY - ch * 0.56, cw * 0.26, tailH),
      tailPaint,
    );
    canvas.drawRect(
      Rect.fromLTWH(cx + cw * 0.18, botY - ch * 0.56, cw * 0.26, tailH),
      tailPaint,
    );

    // Twin nitro exhaust flames when boosting.
    if (isBoosting) {
      final pulse = 0.85 + (tick.isEven ? 0.35 : 0.0);
      final flameR = cw * 0.12 * pulse;
      for (final ox in <double>[-cw * 0.20, cw * 0.20]) {
        canvas.drawCircle(
          Offset(cx + ox, botY - ch * 0.24),
          flameR,
          Paint()..color = ApexColors.cyan.withValues(alpha: 0.88),
        );
        canvas.drawCircle(
          Offset(cx + ox, botY - ch * 0.24),
          flameR * 0.52,
          Paint()..color = ApexColors.acid,
        );
      }
    }

    // Drift tyre smoke puffs.
    if (isDrifting && cw > 30) {
      final smokePaint = Paint()..color = Colors.white.withValues(alpha: 0.26);
      final jitter = (tick % 5) * 2.0;
      canvas.drawCircle(
        Offset(cx - cw * 0.46 - jitter, botY - ch * 0.05),
        cw * 0.11,
        smokePaint,
      );
      canvas.drawCircle(
        Offset(cx + cw * 0.46 + jitter, botY - ch * 0.05),
        cw * 0.11,
        smokePaint,
      );
    }

    // Crisp rim outline on player car.
    if (isPlayer) {
      canvas.drawRRect(
        bodyRect,
        Paint()
          ..color = ApexColors.acid.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
  }

  void _drawCockpitFrame(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0xFF0A0514);
    canvas.drawRect(
      Rect.fromLTWH(0, size.height * 0.78, size.width, size.height * 0.22),
      p,
    );
    final pillar = Paint()
      ..color = const Color(0xFF140C24)
      ..strokeWidth = 14;
    canvas.drawLine(
      Offset(size.width * 0.04, size.height * 0.78),
      Offset(size.width * 0.14, 0),
      pillar,
    );
    canvas.drawLine(
      Offset(size.width * 0.96, size.height * 0.78),
      Offset(size.width * 0.86, 0),
      pillar,
    );
  }

  void _drawRain(Canvas canvas, Size size) {
    final rainPaint = Paint()
      ..color = const Color(0xFFBCE6FF).withValues(alpha: 0.30)
      ..strokeWidth = 1.2;
    final off = (tick * 31.0) % size.height;
    for (var i = 0; i < 42; i++) {
      final x = ((i * 89 + tick * 9) % size.width.toInt()).toDouble();
      final y = (i * 113 + off) % size.height;
      canvas.drawLine(Offset(x, y), Offset(x - 6, y + 26), rainPaint);
    }
  }

  void _drawSpeedLines(Canvas canvas, Size size, double speedRatio) {
    final alpha = playerState.isBoosting
        ? 0.34
        : ((speedRatio - 0.68) * 0.9).clamp(0.0, 0.28);
    final paint = Paint()
      ..color = (playerState.isBoosting ? ApexColors.cyan : ApexColors.acid)
          .withValues(alpha: alpha)
      ..strokeWidth = 1.6;
    final cx = size.width * 0.5;
    final cy = size.height * 0.44;
    for (var i = 0; i < 12; i++) {
      final a = (i / 12) * math.pi * 2.0 + (tick * 0.09);
      final r1 = size.shortestSide * 0.36;
      final r2 = size.longestSide * 0.66;
      canvas.drawLine(
        Offset(cx + math.cos(a) * r1, cy + math.sin(a) * r1),
        Offset(cx + math.cos(a) * r2, cy + math.sin(a) * r2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Arcade3dPainter oldDelegate) => true;
}
