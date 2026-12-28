import 'dart:math' as math;

/// Track and terrain surface classification used by tyres and audio/VFX.
enum SurfaceType {
  /// High-grip dry racing tarmac.
  asphalt,

  /// Painted apex rumble kerb with slightly reduced grip.
  kerb,

  /// Paved/gravel-dusted track runoff apron.
  runoff,

  /// Low-grip off-track grass.
  grass,

  /// Damp tarmac section with reduced peak friction.
  wetAsphalt,
}

/// Mutable, reusable output buffer filled by [SurfaceSampler.sample].
final class SurfaceHit {
  /// Creates a surface hit initialized to flat dry asphalt at the origin.
  SurfaceHit({
    this.height = 0.0,
    this.normalX = 0.0,
    this.normalY = 1.0,
    this.normalZ = 0.0,
    this.gripMultiplier = 1.0,
    this.rollingResistance = defaultRollingResistance,
    this.type = SurfaceType.asphalt,
    this.hasHit = true,
  });

  /// Default rolling resistance coefficient for dry asphalt.
  static const double defaultRollingResistance = 0.015;

  /// World-space surface elevation in meters along `+Y`.
  double height;

  /// World-space surface normal X component.
  double normalX;

  /// World-space surface normal Y component.
  double normalY;

  /// World-space surface normal Z component.
  double normalZ;

  /// Multiplicative grip factor applied on top of tyre friction `mu`.
  double gripMultiplier;

  /// Longitudinal rolling resistance coefficient.
  double rollingResistance;

  /// Semantic surface type beneath the sampled wheel.
  SurfaceType type;

  /// Whether a valid drivable surface was intersected.
  bool hasHit;

  /// Resets all fields to a valid flat dry asphalt hit.
  void reset() {
    height = 0.0;
    normalX = 0.0;
    normalY = 1.0;
    normalZ = 0.0;
    gripMultiplier = 1.0;
    rollingResistance = defaultRollingResistance;
    type = SurfaceType.asphalt;
    hasHit = true;
  }
}

/// Queries drivable ground height, normal, and grip properties at a position.
///
/// Implementations MUST populate [out] in place without allocating heap memory.
abstract interface class SurfaceSampler {
  /// Samples the ground directly beneath world coordinates `(x, y, z)`.
  void sample(double x, double y, double z, SurfaceHit out);
}

/// Flat `y = 0` proving-ground sampler with concentric grip rings.
///
/// Provides a generous dry asphalt pad surrounded by painted kerb, runoff, and
/// grass rings, plus an off-axis wet asphalt patch so M1 handling tests can
/// feel real surface transitions without requiring track geometry.
final class FlatPlaneSurfaceSampler implements SurfaceSampler {
  /// Creates a flat test-track sampler with configurable ring radii.
  const FlatPlaneSurfaceSampler({
    this.asphaltRadius = 150.0,
    this.kerbWidth = 5.0,
    this.runoffWidth = 35.0,
    this.kerbGrip = 0.90,
    this.runoffGrip = 0.78,
    this.grassGrip = 0.58,
    this.wetGrip = 0.72,
    this.enableWetPatch = true,
  });

  /// Outer radius in meters of the dry asphalt pad.
  final double asphaltRadius;

  /// Radial width in meters of the painted kerb ring.
  final double kerbWidth;

  /// Radial width in meters of the runoff ring outside the kerb.
  final double runoffWidth;

  /// Grip multiplier applied on the kerb ring.
  final double kerbGrip;

  /// Grip multiplier applied on the runoff ring.
  final double runoffGrip;

  /// Grip multiplier applied on outer grass.
  final double grassGrip;

  /// Grip multiplier applied on the wet asphalt patch.
  final double wetGrip;

  /// Whether the off-axis wet asphalt test patch is active.
  final bool enableWetPatch;

  @override
  void sample(double x, double y, double z, SurfaceHit out) {
    final radiusSq = x * x + z * z;
    final kerbOuter = asphaltRadius + kerbWidth;
    final runoffOuter = kerbOuter + runoffWidth;

    out.hasHit = true;
    out.normalX = 0.0;
    out.normalY = 1.0;
    out.normalZ = 0.0;

    if (radiusSq < asphaltRadius * asphaltRadius) {
      out.height = 0.0;
      if (enableWetPatch && x > 22.0 && x < 58.0 && z < -15.0 && z > -55.0) {
        out.type = SurfaceType.wetAsphalt;
        out.gripMultiplier = wetGrip;
        out.rollingResistance = 0.018;
      } else {
        out.type = SurfaceType.asphalt;
        out.gripMultiplier = 1.0;
        out.rollingResistance = SurfaceHit.defaultRollingResistance;
      }
      return;
    }

    if (radiusSq < kerbOuter * kerbOuter) {
      // Subtle 6 mm painted rumble profile for tactile suspension feedback.
      final radius = math.sqrt(radiusSq);
      final ripple = math.sin((radius - asphaltRadius) * math.pi * 6.0);
      out.height = ripple * 0.006;
      out.type = SurfaceType.kerb;
      out.gripMultiplier = kerbGrip;
      out.rollingResistance = 0.022;
      return;
    }

    if (radiusSq < runoffOuter * runoffOuter) {
      out.height = 0.0;
      out.type = SurfaceType.runoff;
      out.gripMultiplier = runoffGrip;
      out.rollingResistance = 0.032;
      return;
    }

    out.height = 0.0;
    out.type = SurfaceType.grass;
    out.gripMultiplier = grassGrip;
    out.rollingResistance = 0.065;
  }
}
