import 'dart:math' as math;

/// Mutable, zero-allocation output struct populated by [TyreModel].
final class TyreForces {
  /// Creates a tyre force buffer initialized to zero.
  TyreForces({
    this.longitudinalForce = 0.0,
    this.lateralForce = 0.0,
    this.totalSlip = 0.0,
    this.skidIntensity = 0.0,
  });

  /// Force along the wheel forward axis in newtons.
  ///
  /// Positive drives the vehicle forward; negative brakes or resists forward
  /// motion.
  double longitudinalForce;

  /// Force along the wheel right axis in newtons.
  ///
  /// Opposes positive slip angles (pushes left when the wheel slides right).
  double lateralForce;

  /// Combined normalized slip magnitude (`0.0` at rest, `>= 1.0` saturating).
  double totalSlip;

  /// Normalized audio/VFX tyre screech & smoke intensity in `[0.0, 1.0]`.
  double skidIntensity;

  /// Clears all output fields to zero.
  void clear() {
    longitudinalForce = 0.0;
    lateralForce = 0.0;
    totalSlip = 0.0;
    skidIntensity = 0.0;
  }
}

/// Pacejka-inspired simplified combined-slip tyre model.
///
/// Computes smooth longitudinal and lateral contact forces in the wheel's
/// local frame and enforces a friction ellipse so combined traction never
/// exceeds the available surface load. Performs zero heap allocations.
final class TyreModel {
  /// Creates a tyre model with tunable curve stiffness and peak slip points.
  const TyreModel({
    this.peakSlipRatio = 0.16,
    this.peakSlipAngleRad = 0.17,
    this.lateralGripScale = 1.08,
    this.handbrakeLateralFloor = 0.28,
    this.shapeLongitudinal = 1.45,
    this.shapeLateral = 1.38,
  });

  /// Slip ratio where longitudinal force reaches peak grip.
  final double peakSlipRatio;

  /// Slip angle in radians where lateral force reaches peak grip.
  final double peakSlipAngleRad;

  /// Lateral ellipse aspect ratio relative to longitudinal peak friction.
  final double lateralGripScale;

  /// Minimum lateral grip fraction retained under full handbrake lock.
  final double handbrakeLateralFloor;

  /// Pacejka-like shape exponent for longitudinal falloff.
  final double shapeLongitudinal;

  /// Pacejka-like shape exponent for lateral falloff.
  final double shapeLateral;

  /// Computes tyre contact forces into [out].
  ///
  /// Sign convention:
  /// - Positive [slipRatio] yields positive [TyreForces.longitudinalForce].
  /// - Positive [slipAngleRad] (sliding toward wheel `+right`) yields negative
  ///   [TyreForces.lateralForce] pushing back toward `-right`.
  void computeForces({
    required double normalLoadN,
    required double slipRatio,
    required double slipAngleRad,
    required double gripMu,
    required double surfaceGrip,
    required double handbrakeFactor,
    required TyreForces out,
  }) {
    if (normalLoadN <= 0.0 ||
        !normalLoadN.isFinite ||
        gripMu <= 0.0 ||
        surfaceGrip <= 0.0) {
      out.clear();
      return;
    }

    final safeHandbrake = handbrakeFactor.clamp(0.0, 1.0);
    final maxForce = normalLoadN * gripMu * surfaceGrip;
    final fxMax = maxForce;
    final latHandbrakeScale =
        1.0 - safeHandbrake * (1.0 - handbrakeLateralFloor);
    final fyMax = maxForce * lateralGripScale * latHandbrakeScale;

    final safeSlipRatio = slipRatio.isFinite ? slipRatio.clamp(-2.5, 2.5) : 0.0;
    final safeSlipAngle = slipAngleRad.isFinite
        ? slipAngleRad.clamp(-math.pi * 0.5, math.pi * 0.5)
        : 0.0;

    final normLong = safeSlipRatio / peakSlipRatio;
    final normLat = safeSlipAngle / peakSlipAngleRad;

    var fx = fxMax * _pacejkaCurve(normLong, shapeLongitudinal);
    var fy = -fyMax * _pacejkaCurve(normLat, shapeLateral);

    // Combined friction ellipse clamping keeps energy strictly bounded.
    final ex = fxMax > 0.0 ? fx / fxMax : 0.0;
    final ey = fyMax > 0.0 ? fy / fyMax : 0.0;
    final ellipseSq = ex * ex + ey * ey;
    if (ellipseSq > 1.0) {
      final invNorm = 1.0 / math.sqrt(ellipseSq);
      fx *= invNorm;
      fy *= invNorm;
    }

    final totalSlip = math.sqrt(normLong * normLong + normLat * normLat);
    final skid = ((totalSlip - 0.65) / 1.35).clamp(0.0, 1.0);

    out.longitudinalForce = fx;
    out.lateralForce = fy;
    out.totalSlip = totalSlip;
    out.skidIntensity = math.max(skid, safeHandbrake * 0.45);
  }

  double _pacejkaCurve(double normalizedSlip, double shape) {
    final absSlip = normalizedSlip.abs();
    if (absSlip < 1e-6) {
      return 0.0;
    }
    // Smooth Magic-Formula-style curve: peaks near absSlip == 1.0 (~0.98) and
    // decays gracefully toward a high-slip plateau of ~0.78.
    final value = math.sin(shape * math.atan(absSlip * 1.15));
    final magnitude = value.clamp(0.0, 1.0);
    return normalizedSlip < 0.0 ? -magnitude : magnitude;
  }
}
