import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import '../vehicle/surface_sampler.dart';
import 'biome.dart';
import 'spline_track.dart';

/// Mutable, zero-allocation output buffer filled by wall collision resolution.
final class WallHit {
  /// Creates a wall hit initialized to no collision.
  WallHit({
    this.hit = false,
    this.normalX = 0.0,
    this.normalY = 0.0,
    this.normalZ = 0.0,
    this.penetration = 0.0,
    this.contactX = 0.0,
    this.contactZ = 0.0,
    this.sampleIndex = 0,
  });

  /// Whether the vehicle penetrated the outer track barrier.
  bool hit;

  /// Inward barrier normal X component pointing toward the track centerline.
  double normalX;

  /// Inward barrier normal Y component.
  double normalY;

  /// Inward barrier normal Z component pointing toward the track centerline.
  double normalZ;

  /// Penetration depth past the inner barrier face in meters.
  double penetration;

  /// World-space contact point X coordinate on the barrier face.
  double contactX;

  /// World-space contact point Z coordinate on the barrier face.
  double contactZ;

  /// Nearest [SplineTrack] sample index at the impact location.
  int sampleIndex;

  /// Clears this buffer to a non-colliding state.
  void reset() {
    hit = false;
    normalX = 0.0;
    normalY = 0.0;
    normalZ = 0.0;
    penetration = 0.0;
    contactX = 0.0;
    contactZ = 0.0;
    sampleIndex = 0;
  }
}

/// Zero-allocation [SurfaceSampler] projecting onto a banked [SplineTrack].
///
/// Caches the last matched sample index so 120 Hz wheel raycasts execute in
/// amortized O(1) time. Also resolves smooth bouncing/sliding collisions
/// against the outer track containment barrier.
final class TrackSurfaceSampler implements SurfaceSampler {
  /// Creates a surface sampler backed by [track].
  TrackSurfaceSampler({
    required this.track,
    this.asphaltGrip = 1.0,
    this.wetGrip = 0.72,
    this.kerbGrip = 0.90,
    this.runoffGrip = 0.78,
    this.grassGrip = 0.58,
  });

  static const double _kerbInnerInset = 0.3;
  static const double _kerbOuterOffset = 1.0;
  static const double _wallRestitution = 0.28;
  static const double _wallFriction = 0.15;

  /// Track geometry queried by this sampler.
  final SplineTrack track;

  /// Grip multiplier on dry racing asphalt.
  final double asphaltGrip;

  /// Grip multiplier on wet racing asphalt.
  final double wetGrip;

  /// Grip multiplier on painted apex rumble kerbs.
  final double kerbGrip;

  /// Grip multiplier on runoff apron beyond kerbs.
  final double runoffGrip;

  /// Grip multiplier on outer off-track grass.
  final double grassGrip;

  int _lastHint = -1;

  // Pre-allocated interpolation scratch fields (zero heap allocs in hot loop).
  double _cx = 0.0;
  double _cy = 0.0;
  double _cz = 0.0;
  double _nx = 0.0;
  double _ny = 1.0;
  double _nz = 0.0;
  double _hrx = 1.0;
  double _hrz = 0.0;
  double _halfWidth = 7.5;
  double _runoffWidth = 4.5;
  double _latOffset = 0.0;
  double _sApprox = 0.0;
  int _bestIdx = 0;

  @override
  void sample(double x, double y, double z, SurfaceHit out) {
    _projectOntoTrack(x, z);

    final dx = x - _cx;
    final dz = z - _cz;
    final absLat = _latOffset.abs();
    final maxBankLat = _halfWidth + _runoffWidth;

    // Clamp lateral projection distance used for elevation beyond outer barrier.
    var projDx = dx;
    var projDz = dz;
    if (absLat > maxBankLat && absLat > 1e-6) {
      final excess = absLat - maxBankLat;
      final sign = _latOffset >= 0.0 ? 1.0 : -1.0;
      projDx -= _hrx * sign * excess;
      projDz -= _hrz * sign * excess;
    }

    final safeNy = _ny > 0.25 ? _ny : 0.25;
    final bankHeight = _cy - (_nx * projDx + _nz * projDz) / safeNy;

    out.hasHit = true;
    out.normalX = _nx;
    out.normalY = _ny;
    out.normalZ = _nz;
    out.height = bankHeight;

    final kerbStart = _halfWidth - _kerbInnerInset;
    final kerbEnd = _halfWidth + _kerbOuterOffset;
    final runoffEnd = _halfWidth + _runoffWidth;

    if (absLat <= kerbStart) {
      if (track.config.weather == WeatherType.rain) {
        out.type = SurfaceType.wetAsphalt;
        out.gripMultiplier = wetGrip;
        out.rollingResistance = 0.018;
      } else {
        out.type = SurfaceType.asphalt;
        out.gripMultiplier = asphaltGrip;
        out.rollingResistance = SurfaceHit.defaultRollingResistance;
      }
      return;
    }

    if (absLat <= kerbEnd) {
      // Subtle 6 mm painted rumble profile for tactile suspension feedback.
      final ripple = math.sin(_sApprox * math.pi * 1.4);
      out.height = bankHeight + ripple * 0.006;
      out.type = SurfaceType.kerb;
      out.gripMultiplier = kerbGrip;
      out.rollingResistance = 0.022;
      return;
    }

    if (absLat <= runoffEnd) {
      out.type = SurfaceType.runoff;
      out.gripMultiplier = runoffGrip;
      out.rollingResistance = 0.032;
      return;
    }

    out.type = SurfaceType.grass;
    out.gripMultiplier = grassGrip;
    out.rollingResistance = 0.065;
  }

  /// Resolves penetration and bounce/slide response against the outer barrier.
  ///
  /// Modifies [position] and [velocity] in place and populates [out] with zero
  /// heap allocations. Returns `true` when a barrier collision occurred.
  bool resolveWallCollision(
    vm.Vector3 position,
    vm.Vector3 velocity,
    double carHalfWidth,
    WallHit out,
  ) {
    _projectOntoTrack(position.x, position.z);

    final wallLimit = _halfWidth + _runoffWidth;
    final maxCenterLat = math.max(0.5, wallLimit - math.max(0.0, carHalfWidth));
    final absLat = _latOffset.abs();

    if (absLat <= maxCenterLat) {
      out.reset();
      return false;
    }

    final sign = _latOffset >= 0.0 ? 1.0 : -1.0;
    final penetration = absLat - maxCenterLat;

    // Inward unit normal pointing from the barrier back toward the centerline.
    final nx = -sign * _hrx;
    final nz = -sign * _hrz;

    position.x += nx * penetration;
    position.z += nz * penetration;

    final vn = velocity.x * nx + velocity.z * nz;
    if (vn < 0.0) {
      // Normal bounce impulse + Coulomb tangential friction for smooth sliding.
      final jn = -(1.0 + _wallRestitution) * vn;
      velocity.x += nx * jn;
      velocity.z += nz * jn;

      final postVn = velocity.x * nx + velocity.z * nz;
      final vtX = velocity.x - nx * postVn;
      final vtZ = velocity.z - nz * postVn;
      final vtLen = math.sqrt(vtX * vtX + vtZ * vtZ);
      if (vtLen > 1e-4) {
        final jt = math.min(_wallFriction * jn, vtLen);
        final invVt = jt / vtLen;
        velocity.x -= vtX * invVt;
        velocity.z -= vtZ * invVt;
      }
    }

    out.hit = true;
    out.normalX = nx;
    out.normalY = 0.0;
    out.normalZ = nz;
    out.penetration = penetration;
    out.contactX = _cx + _hrx * sign * wallLimit;
    out.contactZ = _cz + _hrz * sign * wallLimit;
    out.sampleIndex = _bestIdx;
    return true;
  }

  /// Resets the cached closest-sample hint (e.g., on car teleport/respawn).
  void resetHint() {
    _lastHint = -1;
  }

  void _projectOntoTrack(double x, double z) {
    final samples = track.samples;
    final n = samples.length;
    final idx = track.findClosestSampleIndex(x, z, hintIndex: _lastHint);
    _lastHint = idx;
    _bestIdx = idx;

    final s0 = samples[idx];
    final p0 = s0.position;
    final t0 = s0.tangent;

    final relX = x - p0.x;
    final relZ = z - p0.z;
    final along = relX * t0.x + relZ * t0.z;

    final TrackSample a;
    final TrackSample b;
    double alpha;

    if (along >= 0.0) {
      a = s0;
      b = samples[(idx + 1) % n];
      final segDx = b.position.x - a.position.x;
      final segDz = b.position.z - a.position.z;
      final segLenSq = segDx * segDx + segDz * segDz;
      alpha = segLenSq > 1e-6
          ? ((relX * segDx + relZ * segDz) / segLenSq).clamp(0.0, 1.0)
          : 0.0;
    } else {
      a = samples[(idx - 1 + n) % n];
      b = s0;
      final segDx = b.position.x - a.position.x;
      final segDz = b.position.z - a.position.z;
      final segLenSq = segDx * segDx + segDz * segDz;
      final rx = x - a.position.x;
      final rz = z - a.position.z;
      alpha = segLenSq > 1e-6
          ? ((rx * segDx + rz * segDz) / segLenSq).clamp(0.0, 1.0)
          : 1.0;
    }

    final inv = 1.0 - alpha;
    _cx = a.position.x * inv + b.position.x * alpha;
    _cy = a.position.y * inv + b.position.y * alpha;
    _cz = a.position.z * inv + b.position.z * alpha;

    var nx = a.normal.x * inv + b.normal.x * alpha;
    var ny = a.normal.y * inv + b.normal.y * alpha;
    var nz = a.normal.z * inv + b.normal.z * alpha;
    final nLenSq = nx * nx + ny * ny + nz * nz;
    if (nLenSq > 1e-12) {
      final invN = 1.0 / math.sqrt(nLenSq);
      nx *= invN;
      ny *= invN;
      nz *= invN;
    } else {
      nx = 0.0;
      ny = 1.0;
      nz = 0.0;
    }
    _nx = nx;
    _ny = ny;
    _nz = nz;

    final tx = a.tangent.x * inv + b.tangent.x * alpha;
    final tz = a.tangent.z * inv + b.tangent.z * alpha;
    final tHorizLen = math.sqrt(tx * tx + tz * tz);
    if (tHorizLen > 1e-6) {
      // Horizontal right vector = T × (0, 1, 0) = (-T.z, 0, T.x).
      _hrx = -tz / tHorizLen;
      _hrz = tx / tHorizLen;
    } else {
      _hrx = 1.0;
      _hrz = 0.0;
    }

    _halfWidth = a.halfWidth * inv + b.halfWidth * alpha;
    _runoffWidth = a.runoffWidth * inv + b.runoffWidth * alpha;
    _latOffset = (x - _cx) * _hrx + (z - _cz) * _hrz;

    final sB = b.arcLength < a.arcLength
        ? b.arcLength + track.totalLength
        : b.arcLength;
    _sApprox = a.arcLength * inv + sB * alpha;
  }
}