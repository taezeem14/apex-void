import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import 'biome.dart';
import 'track_seed.dart';

/// Immutable geometric and driving-line sample along a closed [SplineTrack].
final class TrackSample {
  /// Creates a track sample at [index] and cumulative [arcLength].
  const TrackSample({
    required this.index,
    required this.arcLength,
    required this.position,
    required this.tangent,
    required this.right,
    required this.normal,
    required this.bankAngleRad,
    required this.halfWidth,
    required this.runoffWidth,
    required this.curvature,
    required this.recommendedSpeedMs,
    required this.elevation,
  });

  /// Zero-based ring index along the closed loop.
  final int index;

  /// Cumulative arc length from start/finish in meters.
  final double arcLength;

  /// World-space centerline position (`+Y` up).
  final vm.Vector3 position;

  /// Unit forward tangent pointing in the racing direction.
  final vm.Vector3 tangent;

  /// Unit banked right vector perpendicular to [tangent] and [normal].
  final vm.Vector3 right;

  /// Unit banked upward surface normal.
  final vm.Vector3 normal;

  /// Road banking angle in radians (positive tilts left edge up for right turns).
  final double bankAngleRad;

  /// Distance from centerline to asphalt edge in meters.
  final double halfWidth;

  /// Additional paved/gravel runoff width beyond [halfWidth] in meters.
  final double runoffWidth;

  /// Signed horizontal curvature in `1/m` (positive turns right).
  final double curvature;

  /// Estimated safe cornering speed in meters per second.
  final double recommendedSpeedMs;

  /// Centerline elevation along `+Y` in meters.
  final double elevation;
}

/// Configuration controlling deterministic procedural circuit generation.
final class TrackGenerationConfig {
  /// Creates a track generation configuration.
  const TrackGenerationConfig({
    required this.seed,
    required this.biome,
    this.weather = WeatherType.clear,
    this.samplesPerLoop = 360,
    this.halfWidth = 7.5,
    this.runoffWidth = 4.5,
    this.baseRadius = 170.0,
  });

  /// Seed driving loop control points and elevation harmonics.
  final int seed;

  /// Biome preset influencing elevation character and surface palette.
  final BiomeType biome;

  /// Weather preset affecting surface classification and grip.
  final WeatherType weather;

  /// Number of uniformly spaced samples around the closed circuit.
  final int samplesPerLoop;

  /// Distance from centerline to the painted edge of asphalt in meters.
  final double halfWidth;

  /// Distance from asphalt edge to the outer collision barrier in meters.
  final double runoffWidth;

  /// Nominal loop radius in meters (~1.1–1.5 km total circuit length).
  final double baseRadius;
}

/// Closed procedural Catmull-Rom racing loop with banking and elevation.
final class SplineTrack {
  SplineTrack._({
    required this.config,
    required this.samples,
    required this.totalLength,
    required this.checkpointIndices,
    required this.sectorIndices,
    required this.acceptedAttempt,
  }) : _segmentLength = totalLength / samples.length;

  /// Deterministically generates and validates a closed racing circuit.
  ///
  /// Retries with `seed + attempt * 7919` whenever a candidate loop contains
  /// 2D self-intersections, tight corners below 18m radius, or slopes steeper
  /// than 0.16. Falls back to a smooth oval/peanut circuit if all 32 attempts
  /// fail validation.
  factory SplineTrack.generate(TrackGenerationConfig config) {
    final sampleCount = math.max(60, config.samplesPerLoop);
    final minClearance = (config.halfWidth + config.runoffWidth) * 2.2;

    for (var attempt = 0; attempt < _maxAttempts; attempt++) {
      final attemptSeed =
          (config.seed + attempt * _attemptSeedStride) & 0xFFFFFFFF;
      final controlPoints = _buildControlPoints(
        SeededRandom(attemptSeed),
        config.baseRadius,
        config.biome,
      );
      final candidate = _buildLoopFromControlPoints(
        controlPoints: controlPoints,
        config: config,
        sampleCount: sampleCount,
      );

      if (_isValidLoop(
        candidate.positions,
        candidate.curvatures,
        candidate.maxSlope,
        minClearance,
      )) {
        return _finalizeTrack(
          config: config,
          positions: candidate.positions,
          arcLengths: candidate.arcLengths,
          totalLength: candidate.totalLength,
          curvatures: candidate.curvatures,
          acceptedAttempt: attempt,
        );
      }
    }

    // Guaranteed-valid smooth oval/peanut fallback.
    final fallbackPoints = _buildFallbackControlPoints(
      config.baseRadius,
      config.biome,
    );
    final fallback = _buildLoopFromControlPoints(
      controlPoints: fallbackPoints,
      config: config,
      sampleCount: sampleCount,
    );
    return _finalizeTrack(
      config: config,
      positions: fallback.positions,
      arcLengths: fallback.arcLengths,
      totalLength: fallback.totalLength,
      curvatures: fallback.curvatures,
      acceptedAttempt: _maxAttempts,
    );
  }

  static const double _gravity = 9.81;
  static const double _maxBankRad = 0.26;
  static const double _minCurveRadiusM = 18.0;
  static const double _maxSlope = 0.16;
  static const int _maxAttempts = 32;
  static const int _attemptSeedStride = 7919;
  static const int _checkpointCount = 12;
  static const int _localSearchRadius = 16;

  /// Configuration used to generate this track.
  final TrackGenerationConfig config;

  /// Uniformly arc-length-spaced samples forming the closed loop.
  final List<TrackSample> samples;

  /// Total loop centerline length in meters.
  final double totalLength;

  /// 12 evenly spaced checkpoint sample indices around the loop.
  final List<int> checkpointIndices;

  /// 3 sector start indices (`[0, N ~/ 3, 2 * N ~/ 3]`).
  final List<int> sectorIndices;

  /// Zero-based generation attempt accepted during validation.
  final int acceptedAttempt;

  final double _segmentLength;

  /// Returns wrapped forward distance along the loop from [fromS] to [toS].
  static double distanceAlongTrack(
    double fromS,
    double toS,
    double totalLength,
  ) {
    if (totalLength <= 0.0) {
      return 0.0;
    }
    var delta = (toS - fromS) % totalLength;
    if (delta < 0.0) {
      delta += totalLength;
    }
    return delta;
  }

  /// Finds the nearest sample index in the XZ plane using zero allocations.
  ///
  /// When [hintIndex] is valid, searches a local window first and only falls
  /// back to a full scan if the query is far from the hinted segment.
  int findClosestSampleIndex(double x, double z, {int hintIndex = -1}) {
    final n = samples.length;
    if (hintIndex >= 0 && hintIndex < n) {
      var bestIdx = hintIndex;
      var bestDistSq = _distSqXZ(samples[hintIndex].position, x, z);

      for (var offset = 1; offset <= _localSearchRadius; offset++) {
        final fwd = (hintIndex + offset) % n;
        final dFwd = _distSqXZ(samples[fwd].position, x, z);
        if (dFwd < bestDistSq) {
          bestDistSq = dFwd;
          bestIdx = fwd;
        }
        final bwd = (hintIndex - offset + n) % n;
        final dBwd = _distSqXZ(samples[bwd].position, x, z);
        if (dBwd < bestDistSq) {
          bestDistSq = dBwd;
          bestIdx = bwd;
        }
      }

      final localAccept = config.halfWidth + config.runoffWidth + 18.0;
      if (bestDistSq <= localAccept * localAccept) {
        return bestIdx;
      }
    }

    var bestIdx = 0;
    var bestDistSq = _distSqXZ(samples[0].position, x, z);
    for (var i = 1; i < n; i++) {
      final dSq = _distSqXZ(samples[i].position, x, z);
      if (dSq < bestDistSq) {
        bestDistSq = dSq;
        bestIdx = i;
      }
    }
    return bestIdx;
  }

  /// Returns the pre-allocated [TrackSample] nearest to wrapped arc length [s].
  TrackSample sampleAtArcLength(double s) {
    final n = samples.length;
    var wrapped = s % totalLength;
    if (wrapped < 0.0) {
      wrapped += totalLength;
    }
    final index = (wrapped / _segmentLength).round() % n;
    return samples[index];
  }

  /// Writes the world-space starting grid position for [slotIndex] into [outPos].
  ///
  /// Uses a 2-column staggered formation starting behind the start/finish line
  /// and projected cleanly onto the banked road surface with zero allocations.
  void computeGridSlot(
    int slotIndex,
    vm.Vector3 outPos, {
    required double lateralSpacing,
    required double rowSpacing,
  }) {
    final safeSlot = slotIndex < 0 ? 0 : slotIndex;
    final row = safeSlot ~/ 2;
    final isLeft = safeSlot.isEven;
    final behind = 4.0 + row * rowSpacing + (isLeft ? 0.0 : rowSpacing * 0.35);
    final lateral = (isLeft ? -0.5 : 0.5) * lateralSpacing;

    final sample = sampleAtArcLength(totalLength - behind);
    outPos.setFrom(sample.position);
    outPos.addScaled(sample.right, lateral);
  }

  /// Returns the `flutter_scene` yaw angle at [index] (`0` faces `-Z`, `+` CCW).
  double headingAtIndex(int index) {
    final n = samples.length;
    final wrapped = ((index % n) + n) % n;
    final tangent = samples[wrapped].tangent;
    return math.atan2(-tangent.x, -tangent.z);
  }

  static double _distSqXZ(vm.Vector3 p, double x, double z) {
    final dx = p.x - x;
    final dz = p.z - z;
    return dx * dx + dz * dz;
  }

  static List<vm.Vector3> _buildControlPoints(
    SeededRandom rng,
    double baseRadius,
    BiomeType biome,
  ) {
    final count = 12 + rng.nextInt(5);
    final points = List<vm.Vector3>.filled(count, vm.Vector3.zero());
    final step = (2.0 * math.pi) / count;

    final wave2Amp = rng.nextRange(0.08, 0.24);
    final wave2Phase = rng.nextRange(0.0, 2.0 * math.pi);
    final wave3Amp = rng.nextRange(0.05, 0.16);
    final wave3Phase = rng.nextRange(0.0, 2.0 * math.pi);
    final wave4Amp = rng.nextRange(0.0, 0.08);
    final wave4Phase = rng.nextRange(0.0, 2.0 * math.pi);

    final elevAmp1 = switch (biome) {
      BiomeType.coastal => rng.nextRange(2.5, 5.5),
      BiomeType.mountain => rng.nextRange(6.5, 11.5),
      BiomeType.neonCity => rng.nextRange(1.0, 3.0),
    };
    final elevAmp2 = elevAmp1 * rng.nextRange(0.25, 0.55);
    final elevPhase1 = rng.nextRange(0.0, 2.0 * math.pi);
    final elevPhase2 = rng.nextRange(0.0, 2.0 * math.pi);

    for (var i = 0; i < count; i++) {
      final angleJitter = rng.nextRange(-0.18, 0.18) * step;
      final theta = i * step + angleJitter;
      final harmonic =
          1.0 +
          wave2Amp * math.cos(2.0 * theta + wave2Phase) +
          wave3Amp * math.cos(3.0 * theta + wave3Phase) +
          wave4Amp * math.cos(4.0 * theta + wave4Phase);
      final noise = rng.nextRange(0.90, 1.12);
      final r = (baseRadius * harmonic * noise).clamp(
        baseRadius * 0.52,
        baseRadius * 1.45,
      );

      final x = r * math.cos(theta);
      final z = -r * math.sin(theta);
      final y =
          elevAmp1 * math.sin(theta + elevPhase1) +
          elevAmp2 * math.sin(2.0 * theta + elevPhase2);
      points[i] = vm.Vector3(x, y, z);
    }

    return points;
  }

  static List<vm.Vector3> _buildFallbackControlPoints(
    double baseRadius,
    BiomeType biome,
  ) {
    const count = 16;
    final elevAmp = biome == BiomeType.mountain ? 6.0 : 2.5;
    final points = List<vm.Vector3>.filled(count, vm.Vector3.zero());
    for (var i = 0; i < count; i++) {
      final theta = (i / count) * 2.0 * math.pi;
      final r = baseRadius * (1.0 + 0.16 * math.cos(2.0 * theta));
      points[i] = vm.Vector3(
        r * math.cos(theta),
        elevAmp * math.sin(theta),
        -r * math.sin(theta),
      );
    }
    return points;
  }

  static _LoopCandidate _buildLoopFromControlPoints({
    required List<vm.Vector3> controlPoints,
    required TrackGenerationConfig config,
    required int sampleCount,
  }) {
    final denseCount = sampleCount * 2;
    final densePositions = List<vm.Vector3>.filled(
      denseCount,
      vm.Vector3.zero(),
    );
    final denseArc = List<double>.filled(denseCount + 1, 0.0);
    final nCtrl = controlPoints.length;

    for (var i = 0; i < denseCount; i++) {
      final u = (i / denseCount) * nCtrl;
      final seg = u.floor() % nCtrl;
      final t = u - u.floor();

      final p0 = controlPoints[(seg - 1 + nCtrl) % nCtrl];
      final p1 = controlPoints[seg];
      final p2 = controlPoints[(seg + 1) % nCtrl];
      final p3 = controlPoints[(seg + 2) % nCtrl];
      densePositions[i] = _catmullRom(p0, p1, p2, p3, t);
    }

    var totalLen = 0.0;
    for (var i = 0; i < denseCount; i++) {
      final next = (i + 1) % denseCount;
      totalLen += densePositions[i].distanceTo(densePositions[next]);
      denseArc[i + 1] = totalLen;
    }

    // Resample to uniform arc-length spacing around the closed loop.
    final positions = List<vm.Vector3>.filled(sampleCount, vm.Vector3.zero());
    final arcLengths = List<double>.filled(sampleCount, 0.0);
    final segLen = totalLen / sampleCount;
    var denseCursor = 0;

    for (var i = 0; i < sampleCount; i++) {
      final targetS = i * segLen;
      arcLengths[i] = targetS;
      while (denseCursor < denseCount - 1 &&
          denseArc[denseCursor + 1] < targetS) {
        denseCursor++;
      }
      final s0 = denseArc[denseCursor];
      final s1 = denseArc[denseCursor + 1];
      final span = s1 - s0;
      final alpha = span > 1e-6 ? ((targetS - s0) / span).clamp(0.0, 1.0) : 0.0;
      final pA = densePositions[denseCursor];
      final pB = densePositions[(denseCursor + 1) % denseCount];
      positions[i] = vm.Vector3(
        pA.x + (pB.x - pA.x) * alpha,
        pA.y + (pB.y - pA.y) * alpha,
        pA.z + (pB.z - pA.z) * alpha,
      );
    }

    // Compute signed XZ curvature and track maximum grade.
    final rawCurvature = List<double>.filled(sampleCount, 0.0);
    var maxSlope = 0.0;
    final tangentsXZ = List<vm.Vector3>.filled(sampleCount, vm.Vector3.zero());

    for (var i = 0; i < sampleCount; i++) {
      final prev = positions[(i - 1 + sampleCount) % sampleCount];
      final next = positions[(i + 1) % sampleCount];
      final dx = next.x - prev.x;
      final dy = next.y - prev.y;
      final dz = next.z - prev.z;
      final hLen = math.sqrt(dx * dx + dz * dz);
      if (hLen > 1e-6) {
        tangentsXZ[i] = vm.Vector3(dx / hLen, 0.0, dz / hLen);
        final slope = (dy / hLen).abs();
        if (slope > maxSlope) {
          maxSlope = slope;
        }
      } else {
        tangentsXZ[i] = vm.Vector3(0.0, 0.0, -1.0);
      }
    }

    final spanLen = segLen * 2.0;
    for (var i = 0; i < sampleCount; i++) {
      final tPrev = tangentsXZ[(i - 1 + sampleCount) % sampleCount];
      final tNext = tangentsXZ[(i + 1) % sampleCount];
      final tCur = tangentsXZ[i];
      // Horizontal right vector = tCur × (0, 1, 0) = (-tCur.z, 0, tCur.x).
      final rx = -tCur.z;
      final rz = tCur.x;
      final dtx = tNext.x - tPrev.x;
      final dtz = tNext.z - tPrev.z;
      rawCurvature[i] = (dtx * rx + dtz * rz) / spanLen;
    }

    // Smooth curvature over a ±3 window for fluid corner banking.
    const smoothRadius = 3;
    const windowSize = smoothRadius * 2 + 1;
    final curvatures = List<double>.filled(sampleCount, 0.0);
    for (var i = 0; i < sampleCount; i++) {
      var sum = 0.0;
      for (var k = -smoothRadius; k <= smoothRadius; k++) {
        sum += rawCurvature[(i + k + sampleCount) % sampleCount];
      }
      curvatures[i] = sum / windowSize;
    }

    return _LoopCandidate(
      positions: positions,
      arcLengths: arcLengths,
      totalLength: totalLen,
      curvatures: curvatures,
      maxSlope: maxSlope,
    );
  }

  static bool _isValidLoop(
    List<vm.Vector3> positions,
    List<double> curvatures,
    double maxSlope,
    double minClearance,
  ) {
    if (maxSlope > _maxSlope) {
      return false;
    }

    const maxCurvature = 1.0 / _minCurveRadiusM;
    final n = positions.length;
    for (var i = 0; i < n; i++) {
      if (curvatures[i].abs() > maxCurvature) {
        return false;
      }
    }

    // 2D segment intersection check (skipping adjacent segments).
    for (var i = 0; i < n; i++) {
      final a1 = positions[i];
      final a2 = positions[(i + 1) % n];
      for (var j = i + 2; j < n; j++) {
        if (i == 0 && j == n - 1) {
          continue;
        }
        final b1 = positions[j];
        final b2 = positions[(j + 1) % n];
        if (_segmentsIntersectXZ(
          a1.x,
          a1.z,
          a2.x,
          a2.z,
          b1.x,
          b1.z,
          b2.x,
          b2.z,
        )) {
          return false;
        }
      }
    }

    // Non-adjacent corridor clearance prevents road ribbons from overlapping.
    final clearanceSq = minClearance * minClearance;
    final skip = math.max(12, n ~/ 14);
    for (var i = 0; i < n; i += 2) {
      final pA = positions[i];
      for (var j = i + skip; j < n; j += 2) {
        final wrapDist = n - (j - i);
        if (wrapDist < skip) {
          continue;
        }
        final pB = positions[j];
        final dx = pA.x - pB.x;
        final dz = pA.z - pB.z;
        if (dx * dx + dz * dz < clearanceSq) {
          return false;
        }
      }
    }

    return true;
  }

  static bool _segmentsIntersectXZ(
    double ax,
    double az,
    double bx,
    double bz,
    double cx,
    double cz,
    double dx,
    double dz,
  ) {
    final o1 = _orient2D(ax, az, bx, bz, cx, cz);
    final o2 = _orient2D(ax, az, bx, bz, dx, dz);
    final o3 = _orient2D(cx, cz, dx, dz, ax, az);
    final o4 = _orient2D(cx, cz, dx, dz, bx, bz);
    if ((o1 > 0.0) != (o2 > 0.0) && (o3 > 0.0) != (o4 > 0.0)) {
      return true;
    }
    return false;
  }

  static double _orient2D(
    double px,
    double pz,
    double qx,
    double qz,
    double rx,
    double rz,
  ) => (qx - px) * (rz - pz) - (qz - pz) * (rx - px);

  static vm.Vector3 _catmullRom(
    vm.Vector3 p0,
    vm.Vector3 p1,
    vm.Vector3 p2,
    vm.Vector3 p3,
    double t,
  ) {
    final t2 = t * t;
    final t3 = t2 * t;
    final x =
        0.5 *
        ((2.0 * p1.x) +
            (-p0.x + p2.x) * t +
            (2.0 * p0.x - 5.0 * p1.x + 4.0 * p2.x - p3.x) * t2 +
            (-p0.x + 3.0 * p1.x - 3.0 * p2.x + p3.x) * t3);
    final y =
        0.5 *
        ((2.0 * p1.y) +
            (-p0.y + p2.y) * t +
            (2.0 * p0.y - 5.0 * p1.y + 4.0 * p2.y - p3.y) * t2 +
            (-p0.y + 3.0 * p1.y - 3.0 * p2.y + p3.y) * t3);
    final z =
        0.5 *
        ((2.0 * p1.z) +
            (-p0.z + p2.z) * t +
            (2.0 * p0.z - 5.0 * p1.z + 4.0 * p2.z - p3.z) * t2 +
            (-p0.z + 3.0 * p1.z - 3.0 * p2.z + p3.z) * t3);
    return vm.Vector3(x, y, z);
  }

  static SplineTrack _finalizeTrack({
    required TrackGenerationConfig config,
    required List<vm.Vector3> positions,
    required List<double> arcLengths,
    required double totalLength,
    required List<double> curvatures,
    required int acceptedAttempt,
  }) {
    final n = positions.length;
    final worldUp = vm.Vector3(0.0, 1.0, 0.0);
    final samples = List<TrackSample>.generate(n, (i) {
      final prev = positions[(i - 1 + n) % n];
      final cur = positions[i];
      final next = positions[(i + 1) % n];

      final tangent = vm.Vector3(
        next.x - prev.x,
        next.y - prev.y,
        next.z - prev.z,
      );
      if (tangent.length2 > 1e-12) {
        tangent.normalize();
      } else {
        tangent.setValues(0.0, 0.0, -1.0);
      }

      final flatRight = tangent.cross(worldUp);
      if (flatRight.length2 > 1e-12) {
        flatRight.normalize();
      } else {
        flatRight.setValues(1.0, 0.0, 0.0);
      }

      final flatUp = flatRight.cross(tangent)..normalize();
      final k = curvatures[i];

      // Arcade-safe grip target for corner speed estimation (~1.25 g).
      const cornerGrip = 1.25;
      final recSpeed = math
          .sqrt((cornerGrip * _gravity) / math.max(k.abs(), 1e-4))
          .clamp(18.0, 95.0);
      final bankSpeed = recSpeed.clamp(18.0, 52.0);
      final bankRad = math
          .atan((bankSpeed * bankSpeed * k) / _gravity)
          .clamp(-_maxBankRad, _maxBankRad);

      final cosB = math.cos(bankRad);
      final sinB = math.sin(bankRad);
      final normal = vm.Vector3(
        flatUp.x * cosB + flatRight.x * sinB,
        flatUp.y * cosB + flatRight.y * sinB,
        flatUp.z * cosB + flatRight.z * sinB,
      )..normalize();
      final right = vm.Vector3(
        flatRight.x * cosB - flatUp.x * sinB,
        flatRight.y * cosB - flatUp.y * sinB,
        flatRight.z * cosB - flatUp.z * sinB,
      )..normalize();

      return TrackSample(
        index: i,
        arcLength: arcLengths[i],
        position: cur,
        tangent: tangent,
        right: right,
        normal: normal,
        bankAngleRad: bankRad,
        halfWidth: config.halfWidth,
        runoffWidth: config.runoffWidth,
        curvature: k,
        recommendedSpeedMs: recSpeed,
        elevation: cur.y,
      );
    }, growable: false);

    final checkpoints = List<int>.generate(
      _checkpointCount,
      (i) => (i * n) ~/ _checkpointCount,
      growable: false,
    );
    final sectors = <int>[0, n ~/ 3, (2 * n) ~/ 3];

    return SplineTrack._(
      config: config,
      samples: samples,
      totalLength: totalLength,
      checkpointIndices: checkpoints,
      sectorIndices: sectors,
      acceptedAttempt: acceptedAttempt,
    );
  }
}

final class _LoopCandidate {
  const _LoopCandidate({
    required this.positions,
    required this.arcLengths,
    required this.totalLength,
    required this.curvatures,
    required this.maxSlope,
  });

  final List<vm.Vector3> positions;
  final List<double> arcLengths;
  final double totalLength;
  final List<double> curvatures;
  final double maxSlope;
}