import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import '../race/race_rules.dart';
import '../vehicle/vehicle.dart';
import '../world/world.dart';

/// AI opponent pacing and error-profile presets.
enum AiDifficulty {
  /// Forgiving pace with noticeable wide lines and early lifts.
  rookie,

  /// Competitive club-racer pace with minor imperfections.
  pro,

  /// High-commitment pace near the track speed envelope.
  apex,

  /// Precision void-tier pace with zero deliberate mistakes.
  voidTier,
}

/// Zero-allocation spline-following arcade AI driver.
///
/// Uses speed-scaled lookahead steering, 90m curvature-based braking scans,
/// lateral overtaking avoidance, stuck reverse-recovery, subtle deterministic
/// mistakes, and mild optional catch-up balancing.
final class AiDriver {
  /// Creates an AI driver with configurable difficulty, bias, and seed.
  AiDriver({
    AiDifficulty difficulty = AiDifficulty.pro,
    this.seed = 1,
    double laneOffsetBias = 0.0,
    this.catchUpEnabled = true,
    double? skillFactor,
  }) : _difficulty = difficulty,
       _laneOffsetBias = laneOffsetBias.clamp(-0.55, 0.55),
       _skillFactor = (skillFactor ?? defaultSkillFor(difficulty)).clamp(
         0.72,
         1.05,
       ),
       _rngState = _normalizeSeed(seed);

  static const double _minLookaheadM = 14.0;
  static const double _maxLookaheadM = 32.0;
  static const double _brakeScanDistM = 90.0;
  static const double _overtakeForwardM = 26.0;
  static const double _overtakeLateralM = 2.8;
  static const double _stuckSpeedMs = 2.6;
  static const double _stuckTriggerSec = 1.25;
  static const double _recoverDurationSec = 1.15;
  static const double _catchUpRangeM = 180.0;
  static const double _catchUpMaxDelta = 0.08;

  AiDifficulty _difficulty;

  /// Deterministic PRNG seed controlling subtle racing-line mistakes.
  final int seed;

  double _laneOffsetBias;

  /// Whether mild ±8% catch-up speed scaling relative to the player is active.
  bool catchUpEnabled;

  double _skillFactor;
  int _rngState;

  // Pre-allocated scratch vectors (zero allocations inside computeInput).
  final vm.Vector3 _targetPos = vm.Vector3.zero();
  final vm.Vector3 _toTarget = vm.Vector3.zero();
  final vm.Vector3 _relOther = vm.Vector3.zero();

  // Internal runtime state.
  double _currentLaneOffsetM = 0.0;
  double _overtakeOffsetM = 0.0;
  double _stuckTimerSec = 0.0;
  double _recoverTimerSec = 0.0;
  double _recoverSteer = 0.0;
  int _recoverCount = 0;
  double _mistakeCooldownSec = 4.0;
  double _mistakeRemainingSec = 0.0;
  double _mistakeLaneBias = 0.0;
  double _mistakeThrottleScale = 1.0;

  /// Active difficulty preset.
  AiDifficulty get difficulty => _difficulty;

  /// Normalized preferred racing-line lateral bias in `[-0.55, +0.55]`.
  double get laneOffsetBias => _laneOffsetBias;

  set laneOffsetBias(double value) {
    _laneOffsetBias = value.clamp(-0.55, 0.55);
  }

  /// Corner-speed multiplier in `[0.72, 1.05]`.
  double get skillFactor => _skillFactor;

  set skillFactor(double value) {
    _skillFactor = value.clamp(0.72, 1.05);
  }

  /// Whether the driver is currently performing a stuck reverse-recovery move.
  bool get isRecovering => _recoverTimerSec > 0.0;

  /// Returns the baseline skill multiplier for [difficulty].
  static double defaultSkillFor(AiDifficulty difficulty) {
    switch (difficulty) {
      case AiDifficulty.rookie:
        return 0.76;
      case AiDifficulty.pro:
        return 0.88;
      case AiDifficulty.apex:
        return 0.97;
      case AiDifficulty.voidTier:
        return 1.04;
    }
  }

  /// Updates [difficulty] and optionally overrides [skillFactor].
  void setDifficulty(AiDifficulty difficulty, {double? skillFactor}) {
    _difficulty = difficulty;
    _skillFactor = (skillFactor ?? defaultSkillFor(difficulty)).clamp(
      0.72,
      1.05,
    );
  }

  /// Resets internal steering smoothing, recovery, and mistake timers.
  void reset() {
    _rngState = _normalizeSeed(seed);
    _currentLaneOffsetM = 0.0;
    _overtakeOffsetM = 0.0;
    _stuckTimerSec = 0.0;
    _recoverTimerSec = 0.0;
    _recoverSteer = 0.0;
    _recoverCount = 0;
    _mistakeCooldownSec = 3.0 + _nextUnitRandom() * 3.5;
    _mistakeRemainingSec = 0.0;
    _mistakeLaneBias = 0.0;
    _mistakeThrottleScale = 1.0;
  }

  /// Computes zero-allocation driving controls for [car] and writes [outInput].
  void computeInput({
    required double dt,
    required SplineTrack track,
    required VehiclePhysics car,
    required RacerProgress progress,
    required List<VehiclePhysics> otherCars,
    required double playerTotalProgress,
    required VehicleInput outInput,
    bool allowRecovery = true,
  }) {
    outInput.clear();
    if (!dt.isFinite || dt <= 0.0 || track.samples.isEmpty) {
      return;
    }

    if (progress.eliminated) {
      outInput.brake = 0.9;
      return;
    }

    final samples = track.samples;
    final sampleCount = samples.length;
    final pos = car.state.position;
    final currentIdx = track.findClosestSampleIndex(
      pos.x,
      pos.z,
      hintIndex: progress.lastSampleIndex,
    );
    final currentSample = samples[currentIdx];
    final speedMs = car.state.speedMs;

    // Post-finish gentle coast down to keep finished cars off barriers.
    if (progress.finished) {
      _steerTowardSample(
        track: track,
        car: car,
        currentIdx: currentIdx,
        lookaheadM: 18.0,
        desiredOffsetM: _laneOffsetBias * currentSample.halfWidth * 0.5,
        dt: dt,
        outInput: outInput,
      );
      if (speedMs > 16.0) {
        outInput.brake = 0.28;
      } else if (speedMs < 10.0) {
        outInput.throttle = 0.22;
      }
      return;
    }

    // 1. Update deterministic subtle mistakes (rookie/pro primarily).
    _updateMistakeTimer(dt);

    // 2. Mild toggleable catch-up assist (±8% speed scaling vs. player).
    var catchUpScale = 1.0;
    if (catchUpEnabled) {
      final gap = playerTotalProgress - progress.totalProgress;
      final normalizedGap = (gap / _catchUpRangeM).clamp(-1.0, 1.0);
      catchUpScale = 1.0 + normalizedGap * _catchUpMaxDelta;
    }
    final effectiveSkill = (_skillFactor * catchUpScale).clamp(0.68, 1.12);

    // 3. Measure current lateral offset & handle off-track return bias.
    _relOther.setFrom(pos);
    _relOther.sub(currentSample.position);
    final carLatM = _relOther.dot(currentSample.right);
    final halfCarW = car.spec.bodyWidth * 0.5;
    final safeHalfWidth = math.max(
      1.2,
      currentSample.halfWidth - halfCarW - 1.15,
    );
    final offTrack = carLatM.abs() > currentSample.halfWidth * 0.92;

    // 4. Overtaking lane offset detection against slower cars ahead.
    final desiredOvertakeM = offTrack
        ? 0.0
        : _computeOvertakeOffset(
            car: car,
            sample: currentSample,
            carLatM: carLatM,
            safeHalfWidth: safeHalfWidth,
            otherCars: otherCars,
          );
    final overtakeAlpha = 1.0 - math.exp(-4.2 * dt);
    _overtakeOffsetM += (desiredOvertakeM - _overtakeOffsetM) * overtakeAlpha;

    // 5. Lookahead steering toward smooth racing line.
    final lookaheadM = offTrack
        ? 9.0
        : (_minLookaheadM + speedMs * 0.40).clamp(
            _minLookaheadM,
            _maxLookaheadM,
          );
    final baseLaneNorm = offTrack ? 0.0 : (_laneOffsetBias + _mistakeLaneBias);
    final desiredOffsetM = (baseLaneNorm * safeHalfWidth + _overtakeOffsetM)
        .clamp(-safeHalfWidth, safeHalfWidth);

    final headingError = _steerTowardSample(
      track: track,
      car: car,
      currentIdx: currentIdx,
      lookaheadM: lookaheadM,
      desiredOffsetM: desiredOffsetM,
      dt: dt,
      outInput: outInput,
    );

    // 6. Stuck reverse-and-steer recovery so AI completes all generated tracks.
    if (allowRecovery) {
      if (_recoverTimerSec > 0.0) {
        _recoverTimerSec = math.max(0.0, _recoverTimerSec - dt);
        outInput.throttle = 0.0;
        outInput.brake = 0.9;
        outInput.steer = _recoverSteer;
        outInput.nitro = false;
        if (_recoverTimerSec == 0.0) {
          _stuckTimerSec = 0.0;
        }
        return;
      }

      if (speedMs < _stuckSpeedMs) {
        _stuckTimerSec += dt;
        if (_stuckTimerSec >= _stuckTriggerSec) {
          _recoverCount++;
          _recoverTimerSec = _recoverCount.isOdd
              ? _recoverDurationSec
              : _recoverDurationSec + 0.45;
          // Alternate turn direction on repeated stuck cycles so a car wedged
          // nose-first against a barrier always breaks free.
          final baseSteer = carLatM.abs() > currentSample.halfWidth * 0.85
              ? (carLatM >= 0.0 ? 1.0 : -1.0)
              : (headingError >= 0.0 ? -1.0 : 1.0);
          _recoverSteer = _recoverCount.isOdd ? baseSteer : -baseSteer;
          outInput.throttle = 0.0;
          outInput.brake = 0.9;
          outInput.steer = _recoverSteer;
          return;
        }
      } else {
        _stuckTimerSec = math.max(0.0, _stuckTimerSec - dt * 2.0);
        if (speedMs > 8.0) {
          _recoverCount = 0;
        }
      }
    } else {
      _stuckTimerSec = 0.0;
      _recoverTimerSec = 0.0;
      _recoverCount = 0;
    }

    // 7. Curvature-based braking scan up to 90m ahead.
    final comfortableDecel = (7.8 + 2.2 * effectiveSkill).clamp(7.0, 12.0);
    var targetSpeedMs = currentSample.recommendedSpeedMs * effectiveSkill;
    var scannedDist = 0.0;
    var idx = currentIdx;
    var prevS = currentSample.arcLength;

    for (
      var step = 0;
      step < sampleCount && scannedDist < _brakeScanDistM;
      step++
    ) {
      idx = (idx + 1) % sampleCount;
      final s = samples[idx];
      final segLen = SplineTrack.distanceAlongTrack(
        prevS,
        s.arcLength,
        track.totalLength,
      );
      if (segLen <= 1e-4) {
        continue;
      }
      scannedDist += segLen;
      prevS = s.arcLength;

      final cornerSafe = s.recommendedSpeedMs * effectiveSkill;
      final effectiveDist = math.max(0.0, scannedDist - 4.0);
      final vAllowed = math.sqrt(
        cornerSafe * cornerSafe + 2.0 * comfortableDecel * effectiveDist,
      );
      if (vAllowed < targetSpeedMs) {
        targetSpeedMs = vAllowed;
      }
    }

    // Trim target speed slightly during sharp heading corrections or off-track.
    final absErr = headingError.abs();
    if (absErr > 0.26) {
      final turnTrim = (1.0 - (absErr - 0.26) * 0.72).clamp(0.42, 1.0);
      targetSpeedMs *= turnTrim;
    }
    if (offTrack) {
      targetSpeedMs = math.min(targetSpeedMs, 26.0);
    }

    final speedOvershoot = speedMs - targetSpeedMs;
    if (speedOvershoot > 2.0) {
      outInput.throttle = 0.0;
      outInput.brake = ((speedOvershoot - 0.8) / 13.0).clamp(0.18, 1.0);
    } else if (speedOvershoot > 0.25) {
      outInput.throttle = (1.0 - speedOvershoot / 2.2).clamp(0.0, 0.85);
      outInput.brake = 0.0;
    } else {
      outInput.throttle = _mistakeThrottleScale;
      outInput.brake = 0.0;
    }

    // Gentle straights-only nitro usage on higher tiers.
    if (_difficulty != AiDifficulty.rookie &&
        absErr < 0.08 &&
        speedOvershoot < -6.0 &&
        !offTrack &&
        car.state.nitroFuel > 0.30 &&
        outInput.throttle > 0.90) {
      outInput.nitro = true;
    }
  }

  double _steerTowardSample({
    required SplineTrack track,
    required VehiclePhysics car,
    required int currentIdx,
    required double lookaheadM,
    required double desiredOffsetM,
    required double dt,
    required VehicleInput outInput,
  }) {
    final samples = track.samples;
    final sampleCount = samples.length;
    var accum = 0.0;
    var idx = currentIdx;
    var prevS = samples[idx].arcLength;

    for (var step = 0; step < sampleCount && accum < lookaheadM; step++) {
      final nextIdx = (idx + 1) % sampleCount;
      final segLen = SplineTrack.distanceAlongTrack(
        prevS,
        samples[nextIdx].arcLength,
        track.totalLength,
      );
      idx = nextIdx;
      prevS = samples[nextIdx].arcLength;
      accum += segLen;
    }

    final lookSample = samples[idx];
    final laneAlpha = 1.0 - math.exp(-5.0 * dt);
    _currentLaneOffsetM += (desiredOffsetM - _currentLaneOffsetM) * laneAlpha;

    _targetPos.setFrom(lookSample.position);
    _targetPos.addScaled(lookSample.right, _currentLaneOffsetM);

    _toTarget.setFrom(_targetPos);
    _toTarget.sub(car.state.position);

    final localFwd = _toTarget.dot(car.state.forward);
    final localRight = _toTarget.dot(car.state.right);
    final headingError = math.atan2(localRight, localFwd);

    if (localFwd < -0.5) {
      outInput.steer = localRight >= 0.0 ? 1.0 : -1.0;
    } else {
      final speedScale = (car.state.speedMs / 65.0).clamp(0.0, 1.0);
      final steerGain = 2.45 - speedScale * 0.55;
      outInput.steer = (headingError * steerGain).clamp(-1.0, 1.0);
    }
    return headingError;
  }

  double _computeOvertakeOffset({
    required VehiclePhysics car,
    required TrackSample sample,
    required double carLatM,
    required double safeHalfWidth,
    required List<VehiclePhysics> otherCars,
  }) {
    final myFwdSpeed = car.state.velocity.dot(sample.tangent);
    var closestFwd = _overtakeForwardM + 1.0;
    var blockerLatM = 0.0;
    var foundBlocker = false;

    for (var i = 0; i < otherCars.length; i++) {
      final other = otherCars[i];
      if (identical(other, car)) {
        continue;
      }
      _relOther.setFrom(other.state.position);
      _relOther.sub(car.state.position);

      final fwdDist = _relOther.dot(sample.tangent);
      if (fwdDist <= 0.5 || fwdDist >= _overtakeForwardM) {
        continue;
      }
      final latDiff = _relOther.dot(sample.right);
      if (latDiff.abs() >= _overtakeLateralM) {
        continue;
      }

      final otherFwdSpeed = other.state.velocity.dot(sample.tangent);
      if (otherFwdSpeed > myFwdSpeed + 3.5) {
        continue;
      }

      if (fwdDist < closestFwd) {
        closestFwd = fwdDist;
        blockerLatM = carLatM + latDiff;
        foundBlocker = true;
      }
    }

    if (!foundBlocker) {
      return 0.0;
    }

    final rightSpace = safeHalfWidth - blockerLatM;
    final leftSpace = safeHalfWidth + blockerLatM;
    final passRight = rightSpace >= leftSpace;
    const clearance = 3.4;
    final desiredTargetLat = passRight
        ? math.min(safeHalfWidth, blockerLatM + clearance)
        : math.max(-safeHalfWidth, blockerLatM - clearance);
    return desiredTargetLat - _laneOffsetBias * safeHalfWidth;
  }

  void _updateMistakeTimer(double dt) {
    double liftMagnitude;
    double laneMagnitude;
    double baseCooldown;
    switch (_difficulty) {
      case AiDifficulty.rookie:
        liftMagnitude = 0.28;
        laneMagnitude = 0.22;
        baseCooldown = 3.5;
      case AiDifficulty.pro:
        liftMagnitude = 0.12;
        laneMagnitude = 0.10;
        baseCooldown = 5.5;
      case AiDifficulty.apex:
        liftMagnitude = 0.04;
        laneMagnitude = 0.04;
        baseCooldown = 8.0;
      case AiDifficulty.voidTier:
        _mistakeThrottleScale = 1.0;
        _mistakeLaneBias = 0.0;
        return;
    }

    if (_mistakeRemainingSec > 0.0) {
      _mistakeRemainingSec -= dt;
      if (_mistakeRemainingSec <= 0.0) {
        _mistakeRemainingSec = 0.0;
        _mistakeThrottleScale = 1.0;
        _mistakeLaneBias = 0.0;
        _mistakeCooldownSec = baseCooldown + _nextUnitRandom() * 4.0;
      }
      return;
    }

    _mistakeCooldownSec -= dt;
    if (_mistakeCooldownSec <= 0.0) {
      _mistakeRemainingSec = 0.35 + _nextUnitRandom() * 0.40;
      final r = _nextUnitRandom();
      if (r < 0.5) {
        _mistakeThrottleScale = 1.0 - liftMagnitude;
        _mistakeLaneBias = 0.0;
      } else {
        _mistakeThrottleScale = 1.0;
        _mistakeLaneBias =
            (_nextUnitRandom() < 0.5 ? -1.0 : 1.0) * laneMagnitude;
      }
    }
  }

  double _nextUnitRandom() {
    // xorshift32: zero-allocation deterministic PRNG.
    var x = _rngState;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    _rngState = x & 0x7FFFFFFF;
    return _rngState / 0x7FFFFFFF;
  }

  static int _normalizeSeed(int seed) {
    final s = seed & 0x7FFFFFFF;
    return s == 0 ? 0x5A17C3 : s;
  }
}