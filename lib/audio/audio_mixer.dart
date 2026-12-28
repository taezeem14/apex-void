import 'dart:math' as math;

import 'audio_settings.dart';

/// Zero-allocation real-time audio mixer driven by live vehicle telemetry.
///
/// All outputs are stored as mutable scalar fields updated in place during
/// [update] so frame-rate ticks never allocate memory. Raw layer gains live in
/// `[0.0, 1.0]` before volume sliders; matching `*Output` fields apply the
/// active [settings] bus multipliers and mute flag.
final class AudioMixer {
  /// Creates a mixer with optional initial [settings] and tuning thresholds.
  AudioMixer({
    AudioSettings settings = const AudioSettings(),
    this.windReferenceSpeedMs = 78.0,
    this.impactThreshold = 0.08,
    this.impactFullScale = 1.0,
    this.impactCooldownSec = 0.14,
  }) : assert(windReferenceSpeedMs > 0.0, 'windReferenceSpeedMs must be > 0'),
       assert(impactFullScale > 0.0, 'impactFullScale must be > 0'),
       assert(impactCooldownSec >= 0.0, 'impactCooldownSec must be >= 0'),
       _settings = settings;

  /// Speed in m/s at which squared aerodynamic wind gain reaches `1.0`.
  final double windReferenceSpeedMs;

  /// Minimum normalized impulse `[0.0..1.0]` required to trigger an impact.
  final double impactThreshold;

  /// Impulse divisor converting caller units into normalized `[0.0..1.0]`.
  final double impactFullScale;

  /// Minimum delay in seconds between consecutive impact transient triggers.
  final double impactCooldownSec;

  AudioSettings _settings;

  /// Active volume sliders and mute state applied to `*Output` gains.
  AudioSettings get settings => _settings;
  set settings(AudioSettings value) {
    _settings = value;
  }

  // ---------------------------------------------------------------------------
  // Engine layer state (sub-bass rumble, mid growl, high scream, turbo whine).
  // ---------------------------------------------------------------------------

  /// Smoothed ratio of engine RPM to redline RPM (typically `0.0..1.15`).
  double rpmNormalized = 0.0;

  /// Raw sub-bass engine rumble layer gain in `[0.0, 1.0]`.
  double engineSubGain = 0.0;

  /// Sub-bass rumble playback pitch ratio.
  double engineSubPitch = 0.6;

  /// Raw mid-range engine growl layer gain in `[0.0, 1.0]`.
  double engineMidGain = 0.0;

  /// Mid-range growl playback pitch ratio.
  double engineMidPitch = 0.8;

  /// Raw high-RPM engine scream layer gain in `[0.0, 1.0]`.
  double engineHighGain = 0.0;

  /// High-RPM scream playback pitch ratio.
  double engineHighPitch = 0.9;

  /// Raw turbo/nitro whine layer gain in `[0.0, 1.0]`.
  double turboWhineGain = 0.0;

  /// Turbo/nitro whine playback pitch ratio.
  double turboWhinePitch = 0.95;

  // ---------------------------------------------------------------------------
  // Surface, aero, impact, crowd, and adaptive music state.
  // ---------------------------------------------------------------------------

  /// Raw tyre squeal gain in `[0.0, 1.0]`.
  double tyreSquealGain = 0.0;

  /// Tyre squeal playback pitch ratio.
  double tyreSquealPitch = 0.9;

  /// Raw aerodynamic wind rush gain in `[0.0, 1.0]`, scaling with `speedMs^2`.
  double windGain = 0.0;

  /// Wind rush playback pitch ratio.
  double windPitch = 0.8;

  /// `true` only on the update step where a new impact transient should fire.
  bool impactTriggered = false;

  /// Normalized intensity `[0.0, 1.0]` of the most recent triggered impact.
  double impactGain = 0.0;

  /// Playback pitch ratio for the triggered impact thud.
  double impactPitch = 1.0;

  /// Remaining cooldown in seconds before another impact can trigger.
  double impactCooldownRemaining = 0.0;

  /// Raw trackside crowd swell gain in `[0.0, 1.0]`.
  double crowdGain = 0.0;

  /// Adaptive electronic music intensity in `[0.0, 1.0]`.
  double musicIntensity = 0.0;

  /// Raw adaptive music bed gain in `[0.0, 1.0]`.
  double musicGain = 0.0;

  /// Normalized filter cutoff cue `[0.0, 1.0]` opening with [musicIntensity].
  double musicFilterCutoffNorm = 0.25;

  // ---------------------------------------------------------------------------
  // Bus-attenuated final output gains (`rawGain * settings.effective*`).
  // ---------------------------------------------------------------------------

  /// Final engine sub-bass output gain after settings and mute.
  double engineSubOutput = 0.0;

  /// Final engine mid-growl output gain after settings and mute.
  double engineMidOutput = 0.0;

  /// Final engine high-scream output gain after settings and mute.
  double engineHighOutput = 0.0;

  /// Final turbo/nitro whine output gain after settings and mute.
  double turboWhineOutput = 0.0;

  /// Final tyre squeal output gain after settings and mute.
  double tyreSquealOutput = 0.0;

  /// Final wind rush output gain after settings and mute.
  double windOutput = 0.0;

  /// Final impact transient output gain after settings and mute.
  double impactOutput = 0.0;

  /// Final crowd swell output gain after settings and mute.
  double crowdOutput = 0.0;

  /// Final adaptive music bed output gain after settings and mute.
  double musicOutput = 0.0;

  double _smoothedTurbo = 0.0;
  double _smoothedFinishSwell = 0.0;

  /// Updates all layer gains, pitch ratios, triggers, and bus outputs in place.
  ///
  /// Performs zero heap allocations. Non-finite inputs are safely clamped to 0.
  void update({
    required double dt,
    required double rpm,
    required double redlineRpm,
    required double throttle,
    required bool isBoosting,
    required double maxSkidIntensity,
    required double speedMs,
    required double impactImpulse,
    required bool isDrifting,
    required double crowdProximity,
    required double raceIntensity,
    bool raceFinished = false,
  }) {
    final safeDt = _sanitizeNonNegative(dt);
    final safeRedline = redlineRpm.isFinite && redlineRpm > 1.0
        ? redlineRpm
        : 8000.0;
    final targetRpmNorm = _clamp(
      _sanitizeNonNegative(rpm) / safeRedline,
      0.0,
      1.25,
    );
    final safeThrottle = _clamp01(throttle);
    final safeSkid = _clamp01(maxSkidIntensity);
    final safeSpeed = _sanitizeNonNegative(speedMs);
    final safeCrowd = _clamp01(crowdProximity);
    final safeRace = _clamp01(raceIntensity);
    final safeImpulse = _sanitizeNonNegative(impactImpulse) / impactFullScale;

    final fastAlpha = _smoothingAlpha(safeDt, 24.0);
    final medAlpha = _smoothingAlpha(safeDt, 12.0);
    final slowAlpha = _smoothingAlpha(safeDt, 3.5);

    // 1. Engine RPM blending (sub-bass rumble -> mid growl -> high scream).
    rpmNormalized = _lerp(rpmNormalized, targetRpmNorm, fastAlpha);
    final r = _clamp01(rpmNormalized);
    final overRev = rpmNormalized > 1.0
        ? _clamp01((rpmNormalized - 1.0) / 0.25)
        : 0.0;
    final load = 0.55 + 0.45 * safeThrottle + (isBoosting ? 0.12 : 0.0);

    final rawSub = (1.0 - _smoothstep(0.18, 0.72, r)) * (0.72 + 0.28 * load);
    final midIn = _smoothstep(0.08, 0.42, r);
    final midOut = 1.0 - 0.52 * _smoothstep(0.68, 1.0, r);
    final rawMid = midIn * midOut * load;
    final rawHigh =
        _smoothstep(0.42, 0.94, r) * (0.65 + 0.35 * safeThrottle) +
        0.15 * overRev;

    engineSubGain = _clamp01(rawSub);
    engineMidGain = _clamp01(rawMid);
    engineHighGain = _clamp01(rawHigh);

    engineSubPitch = 0.58 + 0.85 * rpmNormalized;
    engineMidPitch = 0.72 + 1.15 * rpmNormalized;
    engineHighPitch = 0.82 + 1.48 * rpmNormalized;

    // Turbo / nitro whine spools smoothly with RPM+throttle and spikes on boost.
    final turboTarget = isBoosting
        ? _clamp01(0.68 + 0.32 * r)
        : _clamp01(_smoothstep(0.45, 1.0, r) * safeThrottle * 0.55);
    _smoothedTurbo = _lerp(_smoothedTurbo, turboTarget, medAlpha);
    turboWhineGain = _clamp01(_smoothedTurbo);
    turboWhinePitch = 0.88 + 0.95 * r + (isBoosting ? 0.42 : 0.0);

    // 2. Tyre squeal driven by maxSkidIntensity with drift harmonic lift.
    final driftBonus = isDrifting && safeSpeed > 3.0 ? 0.18 : 0.0;
    final speedFactor = _smoothstep(1.5, 12.0, safeSpeed);
    final squealTarget = safeSkid > 0.02
        ? _clamp01((safeSkid + driftBonus) * speedFactor)
        : 0.0;
    tyreSquealGain = _lerp(tyreSquealGain, squealTarget, fastAlpha);
    tyreSquealPitch =
        0.86 + 0.38 * safeSkid + 0.14 * _clamp01(safeSpeed / 60.0);

    // 3. Wind rush scaled quadratically with vehicle speed.
    final speedNorm = _clamp01(safeSpeed / windReferenceSpeedMs);
    final windTarget = speedNorm * speedNorm;
    windGain = _lerp(windGain, windTarget, medAlpha);
    windPitch = 0.75 + 0.90 * speedNorm;

    // 4. Impact transient trigger with cooldown gating.
    impactCooldownRemaining = math.max(0.0, impactCooldownRemaining - safeDt);
    impactTriggered = false;
    if (safeImpulse >= impactThreshold && impactCooldownRemaining <= 0.0) {
      final normImpact = _clamp01(
        (safeImpulse - impactThreshold) / math.max(0.01, 1.0 - impactThreshold),
      );
      impactTriggered = true;
      impactGain = _clamp01(0.28 + 0.72 * normImpact);
      impactPitch = 1.18 - 0.38 * normImpact;
      impactCooldownRemaining = impactCooldownSec;
    } else if (impactGain > 0.0) {
      impactGain = math.max(0.0, impactGain - safeDt * 6.0);
    }

    // 5. Crowd swell near start/finish gantry and dramatic surge on finish.
    final finishTarget = raceFinished ? 1.0 : 0.0;
    _smoothedFinishSwell = _lerp(_smoothedFinishSwell, finishTarget, slowAlpha);
    final crowdTarget = _clamp01(
      safeCrowd * (0.45 + 0.45 * speedNorm + 0.10 * safeRace) +
          _smoothedFinishSwell * 0.85,
    );
    crowdGain = _lerp(crowdGain, crowdTarget, slowAlpha);

    // 6. Adaptive electronic music intensity from race tension, speed, boost.
    final musicTarget = _clamp01(
      0.16 +
          0.44 * safeRace +
          0.22 * speedNorm +
          (isDrifting ? 0.08 : 0.0) +
          (isBoosting ? 0.16 : 0.0) +
          _smoothedFinishSwell * 0.12,
    );
    musicIntensity = _lerp(musicIntensity, musicTarget, slowAlpha);
    musicGain = _clamp01(0.60 + 0.40 * musicIntensity);
    musicFilterCutoffNorm = _clamp01(0.25 + 0.75 * musicIntensity);

    // 7. Apply bus settings and global mute once per tick.
    final engineBus = _settings.effectiveEngine;
    final sfxBus = _settings.effectiveSfx;
    final musicBus = _settings.effectiveMusic;
    final crowdBus = _settings.effectiveCrowd;

    engineSubOutput = engineSubGain * engineBus;
    engineMidOutput = engineMidGain * engineBus;
    engineHighOutput = engineHighGain * engineBus;
    turboWhineOutput = turboWhineGain * engineBus;
    tyreSquealOutput = tyreSquealGain * sfxBus;
    windOutput = windGain * sfxBus;
    impactOutput = impactGain * sfxBus;
    crowdOutput = crowdGain * crowdBus;
    musicOutput = musicGain * musicBus;
  }

  /// Resets all smoothed levels, cooldowns, and outputs to silence.
  void reset() {
    rpmNormalized = 0.0;
    engineSubGain = 0.0;
    engineSubPitch = 0.6;
    engineMidGain = 0.0;
    engineMidPitch = 0.8;
    engineHighGain = 0.0;
    engineHighPitch = 0.9;
    turboWhineGain = 0.0;
    turboWhinePitch = 0.95;
    tyreSquealGain = 0.0;
    tyreSquealPitch = 0.9;
    windGain = 0.0;
    windPitch = 0.8;
    impactTriggered = false;
    impactGain = 0.0;
    impactPitch = 1.0;
    impactCooldownRemaining = 0.0;
    crowdGain = 0.0;
    musicIntensity = 0.0;
    musicGain = 0.0;
    musicFilterCutoffNorm = 0.25;
    engineSubOutput = 0.0;
    engineMidOutput = 0.0;
    engineHighOutput = 0.0;
    turboWhineOutput = 0.0;
    tyreSquealOutput = 0.0;
    windOutput = 0.0;
    impactOutput = 0.0;
    crowdOutput = 0.0;
    musicOutput = 0.0;
    _smoothedTurbo = 0.0;
    _smoothedFinishSwell = 0.0;
  }

  static double _smoothingAlpha(double dt, double rate) {
    if (dt <= 0.0) {
      return 1.0;
    }
    return 1.0 - math.exp(-rate * dt);
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  static double _smoothstep(double edge0, double edge1, double x) {
    final denom = edge1 - edge0;
    if (denom <= 0.0) {
      return x >= edge1 ? 1.0 : 0.0;
    }
    final t = _clamp01((x - edge0) / denom);
    return t * t * (3.0 - 2.0 * t);
  }

  static double _sanitizeNonNegative(double value) {
    if (!value.isFinite || value <= 0.0) {
      return 0.0;
    }
    return value;
  }

  static double _clamp01(double value) => _clamp(value, 0.0, 1.0);

  static double _clamp(double value, double minValue, double maxValue) {
    if (!value.isFinite) {
      return minValue;
    }
    if (value < minValue) {
      return minValue;
    }
    if (value > maxValue) {
      return maxValue;
    }
    return value;
  }
}