import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import 'surface_sampler.dart';
import 'tyre_model.dart';
import 'vehicle_input.dart';
import 'vehicle_spec.dart';
import 'vehicle_state.dart';

/// Fixed-step arcade-sim 4-wheel vehicle physics engine.
///
/// Designed for 120 Hz fixed stepping (`GameConfig.fixedDt`) with strictly zero
/// heap allocations inside [step] and [updateInterpolatedPose]. Uses the
/// `flutter_scene` right-handed coordinate convention (`+X` right, `+Y` up,
/// `-Z` forward).
final class VehiclePhysics {
  /// Creates a physics instance for [spec] spawned at `(0, spec.cgHeight, 0)`.
  VehiclePhysics({
    required this.spec,
    TyreModel tyreModel = const TyreModel(),
    vm.Vector3? spawnPosition,
    double spawnYawRad = 0.0,
  }) : _tyreModel = tyreModel,
       state = VehicleState(spec: spec) {
    final lenSq = spec.bodyLength * spec.bodyLength;
    final widSq = spec.bodyWidth * spec.bodyWidth;
    final hgtSq = spec.bodyHeight * spec.bodyHeight;
    final inv12 = spec.massKg / 12.0;
    _invMass = 1.0 / spec.massKg;
    _invInertiaPitch = 1.0 / (inv12 * (hgtSq + lenSq));
    _invInertiaYaw = 1.0 / (inv12 * (widSq + lenSq));
    _invInertiaRoll = 1.0 / (inv12 * (widSq + hgtSq));

    _spawnPos.setValues(0.0, spec.cgHeight, 0.0);
    if (spawnPosition != null) {
      _spawnPos.setFrom(spawnPosition);
    }
    reset(_spawnPos, spawnYawRad);
  }

  static const double _gravity = 9.81;
  static const double _airDensity = 1.225;
  static const double _drivetrainEfficiency = 0.90;
  static const double _frontTorqueSplit = 0.35;
  static const double _rearTorqueSplit = 0.65;
  static const double _antiRollStiffness = 14000.0;
  static const double _worldMaxRadius = 4000.0;
  static const double _shiftCooldownSec = 0.22;

  /// Vehicle specification defining mass, drivetrain, suspension, and grip.
  final VehicleSpec spec;

  /// Live mutable physics state read by rendering, audio, camera, and HUD.
  final VehicleState state;

  final TyreModel _tyreModel;

  late final double _invMass;
  late final double _invInertiaPitch;
  late final double _invInertiaYaw;
  late final double _invInertiaRoll;

  // Pre-allocated scratch buffers (zero allocations in hot loop).
  final SurfaceHit _surfaceHit = SurfaceHit();
  final TyreForces _tyreForces = TyreForces();
  final vm.Vector3 _spawnPos = vm.Vector3.zero();
  final vm.Vector3 _interpolatedPos = vm.Vector3.zero();
  final vm.Quaternion _interpolatedRot = vm.Quaternion.identity();
  final vm.Vector3 _totalForce = vm.Vector3.zero();
  final vm.Vector3 _totalTorque = vm.Vector3.zero();
  final vm.Vector3 _mountWorld = vm.Vector3.zero();
  final vm.Vector3 _leverArm = vm.Vector3.zero();
  final vm.Vector3 _wheelVel = vm.Vector3.zero();
  final vm.Vector3 _crossTmp = vm.Vector3.zero();
  final vm.Vector3 _wheelFwd = vm.Vector3.zero();
  final vm.Vector3 _wheelRight = vm.Vector3.zero();
  final vm.Vector3 _surfNormal = vm.Vector3.zero();
  final vm.Vector3 _wheelForce = vm.Vector3.zero();
  final vm.Vector3 _torqueArm = vm.Vector3.zero();
  final vm.Vector3 _localAngVel = vm.Vector3.zero();
  final vm.Vector3 _localTorque = vm.Vector3.zero();
  final vm.Vector3 _worldUp = vm.Vector3(0.0, 1.0, 0.0);
  final vm.Vector3 _lastValidPos = vm.Vector3.zero();
  final vm.Quaternion _lastValidRot = vm.Quaternion.identity();

  final List<double> _suspForces = List<double>.filled(4, 0.0);
  final List<double> _wheelLoads = List<double>.filled(4, 0.0);
  final List<double> _surfaceGrips = List<double>.filled(4, 1.0);
  final List<double> _rollingRes = List<double>.filled(4, 0.015);
  final List<double> _compMeters = List<double>.filled(4, 0.0);

  double _shiftCooldown = 0.0;
  double _filteredLongAccel = 0.0;
  double _filteredLatAccel = 0.0;
  double _prevFwdSpeed = 0.0;
  double _prevLatSpeed = 0.0;

  /// Latest interpolated world position updated by [updateInterpolatedPose].
  vm.Vector3 get interpolatedPosition => _interpolatedPos;

  /// Latest interpolated orientation updated by [updateInterpolatedPose].
  vm.Quaternion get interpolatedRotation => _interpolatedRot;

  /// Advances the vehicle simulation by [dt] seconds.
  ///
  /// When [allowMotion] is `false` (e.g., countdown grid hold), suspension and
  /// engine RPM continue to tick while horizontal drivetrain output is held.
  void step(
    double dt,
    VehicleInput input,
    VehicleAssists assists,
    SurfaceSampler surface, {
    bool allowMotion = true,
    double globalGripScale = 1.0,
  }) {
    if (!dt.isFinite || dt <= 0.0) {
      return;
    }
    final stepDt = dt > 0.05 ? 0.05 : dt;

    input.clampInputs();
    state.snapshotPrevious();
    _recomputeBasis();

    final safeGlobalGrip = globalGripScale.isFinite && globalGripScale > 0.0
        ? globalGripScale
        : 1.0;

    final forwardSpeed = state.velocity.dot(state.forward);
    final lateralSpeed = state.velocity.dot(state.right);

    if (_shiftCooldown > 0.0) {
      _shiftCooldown = math.max(0.0, _shiftCooldown - stepDt);
    }

    // 1. Suspension raycasts & normal load calculation.
    var groundedCount = 0;
    var minFloorY = -1e9;
    final restLen = spec.suspensionRestLength;
    final radius = spec.wheelRadius;

    for (var i = 0; i < 4; i++) {
      final wheel = state.wheels[i];
      _mountWorld.setFrom(wheel.localOffset);
      VehicleState.rotateByQuaternion(state.rotation, _mountWorld);
      _mountWorld.add(state.position);

      surface.sample(_mountWorld.x, _mountWorld.y, _mountWorld.z, _surfaceHit);
      wheel.surfaceType = _surfaceHit.type;
      _surfaceGrips[i] = _surfaceHit.gripMultiplier;
      _rollingRes[i] = _surfaceHit.rollingResistance;

      if (_surfaceHit.hasHit) {
        final floorCandidate = _surfaceHit.height + radius * 0.55;
        if (floorCandidate > minFloorY) {
          minFloorY = floorCandidate;
        }
      }

      // Vertical clearance from strut mount to ground projected onto car up.
      final upDot = state.up.y > 0.25 ? state.up.y : 0.25;
      final dist = (_mountWorld.y - _surfaceHit.height) / upDot;
      final maxRay = restLen + radius;

      if (_surfaceHit.hasHit && dist <= maxRay) {
        wheel.grounded = true;
        groundedCount++;

        final ext = (dist - radius).clamp(0.0, restLen);
        final compMeters = restLen - ext;
        final compVel = (compMeters - wheel.prevCompressionMeters) / stepDt;
        wheel.prevCompressionMeters = compMeters;
        wheel.compression = compMeters / restLen;
        wheel.compressionVel = compVel;
        _compMeters[i] = compMeters;

        final rawSusp =
            spec.suspensionStiffness * compMeters +
            spec.suspensionDamping * compVel;
        _suspForces[i] = rawSusp > 0.0 ? rawSusp : 0.0;

        wheel.worldPos.setFrom(_mountWorld);
        wheel.worldPos.addScaled(state.up, -ext);
      } else {
        wheel.grounded = false;
        wheel.compression = 0.0;
        wheel.compressionVel = 0.0;
        wheel.prevCompressionMeters = 0.0;
        _compMeters[i] = 0.0;
        _suspForces[i] = 0.0;

        wheel.worldPos.setFrom(_mountWorld);
        wheel.worldPos.addScaled(state.up, -restLen);
      }
    }

    // Anti-roll bars resist body lean across left/right pairs.
    final frontArb = (_compMeters[0] - _compMeters[1]) * _antiRollStiffness;
    final rearArb = (_compMeters[2] - _compMeters[3]) * _antiRollStiffness;
    _suspForces[0] = math.max(0.0, _suspForces[0] + frontArb);
    _suspForces[1] = math.max(0.0, _suspForces[1] - frontArb);
    _suspForces[2] = math.max(0.0, _suspForces[2] + rearArb);
    _suspForces[3] = math.max(0.0, _suspForces[3] - rearArb);

    // 2. Smooth acceleration-based weight transfer for tyre normal loads.
    final instLongAccel = ((forwardSpeed - _prevFwdSpeed) / stepDt).clamp(
      -20.0,
      20.0,
    );
    final instLatAccel = ((lateralSpeed - _prevLatSpeed) / stepDt).clamp(
      -22.0,
      22.0,
    );
    _prevFwdSpeed = forwardSpeed;
    _prevLatSpeed = lateralSpeed;
    final filterAlpha = 1.0 - math.exp(-10.0 * stepDt);
    _filteredLongAccel += (instLongAccel - _filteredLongAccel) * filterAlpha;
    _filteredLatAccel += (instLatAccel - _filteredLatAccel) * filterAlpha;

    final speedSq = state.velocity.length2;
    final downforce = 0.5 * _airDensity * spec.downforceCoeff * speedSq;
    final totalVerticalN = spec.massKg * _gravity + downforce;
    final longTransfer =
        (spec.massKg * _filteredLongAccel * spec.cgHeight) / spec.wheelbase;
    final latTransfer =
        (spec.massKg * _filteredLatAccel * spec.cgHeight) / spec.trackWidth;

    final frontAxleN = (totalVerticalN * spec.frontWeightBias - longTransfer)
        .clamp(totalVerticalN * 0.12, totalVerticalN * 0.88);
    final rearAxleN = totalVerticalN - frontAxleN;
    final halfLatTransfer = latTransfer * 0.5;

    _wheelLoads[0] = math.max(0.0, frontAxleN * 0.5 - halfLatTransfer);
    _wheelLoads[1] = math.max(0.0, frontAxleN * 0.5 + halfLatTransfer);
    _wheelLoads[2] = math.max(0.0, rearAxleN * 0.5 - halfLatTransfer);
    _wheelLoads[3] = math.max(0.0, rearAxleN * 0.5 + halfLatTransfer);

    // 3. Gearbox, pedal mapping, and engine RPM.
    final rawThrottle = allowMotion ? input.throttle : 0.0;
    final rawBrake = allowMotion ? input.brake : 1.0;

    if (input.shiftUp && _shiftCooldown <= 0.0) {
      if (state.gear < spec.gearRatios.length) {
        state.gear = state.gear == 0 ? 1 : state.gear + 1;
        _shiftCooldown = _shiftCooldownSec;
      }
      input.shiftUp = false;
    }
    if (input.shiftDown && _shiftCooldown <= 0.0) {
      if (state.gear > -1) {
        state.gear = state.gear == 1 && state.speedKmh < 8.0
            ? -1
            : math.max(1, state.gear - 1);
        _shiftCooldown = _shiftCooldownSec;
      }
      input.shiftDown = false;
    }

    if (assists.autoGearbox && allowMotion) {
      if (state.gear >= 0 &&
          forwardSpeed < 0.8 &&
          rawBrake > 0.15 &&
          rawThrottle < 0.05) {
        state.gear = -1;
      } else if (state.gear == -1 &&
          rawThrottle > 0.15 &&
          forwardSpeed > -0.8) {
        state.gear = 1;
      } else if (state.gear == 0 && rawThrottle > 0.10) {
        state.gear = 1;
      }
    }

    var driveThrottle = rawThrottle;
    var serviceBrake = rawBrake;
    if (state.gear == -1) {
      // Pressing brake while shifted into reverse acts as reverse throttle.
      if (rawBrake > rawThrottle) {
        driveThrottle = rawBrake;
        serviceBrake = 0.0;
      } else {
        driveThrottle = 0.0;
        serviceBrake = rawThrottle;
      }
    }

    state.isReversing = state.gear == -1 || forwardSpeed < -0.5;
    state.isBraking = allowMotion && serviceBrake > 0.08;
    state.throttleApplied = allowMotion ? driveThrottle : input.throttle;
    state.brakeApplied = serviceBrake;

    final ratio = _activeGearRatio(state.gear);
    final totalRatio = ratio * spec.finalDrive;
    final wheelSpeedRad = forwardSpeed.abs() / radius;
    final targetRpm = !allowMotion || state.gear == 0
        ? spec.idleRpm +
              input.throttle * (spec.redlineRpm - spec.idleRpm) * 0.85
        : math.max(
            spec.idleRpm,
            (wheelSpeedRad * totalRatio * 60.0) / (2.0 * math.pi),
          );
    final rpmBlend = allowMotion ? (1.0 - math.exp(-16.0 * stepDt)) : 0.12;
    state.rpm = (state.rpm + (targetRpm - state.rpm) * rpmBlend).clamp(
      spec.idleRpm,
      spec.maxRpm,
    );

    if (assists.autoGearbox &&
        allowMotion &&
        groundedCount >= 2 &&
        _shiftCooldown <= 0.0) {
      if (state.gear >= 1 &&
          state.gear < spec.gearRatios.length &&
          state.rpm >= spec.redlineRpm * 0.94 &&
          forwardSpeed > 2.0) {
        state.gear++;
        _shiftCooldown = _shiftCooldownSec;
      } else if (state.gear > 1 && state.rpm < spec.redlineRpm * 0.44) {
        state.gear--;
        _shiftCooldown = _shiftCooldownSec;
      }
    }

    // 4. Steering smoothing, speed sensitivity, and drift counter-steer assist.
    final speedKmh = state.velocity.length * 3.6;
    final speedFactor = (speedKmh / 220.0).clamp(0.0, 1.0);
    final maxSteerForSpeed = spec.maxSteerAngleRad * (1.0 - speedFactor * 0.56);
    // steer == -1 (left) maps to positive CCW angle around +Y.
    var targetSteerRad = -input.steer * maxSteerForSpeed;

    final horizSpeed = math.sqrt(
      forwardSpeed * forwardSpeed + lateralSpeed * lateralSpeed,
    );
    final driftAngle = horizSpeed > 2.5
        ? math.atan2(lateralSpeed, forwardSpeed.abs() + 0.5)
        : 0.0;
    state.driftAngleRad = driftAngle;

    if (assists.steeringHelp &&
        speedKmh > 25.0 &&
        groundedCount >= 2 &&
        driftAngle.abs() > 0.06) {
      // Positive driftAngle (sliding right) calls for slight right counter-steer
      // (negative wheel angle around +Y).
      final counterSteer = (-driftAngle * 0.42).clamp(-0.28, 0.28);
      targetSteerRad = (targetSteerRad + counterSteer).clamp(
        -spec.maxSteerAngleRad,
        spec.maxSteerAngleRad,
      );
    }

    final steerDiff = targetSteerRad - state.steerAngleRad;
    final isCentering = targetSteerRad.abs() < state.steerAngleRad.abs();
    final steerRate = (isCentering ? 6.2 : 4.2) * (1.0 - speedFactor * 0.25);
    final maxDeltaSteer = steerRate * stepDt;
    state.steerAngleRad += steerDiff.clamp(-maxDeltaSteer, maxDeltaSteer);

    // 5. Accumulate body forces & torques.
    _totalForce.setValues(0.0, -spec.massKg * _gravity, 0.0);
    _totalTorque.setZero();

    // Damage mildly trims peak power above 50% total damage.
    final damagePowerScale = state.totalDamage > 0.5
        ? (1.0 - (state.totalDamage - 0.5) * 0.35).clamp(0.75, 1.0)
        : 1.0;

    final revCut = state.rpm >= spec.redlineRpm * 0.995
        ? (1.0 - ((state.rpm - spec.redlineRpm * 0.995) / 350.0)).clamp(
            0.0,
            1.0,
          )
        : 1.0;
    final engineTorque =
        _sampleTorqueCurve(state.rpm) *
        driveThrottle *
        revCut *
        damagePowerScale;
    final gearSign = state.gear == -1 ? -1.0 : (state.gear == 0 ? 0.0 : 1.0);
    final totalWheelDriveForce = allowMotion && state.gear != 0
        ? (engineTorque *
              totalRatio *
              _drivetrainEfficiency *
              gearSign /
              radius)
        : 0.0;

    // Gentle engine braking off-throttle while rolling in gear.
    final engineBrakeForce =
        allowMotion && state.gear != 0 && driveThrottle < 0.05
        ? (spec.peakTorqueNm * 0.16 * (state.rpm / spec.redlineRpm)) / radius
        : 0.0;

    final handbrakeActive = allowMotion && input.handbrake;

    for (var i = 0; i < 4; i++) {
      final wheel = state.wheels[i];
      wheel.steerAngleRad = wheel.isFront ? state.steerAngleRad : 0.0;

      if (!wheel.grounded) {
        wheel.normalLoadN = 0.0;
        wheel.slipRatio = 0.0;
        wheel.slipAngleRad = 0.0;
        wheel.skidIntensity = 0.0;
        wheel.angularVelocity += (driveThrottle * gearSign * 22.0) * stepDt;
        wheel.angularVelocity *= 1.0 - math.min(1.0, 1.2 * stepDt);
        wheel.spinAngleRad += wheel.angularVelocity * stepDt;
        continue;
      }

      final normalLoad = _wheelLoads[i];
      wheel.normalLoadN = normalLoad;

      // Apply suspension force along chassis up blended gently toward world up.
      _surfNormal.setValues(
        state.up.x * 0.72,
        state.up.y * 0.72 + _worldUp.y * 0.28,
        state.up.z * 0.72,
      );
      _surfNormal.normalize();

      _wheelForce.setFrom(_surfNormal);
      _wheelForce.scale(_suspForces[i]);
      _totalForce.add(_wheelForce);

      _leverArm.setFrom(wheel.worldPos);
      _leverArm.sub(state.position);
      _leverArm.crossInto(_wheelForce, _crossTmp);
      _totalTorque.add(_crossTmp);

      // Compute velocity of the wheel patch: v + omega x r.
      state.angularVelocity.crossInto(_leverArm, _crossTmp);
      _wheelVel.setFrom(state.velocity);
      _wheelVel.add(_crossTmp);

      // Rotate wheel basis around car +Y by wheel.steerAngleRad (CCW = left).
      final cosS = math.cos(wheel.steerAngleRad);
      final sinS = math.sin(wheel.steerAngleRad);
      // forward × up = right, up × forward = -right
      _wheelFwd.setValues(
        state.forward.x * cosS - state.right.x * sinS,
        state.forward.y * cosS - state.right.y * sinS,
        state.forward.z * cosS - state.right.z * sinS,
      );
      _wheelRight.setValues(
        state.right.x * cosS + state.forward.x * sinS,
        state.right.y * cosS + state.forward.y * sinS,
        state.right.z * cosS + state.forward.z * sinS,
      );

      final wLongVel = _wheelVel.dot(_wheelFwd);
      final wLatVel = _wheelVel.dot(_wheelRight);

      // Axle drive, brake, and rolling resistance forces.
      final axleSplit = wheel.isFront ? _frontTorqueSplit : _rearTorqueSplit;
      var wheelDrive = totalWheelDriveForce * axleSplit * 0.5;
      final brakeBias = wheel.isFront
          ? spec.brakeBiasFront
          : (1.0 - spec.brakeBiasFront);
      var wheelBrake = spec.maxBrakeForce * serviceBrake * brakeBias * 0.5;

      final handbrakeFactor = (!wheel.isFront && handbrakeActive) ? 1.0 : 0.0;
      if (handbrakeFactor > 0.0) {
        wheelBrake = math.max(wheelBrake, spec.maxBrakeForce * 0.42);
      }

      // Traction control softly limits wheel drive force to available grip.
      final peakWheelGrip =
          normalLoad * spec.tyreGripMu * _surfaceGrips[i] * safeGlobalGrip;
      if (assists.tractionControl &&
          handbrakeFactor == 0.0 &&
          wheelDrive.abs() > peakWheelGrip * 1.02) {
        wheelDrive = wheelDrive.sign * peakWheelGrip * 1.02;
      }

      // ABS keeps braking force just under lockup peak.
      if (assists.abs &&
          handbrakeFactor == 0.0 &&
          wheelBrake > peakWheelGrip * 0.96) {
        wheelBrake = peakWheelGrip * 0.96;
      }

      // Compute slip ratio & angle for tyre model.
      final denomSpeed = math.max(wLongVel.abs(), 1.5);
      final desiredLongForce =
          wheelDrive -
          (wLongVel >= 0.0 ? 1.0 : -1.0) *
              (wheelBrake +
                  engineBrakeForce * 0.25 +
                  normalLoad * _rollingRes[i]);
      final targetSlipRatio = peakWheelGrip > 1.0
          ? (desiredLongForce / peakWheelGrip) * 0.13
          : 0.0;
      final slipAngle = wLongVel.abs() > 0.4 || wLatVel.abs() > 0.4
          ? math.atan2(wLatVel, denomSpeed)
          : 0.0;

      wheel.slipRatio = targetSlipRatio.clamp(-1.8, 1.8);
      wheel.slipAngleRad = slipAngle;

      _tyreModel.computeForces(
        normalLoadN: normalLoad,
        slipRatio: wheel.slipRatio,
        slipAngleRad: slipAngle,
        gripMu: spec.tyreGripMu * safeGlobalGrip,
        surfaceGrip: _surfaceGrips[i],
        handbrakeFactor: handbrakeFactor,
        out: _tyreForces,
      );

      // Zero-speed static hold prevents creeping when parked on flat ground.
      var longForce = _tyreForces.longitudinalForce;
      if (wLongVel.abs() < 0.35 && driveThrottle < 0.02) {
        final maxStopForce =
            (spec.massKg * 0.25 * wLongVel.abs()) / math.max(stepDt, 0.008);
        if (longForce.abs() > maxStopForce) {
          longForce = -wLongVel.sign * maxStopForce;
        }
      }

      var latForce = _tyreForces.lateralForce;
      if (wLatVel.abs() < 0.20 &&
          driveThrottle < 0.05 &&
          input.steer.abs() < 0.02) {
        latForce *= 0.4;
      }

      wheel.skidIntensity = _tyreForces.skidIntensity;

      // Spin wheels according to ground speed + slip ratio.
      final targetWheelOmega =
          (wLongVel / radius) * (1.0 + wheel.slipRatio * 0.35);
      wheel.angularVelocity +=
          (targetWheelOmega - wheel.angularVelocity) *
          math.min(1.0, 24.0 * stepDt);
      wheel.spinAngleRad += wheel.angularVelocity * stepDt;

      // Apply tyre forces at reduced vertical lever arm for planted roll feel.
      _wheelForce.setFrom(_wheelFwd);
      _wheelForce.scale(longForce);
      _wheelForce.addScaled(_wheelRight, latForce);
      _totalForce.add(_wheelForce);

      _torqueArm.setValues(_leverArm.x, _leverArm.y * 0.48, _leverArm.z);
      _torqueArm.crossInto(_wheelForce, _crossTmp);
      _totalTorque.add(_crossTmp);
    }

    // 6. Nitro boost force and drift recharge loop.
    final canBoost = allowMotion && input.nitro && state.nitroFuel > 0.005;
    if (canBoost) {
      state.isBoosting = true;
      final drain = (spec.nitroDrainPerSec / spec.nitroCapacity) * stepDt;
      state.nitroFuel = (state.nitroFuel - drain).clamp(0.0, 1.0);
      _totalForce.addScaled(state.forward, spec.nitroBoostForce);
    } else {
      state.isBoosting = false;
    }

    final driftingNow =
        allowMotion &&
        groundedCount >= 2 &&
        speedKmh > 28.0 &&
        (driftAngle.abs() > 0.21 ||
            (handbrakeActive && driftAngle.abs() > 0.12));
    if (driftingNow) {
      state.isDrifting = true;
      state.driftDuration += stepDt;
      state.driftScoreBuffer += (speedKmh * driftAngle.abs() * 14.0 * stepDt);
      final charge =
          (spec.nitroChargeDriftPerSec / spec.nitroCapacity) * stepDt;
      state.nitroFuel = (state.nitroFuel + charge).clamp(0.0, 1.0);
    } else {
      state.isDrifting = false;
      state.driftDuration = 0.0;
      state.driftScoreBuffer = 0.0;
    }

    // 7. Aerodynamic drag & downforce.
    if (speedSq > 1e-4) {
      final speed = math.sqrt(speedSq);
      final dragMag =
          0.5 * _airDensity * spec.dragCoefficient * spec.frontalArea * speedSq;
      _totalForce.addScaled(state.velocity, -dragMag / speed);
      _totalForce.addScaled(_worldUp, -downforce);
    }

    // 8. Mild upright/pitch/roll stability spring prevents endless curb flips.
    final tiltX = state.up.dot(_worldUp);
    if (tiltX < 0.999) {
      state.up.crossInto(_worldUp, _crossTmp);
      final uprightGain = groundedCount >= 2 ? 18500.0 : 9500.0;
      _totalTorque.addScaled(_crossTmp, uprightGain);
    }

    // 9. Integrate linear velocity and position.
    state.velocity.addScaled(_totalForce, _invMass * stepDt);

    // Gentle speed ceiling safeguard for extreme boost stacks.
    if (state.velocity.length2 > 140.0 * 140.0) {
      state.velocity.scale(140.0 / state.velocity.length);
    }

    state.position.addScaled(state.velocity, stepDt);

    // Hard ground clearance floor keeps the chassis from ever tunneling.
    if (minFloorY > -1e8 && state.position.y < minFloorY) {
      state.position.y = minFloorY;
      if (state.velocity.y < 0.0) {
        state.velocity.y = 0.0;
      }
    }

    // 10. Integrate angular velocity in body frame and advance quaternion.
    _worldToLocal(state.angularVelocity, state.rotation, _localAngVel);
    _worldToLocal(_totalTorque, state.rotation, _localTorque);
    _localAngVel.x += _localTorque.x * _invInertiaPitch * stepDt;
    _localAngVel.y += _localTorque.y * _invInertiaYaw * stepDt;
    _localAngVel.z += _localTorque.z * _invInertiaRoll * stepDt;

    // Velocity-proportional angular damping for crisp, planted arcade feel.
    final pitchRollDamp = math.exp(-5.8 * stepDt);
    final yawDamp = math.exp(-(assists.steeringHelp ? 3.2 : 2.1) * stepDt);
    _localAngVel.x *= pitchRollDamp;
    _localAngVel.y *= yawDamp;
    _localAngVel.z *= pitchRollDamp;

    _localToWorld(_localAngVel, state.rotation, state.angularVelocity);

    final wx = state.angularVelocity.x;
    final wy = state.angularVelocity.y;
    final wz = state.angularVelocity.z;
    final qx = state.rotation.x;
    final qy = state.rotation.y;
    final qz = state.rotation.z;
    final qw = state.rotation.w;
    final halfDt = 0.5 * stepDt;

    // q += 0.5 * dt * (omega * q)
    final dqx = halfDt * (wy * qz - wz * qy + wx * qw);
    final dqy = halfDt * (wz * qx - wx * qz + wy * qw);
    final dqz = halfDt * (wx * qy - wy * qx + wz * qw);
    final dqw = halfDt * (-wx * qx - wy * qy - wz * qz);
    final nqx = qx + dqx;
    final nqy = qy + dqy;
    final nqz = qz + dqz;
    final nqw = qw + dqw;
    final qLenSq = nqx * nqx + nqy * nqy + nqz * nqz + nqw * nqw;
    if (qLenSq > 1e-12) {
      final invQLen = 1.0 / math.sqrt(qLenSq);
      state.rotation.setValues(
        nqx * invQLen,
        nqy * invQLen,
        nqz * invQLen,
        nqw * invQLen,
      );
    }

    // 11. NaN / world-bounds safety guard.
    if (!_isFiniteState() ||
        state.position.x.abs() > _worldMaxRadius ||
        state.position.z.abs() > _worldMaxRadius ||
        state.position.y < -50.0) {
      state.position.setFrom(_lastValidPos);
      state.rotation.setFrom(_lastValidRot);
      state.velocity.setZero();
      state.angularVelocity.setZero();
    } else {
      _lastValidPos.setFrom(state.position);
      _lastValidRot.setFrom(state.rotation);
    }

    // 12. Update final derived telemetry & wheel world anchors.
    _recomputeBasis();
    state.speedMs = state.velocity.length;
    state.speedKmh = state.speedMs * 3.6;

    _syncWheelWorldPositions();
  }

  /// Accumulates impact damage on [zoneIndex] (`0..3`: front/rear/left/right).
  void applyImpact(double impulse, int zoneIndex) {
    if (!impulse.isFinite || impulse <= 0.0) {
      return;
    }
    final clampedIndex = zoneIndex.clamp(0, state.damageZones.length - 1);
    final normalized = (impulse / (spec.massKg * 14.0)).clamp(0.0, 0.45);
    state.damageZones[clampedIndex] =
        (state.damageZones[clampedIndex] + normalized).clamp(0.0, 1.0);

    var sum = 0.0;
    for (var i = 0; i < state.damageZones.length; i++) {
      sum += state.damageZones[i];
    }
    state.totalDamage = (sum / state.damageZones.length).clamp(0.0, 1.0);
  }

  /// Resets vehicle physics state cleanly to [pos] facing [yawRad].
  void reset(vm.Vector3 pos, double yawRad) {
    state.reset(pos, yawRad);
    state.rpm = spec.idleRpm;
    _lastValidPos.setFrom(state.position);
    _lastValidRot.setFrom(state.rotation);
    _interpolatedPos.setFrom(state.position);
    _interpolatedRot.setFrom(state.rotation);
    _shiftCooldown = 0.0;
    _filteredLongAccel = 0.0;
    _filteredLatAccel = 0.0;
    _prevFwdSpeed = 0.0;
    _prevLatSpeed = 0.0;
    for (var i = 0; i < 4; i++) {
      _suspForces[i] = 0.0;
      _wheelLoads[i] = 0.0;
      _compMeters[i] = 0.0;
    }
    _syncWheelWorldPositions();
  }

  void _syncWheelWorldPositions() {
    final restLen = spec.suspensionRestLength;
    for (var i = 0; i < 4; i++) {
      final wheel = state.wheels[i];
      _mountWorld.setFrom(wheel.localOffset);
      VehicleState.rotateByQuaternion(state.rotation, _mountWorld);
      _mountWorld.add(state.position);
      final ext = restLen * (1.0 - wheel.compression);
      wheel.worldPos.setFrom(_mountWorld);
      wheel.worldPos.addScaled(state.up, -ext);
    }
  }

  /// Updates [interpolatedPosition] and [interpolatedRotation] for rendering.
  void updateInterpolatedPose(double alpha) {
    state.computeInterpolated(alpha, _interpolatedPos, _interpolatedRot);
  }

  double _activeGearRatio(int gear) {
    if (gear == -1) {
      return spec.reverseRatio;
    }
    if (gear <= 0) {
      return 0.0;
    }
    final index = (gear - 1).clamp(0, spec.gearRatios.length - 1);
    return spec.gearRatios[index];
  }

  double _sampleTorqueCurve(double rpm) {
    final norm =
        ((rpm - spec.idleRpm) / math.max(1.0, spec.redlineRpm - spec.idleRpm))
            .clamp(0.0, 1.0);
    // Smooth curve: 0.68 off-idle, peaking at 1.0 near 65% redline, 0.80 at top.
    final peakDelta = norm - 0.65;
    final multiplier = peakDelta <= 0.0
        ? 1.0 - (peakDelta * peakDelta) * 0.76
        : 1.0 - (peakDelta * peakDelta) * 1.63;
    return spec.peakTorqueNm * multiplier.clamp(0.65, 1.0);
  }

  void _recomputeBasis() {
    state.right.setValues(1.0, 0.0, 0.0);
    VehicleState.rotateByQuaternion(state.rotation, state.right);
    state.up.setValues(0.0, 1.0, 0.0);
    VehicleState.rotateByQuaternion(state.rotation, state.up);
    state.forward.setValues(0.0, 0.0, -1.0);
    VehicleState.rotateByQuaternion(state.rotation, state.forward);
  }

  void _worldToLocal(vm.Vector3 world, vm.Quaternion q, vm.Vector3 out) {
    // Inverse of unit quaternion is conjugate (-x, -y, -z, w).
    final qx = -q.x;
    final qy = -q.y;
    final qz = -q.z;
    final qw = q.w;
    final vx = world.x;
    final vy = world.y;
    final vz = world.z;

    final tx = 2.0 * (qy * vz - qz * vy);
    final ty = 2.0 * (qz * vx - qx * vz);
    final tz = 2.0 * (qx * vy - qy * vx);
    out.setValues(
      vx + qw * tx + (qy * tz - qz * ty),
      vy + qw * ty + (qz * tx - qx * tz),
      vz + qw * tz + (qx * ty - qy * tx),
    );
  }

  void _localToWorld(vm.Vector3 local, vm.Quaternion q, vm.Vector3 out) {
    final qx = q.x;
    final qy = q.y;
    final qz = q.z;
    final qw = q.w;
    final vx = local.x;
    final vy = local.y;
    final vz = local.z;

    final tx = 2.0 * (qy * vz - qz * vy);
    final ty = 2.0 * (qz * vx - qx * vz);
    final tz = 2.0 * (qx * vy - qy * vx);
    out.setValues(
      vx + qw * tx + (qy * tz - qz * ty),
      vy + qw * ty + (qz * tx - qx * tz),
      vz + qw * tz + (qx * ty - qy * tx),
    );
  }

  bool _isFiniteState() {
    return state.position.x.isFinite &&
        state.position.y.isFinite &&
        state.position.z.isFinite &&
        state.velocity.x.isFinite &&
        state.velocity.y.isFinite &&
        state.velocity.z.isFinite &&
        state.angularVelocity.x.isFinite &&
        state.angularVelocity.y.isFinite &&
        state.angularVelocity.z.isFinite &&
        state.rotation.x.isFinite &&
        state.rotation.y.isFinite &&
        state.rotation.z.isFinite &&
        state.rotation.w.isFinite;
  }
}
