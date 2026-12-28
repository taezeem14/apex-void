import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import 'surface_sampler.dart';
import 'vehicle_spec.dart';

/// Mutable per-wheel runtime telemetry and suspension state.
final class WheelState {
  /// Creates a wheel state anchored at [localOffset] in vehicle body space.
  WheelState({
    required this.localOffset,
    required this.isFront,
    required this.isLeft,
  }) : worldPos = vm.Vector3.zero();

  /// Strut mount point relative to the vehicle center of gravity.
  final vm.Vector3 localOffset;

  /// Current world-space wheel hub center position.
  final vm.Vector3 worldPos;

  /// Normalized suspension compression in `[0.0, 1.0]`.
  double compression = 0.0;

  /// Suspension compression speed in meters per second.
  double compressionVel = 0.0;

  /// Previous step compression distance in meters (used for damping velocity).
  double prevCompressionMeters = 0.0;

  /// Current wheel steering angle around local `+Y` (positive = left turn).
  double steerAngleRad = 0.0;

  /// Accumulated visual rolling angle around local `+X` in radians.
  double spinAngleRad = 0.0;

  /// Wheel rotational angular velocity in rad/s (positive = rolling forward).
  double angularVelocity = 0.0;

  /// Instantaneous longitudinal slip ratio.
  double slipRatio = 0.0;

  /// Instantaneous lateral slip angle in radians.
  double slipAngleRad = 0.0;

  /// Normalized skid/smoke intensity in `[0.0, 1.0]`.
  double skidIntensity = 0.0;

  /// Whether the wheel suspension ray hit a surface this step.
  bool grounded = false;

  /// Effective vertical load acting on the contact patch in newtons.
  double normalLoadN = 0.0;

  /// Surface material currently beneath the tyre contact patch.
  SurfaceType surfaceType = SurfaceType.asphalt;

  /// Whether this is a front axle wheel.
  final bool isFront;

  /// Whether this is a left-side wheel (`-X`).
  final bool isLeft;

  /// Resets dynamic wheel state to resting defaults.
  void reset() {
    worldPos.setZero();
    compression = 0.0;
    compressionVel = 0.0;
    prevCompressionMeters = 0.0;
    steerAngleRad = 0.0;
    spinAngleRad = 0.0;
    angularVelocity = 0.0;
    slipRatio = 0.0;
    slipAngleRad = 0.0;
    skidIntensity = 0.0;
    grounded = false;
    normalLoadN = 0.0;
    surfaceType = SurfaceType.asphalt;
  }
}

/// Complete mutable runtime state of a simulated vehicle.
///
/// Pre-allocates all vectors, quaternions, damage zones, and the 4-wheel array
/// once at construction so physics ticks perform zero heap allocations.
final class VehicleState {
  /// Creates a vehicle state sized to [spec] dimensions.
  VehicleState({required VehicleSpec spec})
    : position = vm.Vector3.zero(),
      prevPosition = vm.Vector3.zero(),
      rotation = vm.Quaternion.identity(),
      prevRotation = vm.Quaternion.identity(),
      velocity = vm.Vector3.zero(),
      angularVelocity = vm.Vector3.zero(),
      forward = vm.Vector3(0.0, 0.0, -1.0),
      right = vm.Vector3(1.0, 0.0, 0.0),
      up = vm.Vector3(0.0, 1.0, 0.0),
      damageZones = List<double>.filled(4, 0.0),
      wheels = _createWheels(spec) {
    rpm = spec.idleRpm;
    nitroFuel = 1.0;
    _updateBasisAndWheelAnchors(spec);
  }

  /// Current world-space center-of-gravity position.
  final vm.Vector3 position;

  /// Center-of-gravity position captured before the most recent physics step.
  final vm.Vector3 prevPosition;

  /// Current world-space orientation (`-Z` forward, `+Y` up, `+X` right).
  final vm.Quaternion rotation;

  /// Orientation captured before the most recent physics step.
  final vm.Quaternion prevRotation;

  /// World-space linear velocity in m/s.
  final vm.Vector3 velocity;

  /// World-space angular velocity in rad/s.
  final vm.Vector3 angularVelocity;

  /// Unit forward axis derived from [rotation] (`-Z` local).
  final vm.Vector3 forward;

  /// Unit right axis derived from [rotation] (`+X` local).
  final vm.Vector3 right;

  /// Unit up axis derived from [rotation] (`+Y` local).
  final vm.Vector3 up;

  /// Linear speed magnitude in m/s.
  double speedMs = 0.0;

  /// Linear speed magnitude in km/h.
  double speedKmh = 0.0;

  /// Current engine speed in RPM.
  double rpm = 1100.0;

  /// Active gear (`-1` = reverse, `0` = neutral, `1..N` = forward gears).
  int gear = 1;

  /// Normalized remaining nitro fuel in `[0.0, 1.0]`.
  double nitroFuel = 1.0;

  /// Whether nitro boost is actively firing.
  bool isBoosting = false;

  /// Whether the vehicle is currently in a sustained drift.
  bool isDrifting = false;

  /// Signed horizontal slip angle between heading and velocity in radians.
  double driftAngleRad = 0.0;

  /// Elapsed duration of the active drift in seconds.
  double driftDuration = 0.0;

  /// Unbanked score accumulator for the active drift.
  double driftScoreBuffer = 0.0;

  /// Whether service brakes are actively applied.
  bool isBraking = false;

  /// Whether the vehicle is travelling or shifted in reverse.
  bool isReversing = false;

  /// Current front wheel steering angle in radians (positive = left).
  double steerAngleRad = 0.0;

  /// Smoothed throttle fraction actually applied to the drivetrain `[0.0, 1.0]`.
  double throttleApplied = 0.0;

  /// Smoothed brake fraction actually applied `[0.0, 1.0]`.
  double brakeApplied = 0.0;

  /// Four normalized damage zones (`0` = front, `1` = rear, `2` = left, `3` = right).
  final List<double> damageZones;

  /// Aggregate normalized chassis damage in `[0.0, 1.0]`.
  double totalDamage = 0.0;

  /// Four wheel states ordered `[FL, FR, RL, RR]`.
  final List<WheelState> wheels;

  static List<WheelState> _createWheels(VehicleSpec spec) {
    final halfTrack = spec.trackWidth * 0.5;
    final halfBase = spec.wheelbase * 0.5;
    // Strut mount placed so resting equilibrium sits near spec.cgHeight.
    final mountY =
        spec.suspensionRestLength * 0.78 + spec.wheelRadius - spec.cgHeight;
    return <WheelState>[
      WheelState(
        localOffset: vm.Vector3(-halfTrack, mountY, -halfBase),
        isFront: true,
        isLeft: true,
      ),
      WheelState(
        localOffset: vm.Vector3(halfTrack, mountY, -halfBase),
        isFront: true,
        isLeft: false,
      ),
      WheelState(
        localOffset: vm.Vector3(-halfTrack, mountY, halfBase),
        isFront: false,
        isLeft: true,
      ),
      WheelState(
        localOffset: vm.Vector3(halfTrack, mountY, halfBase),
        isFront: false,
        isLeft: false,
      ),
    ];
  }

  /// Stores current pose into [prevPosition] and [prevRotation] for blending.
  void snapshotPrevious() {
    prevPosition.setFrom(position);
    prevRotation.setFrom(rotation);
  }

  /// Resets the vehicle at [spawnPos] facing [spawnYawRad] around `+Y`.
  ///
  /// Recall: `spawnYawRad = 0` faces `-Z`; positive yaw rotates left (CCW).
  void reset(vm.Vector3 spawnPos, double spawnYawRad) {
    position.setFrom(spawnPos);
    prevPosition.setFrom(spawnPos);

    final halfYaw = spawnYawRad * 0.5;
    rotation.setValues(0.0, math.sin(halfYaw), 0.0, math.cos(halfYaw));
    prevRotation.setFrom(rotation);

    velocity.setZero();
    angularVelocity.setZero();
    _recomputeBasis();

    speedMs = 0.0;
    speedKmh = 0.0;
    gear = 1;
    nitroFuel = 1.0;
    isBoosting = false;
    isDrifting = false;
    driftAngleRad = 0.0;
    driftDuration = 0.0;
    driftScoreBuffer = 0.0;
    isBraking = false;
    isReversing = false;
    steerAngleRad = 0.0;
    throttleApplied = 0.0;
    brakeApplied = 0.0;
    totalDamage = 0.0;
    for (var i = 0; i < damageZones.length; i++) {
      damageZones[i] = 0.0;
    }
    for (var i = 0; i < wheels.length; i++) {
      wheels[i].reset();
    }
  }

  /// Writes the linearly/spherically interpolated pose at [alpha] in `[0, 1]`.
  ///
  /// Performs zero heap allocations.
  void computeInterpolated(
    double alpha,
    vm.Vector3 outPos,
    vm.Quaternion outRot,
  ) {
    final t = alpha.clamp(0.0, 1.0);
    outPos.setValues(
      prevPosition.x + (position.x - prevPosition.x) * t,
      prevPosition.y + (position.y - prevPosition.y) * t,
      prevPosition.z + (position.z - prevPosition.z) * t,
    );
    _slerpInto(prevRotation, rotation, t, outRot);
  }

  /// Rotates [v] in place by unit quaternion [q] (`q * v * conjugate(q)`).
  ///
  /// Avoids `vector_math`'s `Quaternion.rotate`, which applies the inverse
  /// (`conjugate(q) * v * q`).
  static void rotateByQuaternion(vm.Quaternion q, vm.Vector3 v) {
    final qx = q.x;
    final qy = q.y;
    final qz = q.z;
    final qw = q.w;
    final vx = v.x;
    final vy = v.y;
    final vz = v.z;

    final tx = 2.0 * (qy * vz - qz * vy);
    final ty = 2.0 * (qz * vx - qx * vz);
    final tz = 2.0 * (qx * vy - qy * vx);
    v.setValues(
      vx + qw * tx + (qy * tz - qz * ty),
      vy + qw * ty + (qz * tx - qx * tz),
      vz + qw * tz + (qx * ty - qy * tx),
    );
  }

  void _recomputeBasis() {
    right.setValues(1.0, 0.0, 0.0);
    rotateByQuaternion(rotation, right);
    up.setValues(0.0, 1.0, 0.0);
    rotateByQuaternion(rotation, up);
    forward.setValues(0.0, 0.0, -1.0);
    rotateByQuaternion(rotation, forward);
  }

  void _updateBasisAndWheelAnchors(VehicleSpec spec) {
    _recomputeBasis();
    for (var i = 0; i < wheels.length; i++) {
      final wheel = wheels[i];
      wheel.worldPos.setFrom(wheel.localOffset);
      rotateByQuaternion(rotation, wheel.worldPos);
      wheel.worldPos.add(position);
      wheel.worldPos.addScaled(up, -spec.suspensionRestLength * 0.78);
    }
  }

  static void _slerpInto(
    vm.Quaternion a,
    vm.Quaternion b,
    double t,
    vm.Quaternion out,
  ) {
    final ax = a.x;
    final ay = a.y;
    final az = a.z;
    final aw = a.w;

    var bx = b.x;
    var by = b.y;
    var bz = b.z;
    var bw = b.w;

    var cosHalfTheta = ax * bx + ay * by + az * bz + aw * bw;
    if (cosHalfTheta < 0.0) {
      bx = -bx;
      by = -by;
      bz = -bz;
      bw = -bw;
      cosHalfTheta = -cosHalfTheta;
    }

    double scaleA;
    double scaleB;
    if (cosHalfTheta > 0.9995) {
      scaleA = 1.0 - t;
      scaleB = t;
    } else {
      final halfTheta = math.acos(cosHalfTheta.clamp(-1.0, 1.0));
      final sinHalfTheta = math.sin(halfTheta);
      scaleA = math.sin((1.0 - t) * halfTheta) / sinHalfTheta;
      scaleB = math.sin(t * halfTheta) / sinHalfTheta;
    }

    final ox = ax * scaleA + bx * scaleB;
    final oy = ay * scaleA + by * scaleB;
    final oz = az * scaleA + bz * scaleB;
    final ow = aw * scaleA + bw * scaleB;
    final lenSq = ox * ox + oy * oy + oz * oz + ow * ow;
    if (lenSq > 1e-12) {
      final invLen = 1.0 / math.sqrt(lenSq);
      out.setValues(ox * invLen, oy * invLen, oz * invLen, ow * invLen);
    } else {
      out.setValues(0.0, 0.0, 0.0, 1.0);
    }
  }
}
