import 'dart:math' as math;

import 'package:apex_void/vehicle/vehicle.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

bool _segmentsIntersectXZ(
  double ax,
  double az,
  double bx,
  double bz,
  double cx,
  double cz,
  double dx,
  double dz,
) {
  final o1 = (bx - ax) * (cz - az) - (bz - az) * (cx - ax);
  final o2 = (bx - ax) * (dz - az) - (bz - az) * (dx - ax);
  final o3 = (dx - cx) * (az - cz) - (dz - cz) * (ax - cx);
  final o4 = (dx - cx) * (bz - cz) - (dz - cz) * (bx - cx);
  return (o1 > 0.0) != (o2 > 0.0) && (o3 > 0.0) != (o4 > 0.0);
}

void _expectFiniteVec3(vm.Vector3 v, String label) {
  expect(v.x.isFinite, isTrue, reason: '$label.x must be finite');
  expect(v.y.isFinite, isTrue, reason: '$label.y must be finite');
  expect(v.z.isFinite, isTrue, reason: '$label.z must be finite');
}

void main() {
  group('weatherGripMultiplier', () {
    test('rain has lower grip than clear weather and all values are valid', () {
      final clearGrip = weatherGripMultiplier(WeatherType.clear);
      final fogGrip = weatherGripMultiplier(WeatherType.fog);
      final rainGrip = weatherGripMultiplier(WeatherType.rain);

      expect(rainGrip, lessThan(clearGrip));
      expect(fogGrip, inInclusiveRange(rainGrip, clearGrip));
      expect(rainGrip, greaterThan(0.0));
      expect(clearGrip.isFinite, isTrue);
      expect(fogGrip.isFinite, isTrue);
      expect(rainGrip.isFinite, isTrue);
    });
  });

  group('SplineTrack.generate', () {
    test('same seed produces identical coordinates and totalLength', () {
      const config = TrackGenerationConfig(
        seed: 20260420,
        biome: BiomeType.coastal,
      );
      final trackA = SplineTrack.generate(config);
      final trackB = SplineTrack.generate(config);

      expect(trackA.totalLength, equals(trackB.totalLength));
      expect(trackA.samples.length, equals(trackB.samples.length));
      expect(trackA.checkpointIndices, equals(trackB.checkpointIndices));
      expect(trackA.sectorIndices, equals(trackB.sectorIndices));

      for (var i = 0; i < trackA.samples.length; i++) {
        final a = trackA.samples[i].position;
        final b = trackB.samples[i].position;
        expect(a.x, equals(b.x), reason: 'mismatch at sample $i x');
        expect(a.y, equals(b.y), reason: 'mismatch at sample $i y');
        expect(a.z, equals(b.z), reason: 'mismatch at sample $i z');
      }
    });

    test('different seeds produce distinct tracks', () {
      final trackA = SplineTrack.generate(
        const TrackGenerationConfig(seed: 1001, biome: BiomeType.mountain),
      );
      final trackB = SplineTrack.generate(
        const TrackGenerationConfig(seed: 2002, biome: BiomeType.mountain),
      );

      var maxDelta = 0.0;
      final count = math.min(trackA.samples.length, trackB.samples.length);
      for (var i = 0; i < count; i++) {
        final delta = trackA.samples[i].position.distanceTo(
          trackB.samples[i].position,
        );
        if (delta > maxDelta) {
          maxDelta = delta;
        }
      }

      expect(maxDelta, greaterThan(1.0));
    });

    test(
      '50 seeds across all 3 biomes are valid, closed, and non-intersecting',
      () {
        for (var i = 0; i < 50; i++) {
          final seed = 1000 + i * 37;
          final biome = BiomeType.values[i % BiomeType.values.length];
          final track = SplineTrack.generate(
            TrackGenerationConfig(seed: seed, biome: biome),
          );

          expect(
            track.totalLength.isFinite,
            isTrue,
            reason: 'seed=$seed biome=$biome totalLength not finite',
          );
          expect(
            track.totalLength,
            greaterThan(500.0),
            reason: 'seed=$seed biome=$biome totalLength <= 500m',
          );
          expect(track.checkpointIndices, hasLength(12));
          expect(track.sectorIndices, hasLength(3));

          final samples = track.samples;
          final n = samples.length;
          expect(n, greaterThanOrEqualTo(60));

          for (final cp in track.checkpointIndices) {
            expect(cp, inInclusiveRange(0, n - 1));
          }
          for (final sec in track.sectorIndices) {
            expect(sec, inInclusiveRange(0, n - 1));
          }

          for (var j = 0; j < n; j++) {
            final s = samples[j];
            _expectFiniteVec3(s.position, 'seed=$seed s[$j].position');
            _expectFiniteVec3(s.tangent, 'seed=$seed s[$j].tangent');
            _expectFiniteVec3(s.right, 'seed=$seed s[$j].right');
            _expectFiniteVec3(s.normal, 'seed=$seed s[$j].normal');
            expect(s.arcLength.isFinite, isTrue);
            expect(s.bankAngleRad.isFinite, isTrue);
            expect(s.curvature.isFinite, isTrue);
            expect(s.recommendedSpeedMs.isFinite, isTrue);
            expect(s.elevation.isFinite, isTrue);
          }

          // Closed loop continuity between last and first sample.
          final expectedSegLen = track.totalLength / n;
          final closingGap = samples.last.position.distanceTo(
            samples.first.position,
          );
          expect(
            closingGap,
            lessThan(expectedSegLen * 2.5),
            reason: 'seed=$seed closing gap too large: $closingGap',
          );
          final closingDot = samples.last.tangent.dot(samples.first.tangent);
          expect(
            closingDot,
            greaterThan(0.85),
            reason: 'seed=$seed closing tangent discontinuity: $closingDot',
          );

          // No 2D XZ self-intersections between non-adjacent segments.
          for (var a = 0; a < n; a++) {
            final a1 = samples[a].position;
            final a2 = samples[(a + 1) % n].position;
            for (var b = a + 2; b < n; b++) {
              if (a == 0 && b == n - 1) {
                continue;
              }
              final b1 = samples[b].position;
              final b2 = samples[(b + 1) % n].position;
              final intersects = _segmentsIntersectXZ(
                a1.x,
                a1.z,
                a2.x,
                a2.z,
                b1.x,
                b1.z,
                b2.x,
                b2.z,
              );
              expect(
                intersects,
                isFalse,
                reason: 'seed=$seed biome=$biome self-intersects at $a & $b',
              );
            }
          }
        }
      },
    );

    test(
      'closest sample, headingAtIndex, computeGridSlot, and chunk manager',
      () {
        final track = SplineTrack.generate(
          const TrackGenerationConfig(seed: 777, biome: BiomeType.neonCity),
        );

        final probeIndex = track.samples.length ~/ 4;
        final probeSample = track.samples[probeIndex];
        expect(
          track.findClosestSampleIndex(
            probeSample.position.x,
            probeSample.position.z,
          ),
          equals(probeIndex),
        );

        final yaw = track.headingAtIndex(probeIndex);
        expect(yaw.isFinite, isTrue);
        final expectedYaw = math.atan2(
          -probeSample.tangent.x,
          -probeSample.tangent.z,
        );
        expect(yaw, closeTo(expectedYaw, 1e-6));

        final slot0 = vm.Vector3.zero();
        final slot1 = vm.Vector3.zero();
        track.computeGridSlot(0, slot0, lateralSpacing: 3.6, rowSpacing: 7.5);
        track.computeGridSlot(1, slot1, lateralSpacing: 3.6, rowSpacing: 7.5);
        _expectFiniteVec3(slot0, 'slot0');
        _expectFiniteVec3(slot1, 'slot1');
        expect(slot0.distanceTo(slot1), greaterThan(2.0));

        final chunks = TrackChunkManager(track);
        chunks.updateActiveChunks(
          probeSample.position.x,
          probeSample.position.z,
        );
        expect(chunks.isChunkActive(chunks.activeChunkIndex), isTrue);
        expect(
          chunks.activeFlags.where((active) => active).length,
          inInclusiveRange(1, chunks.chunkCount),
        );
      },
    );
  });

  group('TrackSurfaceSampler', () {
    test('classifies centerline asphalt, wetAsphalt in rain, and grass', () {
      final dryTrack = SplineTrack.generate(
        const TrackGenerationConfig(seed: 4242, biome: BiomeType.coastal),
      );
      final rainTrack = SplineTrack.generate(
        const TrackGenerationConfig(
          seed: 4242,
          biome: BiomeType.coastal,
          weather: WeatherType.rain,
        ),
      );
      final drySampler = TrackSurfaceSampler(track: dryTrack);
      final rainSampler = TrackSurfaceSampler(track: rainTrack);
      final hit = SurfaceHit();

      final s = dryTrack.samples[10];
      drySampler.sample(s.position.x, s.position.y, s.position.z, hit);
      expect(hit.hasHit, isTrue);
      expect(hit.type, equals(SurfaceType.asphalt));
      expect(hit.gripMultiplier, greaterThan(0.9));

      rainSampler.sample(s.position.x, s.position.y, s.position.z, hit);
      expect(hit.hasHit, isTrue);
      expect(hit.type, equals(SurfaceType.wetAsphalt));
      expect(hit.gripMultiplier, lessThan(drySampler.asphaltGrip));

      // Move far off-track laterally beyond asphalt + runoff.
      final farX =
          s.position.x + s.right.x * (s.halfWidth + s.runoffWidth + 25.0);
      final farZ =
          s.position.z + s.right.z * (s.halfWidth + s.runoffWidth + 25.0);
      drySampler.sample(farX, s.position.y, farZ, hit);
      expect(hit.hasHit, isTrue);
      expect(hit.type, equals(SurfaceType.grass));
      expect(hit.gripMultiplier, lessThan(drySampler.asphaltGrip));
    });

    test('resolveWallCollision pushes out-of-bounds car back inside wall', () {
      final track = SplineTrack.generate(
        const TrackGenerationConfig(seed: 5150, biome: BiomeType.mountain),
      );
      final sampler = TrackSurfaceSampler(track: track);
      final sample = track.samples[25];
      final wallHit = WallHit();
      const carHalfWidth = 1.0;

      // In-bounds centerline position produces no collision.
      final inPos = sample.position.clone();
      final inVel = vm.Vector3.zero();
      expect(
        sampler.resolveWallCollision(inPos, inVel, carHalfWidth, wallHit),
        isFalse,
      );
      expect(wallHit.hit, isFalse);

      // Push car past outer barrier wall moving outward.
      final wallLimit = sample.halfWidth + sample.runoffWidth;
      final outOffset = wallLimit + 4.0;
      final outPos = vm.Vector3(
        sample.position.x + sample.right.x * outOffset,
        sample.position.y,
        sample.position.z + sample.right.z * outOffset,
      );
      final outVel = vm.Vector3(
        sample.right.x * 15.0,
        0.0,
        sample.right.z * 15.0,
      );

      final collided = sampler.resolveWallCollision(
        outPos,
        outVel,
        carHalfWidth,
        wallHit,
      );
      expect(collided, isTrue);
      expect(wallHit.hit, isTrue);
      expect(wallHit.penetration, greaterThan(0.0));

      final dx = outPos.x - sample.position.x;
      final dz = outPos.z - sample.position.z;
      final resolvedLat = (dx * sample.right.x + dz * sample.right.z).abs();
      expect(resolvedLat, lessThanOrEqualTo(wallLimit - carHalfWidth + 0.1));

      // Outward velocity component should be bounced back inward.
      final outwardAfter =
          outVel.x * sample.right.x + outVel.z * sample.right.z;
      expect(outwardAfter, lessThan(0.0));
    });
  });
}
