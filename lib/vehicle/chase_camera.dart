import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import 'vehicle_state.dart';

/// Supported camera perspectives during racing and replay.
enum CameraMode {
  /// Dynamic trailing chase camera behind the vehicle.
  chase,

  /// Low forward-mounted hood perspective.
  hood,

  /// Minimal raised interior/dash perspective.
  cockpitLite,

  /// Sweeping broadcast-style orbit camera for replays and showcases.
  replay,
}

/// Zero-allocation damped camera rig tracking a [VehicleState].
///
/// Follows the `flutter_scene` right-handed convention (`-Z` forward, `+Y` up)
/// with smooth speed-based FOV kick that respects [reducedMotion].
final class ChaseCamera {
  /// Creates a camera initialized behind the origin facing `-Z`.
  ChaseCamera({this.mode = CameraMode.chase, this.reducedMotion = false})
    : position = vm.Vector3(0.0, 2.5, 6.2),
      target = vm.Vector3(0.0, 0.8, -6.0),
      fovRadiansY = _baseFovRad;

  static const double _baseFovRad = 58.0 * math.pi / 180.0;
  static const double _maxSpeedFovRad = 72.0 * math.pi / 180.0;
  static const double _boostFovRad = 76.0 * math.pi / 180.0;

  /// World-space camera eye position.
  final vm.Vector3 position;

  /// World-space camera look-at target position.
  final vm.Vector3 target;

  /// Vertical field of view in radians.
  double fovRadiansY;

  /// Active camera perspective mode.
  CameraMode mode;

  /// Disables dynamic FOV kick and softens camera motion when enabled.
  bool reducedMotion;

  double _replayPhase = 0.0;
  final vm.Vector3 _desiredPos = vm.Vector3.zero();
  final vm.Vector3 _desiredTarget = vm.Vector3.zero();
  final vm.Vector3 _flatDir = vm.Vector3(0.0, 0.0, -1.0);
  final vm.Vector3 _velFlat = vm.Vector3.zero();

  /// Cycles sequentially through [CameraMode.values].
  void cycleMode() {
    final nextIndex = (mode.index + 1) % CameraMode.values.length;
    mode = CameraMode.values[nextIndex];
  }

  /// Switches immediately to [newMode].
  void setMode(CameraMode newMode) {
    mode = newMode;
  }

  /// Snaps camera position, target, and FOV directly to [state].
  void snapToTarget(VehicleState state) {
    _computeDesiredPose(state, _desiredPos, _desiredTarget);
    position.setFrom(_desiredPos);
    target.setFrom(_desiredTarget);
    fovRadiansY = _baseFovRad;
  }

  /// Smoothly updates camera position, target, and FOV for frame delta [dt].
  ///
  /// Performs zero heap allocations.
  void update(double dt, VehicleState state) {
    if (!dt.isFinite || dt <= 0.0) {
      return;
    }
    final stepDt = dt > 0.1 ? 0.1 : dt;
    _replayPhase += stepDt * 0.48;

    _computeDesiredPose(state, _desiredPos, _desiredTarget);

    final posLambda = switch (mode) {
      CameraMode.chase => reducedMotion ? 11.0 : 8.2,
      CameraMode.hood => 38.0,
      CameraMode.cockpitLite => 42.0,
      CameraMode.replay => 5.5,
    };
    final tgtLambda = switch (mode) {
      CameraMode.chase => 14.0,
      CameraMode.hood => 45.0,
      CameraMode.cockpitLite => 48.0,
      CameraMode.replay => 10.0,
    };

    final posAlpha = 1.0 - math.exp(-posLambda * stepDt);
    final tgtAlpha = 1.0 - math.exp(-tgtLambda * stepDt);
    _lerpInto(position, _desiredPos, posAlpha);
    _lerpInto(target, _desiredTarget, tgtAlpha);

    final speedFactor = (state.speedKmh / 280.0).clamp(0.0, 1.0);
    final targetFov = reducedMotion
        ? _baseFovRad
        : state.isBoosting
        ? _boostFovRad
        : _baseFovRad + (_maxSpeedFovRad - _baseFovRad) * speedFactor;
    final fovAlpha = 1.0 - math.exp(-5.0 * stepDt);
    fovRadiansY += (targetFov - fovRadiansY) * fovAlpha;
  }

  void _computeDesiredPose(
    VehicleState state,
    vm.Vector3 outPos,
    vm.Vector3 outTarget,
  ) {
    _flatDir.setValues(state.forward.x, 0.0, state.forward.z);
    if (_flatDir.length2 > 1e-4) {
      _flatDir.normalize();
    } else {
      _flatDir.setValues(0.0, 0.0, -1.0);
    }

    switch (mode) {
      case CameraMode.chase:
        // Blend chase vector slightly toward velocity during high-speed drifts.
        final speedMs = state.speedMs;
        if (speedMs > 6.0 && !state.isReversing) {
          _velFlat.setValues(state.velocity.x, 0.0, state.velocity.z);
          if (_velFlat.length2 > 1e-4) {
            _velFlat.normalize();
            final blend = ((speedMs - 6.0) / 30.0).clamp(0.0, 0.35);
            _flatDir.setValues(
              _flatDir.x + (_velFlat.x - _flatDir.x) * blend,
              0.0,
              _flatDir.z + (_velFlat.z - _flatDir.z) * blend,
            );
            _flatDir.normalize();
          }
        }

        final speedFactor = (state.speedKmh / 260.0).clamp(0.0, 1.0);
        final dist = 6.2 + (reducedMotion ? 0.0 : speedFactor * 1.15);
        final height = 2.35 + (reducedMotion ? 0.0 : speedFactor * 0.25);

        outPos.setValues(
          state.position.x - _flatDir.x * dist,
          state.position.y + height,
          state.position.z - _flatDir.z * dist,
        );
        outTarget.setValues(
          state.position.x + _flatDir.x * 7.5,
          state.position.y + 0.65,
          state.position.z + _flatDir.z * 7.5,
        );

      case CameraMode.hood:
        outPos.setValues(
          state.position.x + state.forward.x * 0.65 + state.up.x * 0.68,
          state.position.y + state.forward.y * 0.65 + state.up.y * 0.68,
          state.position.z + state.forward.z * 0.65 + state.up.z * 0.68,
        );
        outTarget.setValues(
          state.position.x + state.forward.x * 24.0 + state.up.x * 0.36,
          state.position.y + state.forward.y * 24.0 + state.up.y * 0.36,
          state.position.z + state.forward.z * 24.0 + state.up.z * 0.36,
        );

      case CameraMode.cockpitLite:
        outPos.setValues(
          state.position.x - state.forward.x * 0.15 + state.up.x * 0.72,
          state.position.y - state.forward.y * 0.15 + state.up.y * 0.72,
          state.position.z - state.forward.z * 0.15 + state.up.z * 0.72,
        );
        outTarget.setValues(
          state.position.x + state.forward.x * 26.0 + state.up.x * 0.45,
          state.position.y + state.forward.y * 26.0 + state.up.y * 0.45,
          state.position.z + state.forward.z * 26.0 + state.up.z * 0.45,
        );

      case CameraMode.replay:
        final orbitAngle = math.sin(_replayPhase) * 1.15;
        final cosA = math.cos(orbitAngle);
        final sinA = math.sin(orbitAngle);
        final backX = -_flatDir.x;
        final backZ = -_flatDir.z;
        final dirX = backX * cosA - backZ * sinA;
        final dirZ = backX * sinA + backZ * cosA;
        outPos.setValues(
          state.position.x + dirX * 7.8,
          state.position.y + 2.1 + math.sin(_replayPhase * 0.7) * 0.35,
          state.position.z + dirZ * 7.8,
        );
        outTarget.setValues(
          state.position.x + _flatDir.x * 2.5,
          state.position.y + 0.55,
          state.position.z + _flatDir.z * 2.5,
        );
    }
  }

  void _lerpInto(vm.Vector3 current, vm.Vector3 goal, double alpha) {
    current.setValues(
      current.x + (goal.x - current.x) * alpha,
      current.y + (goal.y - current.y) * alpha,
      current.z + (goal.z - current.z) * alpha,
    );
  }
}
