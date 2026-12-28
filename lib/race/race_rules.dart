import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import '../vehicle/vehicle.dart';
import '../world/world.dart';
import 'race_standings.dart';

/// Playable APEX//VOID race and session modes.
enum GameMode {
  /// Standard grid race against 7 AI opponents.
  quickRace,

  /// Multi-event championship progression mode.
  championship,

  /// Solo hot-lap session against target/best lap times.
  timeTrial,

  /// Drift-score focused event across track laps.
  driftChallenge,

  /// Periodic last-place elimination survival race.
  elimination,

  /// Open driving without lap finish termination.
  freeRoam,
}

/// High-level lifecycle state of a race session.
enum RacePhase {
  /// Pre-start grid hold (`3, 2, 1, GO!`).
  countdown,

  /// Active race simulation.
  racing,

  /// Race completed for the player / session.
  finished,
}

/// Mutable per-racer timing, progression, and anti-cheat tracking state.
///
/// Allocated once per racer prior to racing so hot-loop updates perform zero
/// heap allocations.
final class RacerProgress {
  /// Creates a progress tracker for a single racer.
  RacerProgress({
    required this.id,
    required this.name,
    required this.isPlayer,
    this.lap = 1,
    this.position = 1,
  }) : sectorTimes = List<double>.filled(3, 0.0),
       lapTimes = <double>[];

  /// Stable unique racer identifier.
  final String id;

  /// Display name rendered on HUD and standings boards.
  final String name;

  /// Whether this entry belongs to the human player.
  final bool isPlayer;

  /// Current 1-based lap number.
  int lap;

  /// Next required checkpoint index inside `SplineTrack.checkpointIndices`.
  int nextCheckpoint = 0;

  /// Last matched track sample index (`-1` before first sample).
  int lastSampleIndex = -1;

  /// Current arc-length coordinate along the track spline in meters.
  double arcLength = 0.0;

  /// Monotonic combined race distance in meters used for standings & catch-up.
  double totalProgress = 0.0;

  /// Total elapsed race time in seconds (frozen when [finished] is `true`).
  double raceTimeSec = 0.0;

  /// Timestamp in seconds when the current lap began.
  double currentLapStartSec = 0.0;

  /// Fastest completed lap time in seconds (`double.infinity` if none yet).
  double bestLapSec = double.infinity;

  /// Most recently completed lap time in seconds (`0.0` if none yet).
  double lastLapSec = 0.0;

  /// Latest completed sector durations for `[S1, S2, S3]` in seconds.
  final List<double> sectorTimes;

  /// Fastest recorded individual sector time in seconds.
  double bestSectorSec = double.infinity;

  /// Whether the racer is currently driving opposite the track tangent.
  bool wrongWay = false;

  /// Whether the racer jumped the countdown start.
  bool falseStart = false;

  /// Remaining launch-hold penalty duration in seconds after a false start.
  double falseStartPenaltySec = 0.0;

  /// Whether the racer has completed the required lap count.
  bool finished = false;

  /// Whether the racer has been knocked out in [GameMode.elimination].
  bool eliminated = false;

  /// Accumulated banked + active drift score for this racer.
  double driftScore = 0.0;

  /// Current 1-based race standing position (`1..8`).
  int position;

  /// History of completed lap durations in seconds.
  final List<double> lapTimes;

  /// Whether all ordered checkpoints for the current lap have been cleared.
  bool allCheckpointsCleared = false;

  /// Next sector boundary index (`0..2`) awaiting timing split.
  int nextSector = 0;

  /// Timestamp in seconds when the active sector began.
  double currentSectorStartSec = 0.0;

  /// Signed forward distance accumulated during the current lap.
  double lapDistanceAccum = 0.0;

  /// Previous sample arc length used to detect forward crossings cleanly.
  double prevArcLength = 0.0;

  /// Previous `VehicleState.driftScoreBuffer` value for incremental accrual.
  double prevDriftBuffer = 0.0;

  /// Elimination round number when knocked out (`0` if still active).
  int eliminationRound = 0;

  /// Resets all mutable race state without reallocating backing lists.
  void reset() {
    lap = 1;
    nextCheckpoint = 0;
    lastSampleIndex = -1;
    arcLength = 0.0;
    totalProgress = 0.0;
    raceTimeSec = 0.0;
    currentLapStartSec = 0.0;
    bestLapSec = double.infinity;
    lastLapSec = 0.0;
    for (var i = 0; i < sectorTimes.length; i++) {
      sectorTimes[i] = 0.0;
    }
    bestSectorSec = double.infinity;
    wrongWay = false;
    falseStart = false;
    falseStartPenaltySec = 0.0;
    finished = false;
    eliminated = false;
    driftScore = 0.0;
    position = 1;
    lapTimes.clear();
    allCheckpointsCleared = false;
    nextSector = 0;
    currentSectorStartSec = 0.0;
    lapDistanceAccum = 0.0;
    prevArcLength = 0.0;
    prevDriftBuffer = 0.0;
    eliminationRound = 0;
  }
}

/// Authoritative race rules state machine for countdown, laps, sectors,
/// anti-cheat checkpoints, wrong-way flags, false starts, and elimination.
final class RaceRulesEngine {
  /// Creates a race rules engine configured for [mode] and [totalLaps].
  RaceRulesEngine({
    this.mode = GameMode.quickRace,
    this.totalLaps = 3,
    this.countdownDurationSec = 3.0,
    this.falseStartThrottleThreshold = 0.35,
    this.falseStartPenaltyDurationSec = 1.2,
    this.eliminationIntervalSec = 25.0,
    this.wrongWayDotThreshold = -0.35,
    this.wrongWayMinSpeedMs = 2.0,
    SplineTrack? track,
  }) : _track = track,
       countdownRemainingSec = countdownDurationSec,
       eliminationTimerSec = eliminationIntervalSec;

  /// Active race mode.
  GameMode mode;

  /// Number of laps required to finish (ignored in [GameMode.freeRoam]).
  int totalLaps;

  /// Duration of the pre-race countdown sequence in seconds.
  final double countdownDurationSec;

  /// Throttle fraction during countdown that triggers a false start.
  final double falseStartThrottleThreshold;

  /// Brief launch penalty duration in seconds applied on a false start.
  final double falseStartPenaltyDurationSec;

  /// Seconds between last-place knockouts in [GameMode.elimination].
  final double eliminationIntervalSec;

  /// Forward-vs-tangent dot product threshold for wrong-way detection.
  final double wrongWayDotThreshold;

  /// Minimum speed (m/s) required before wrong-way warnings trigger.
  final double wrongWayMinSpeedMs;

  /// Current race phase (`countdown`, `racing`, or `finished`).
  RacePhase phase = RacePhase.countdown;

  /// Remaining countdown duration in seconds (`3.0` -> `0.0`).
  double countdownRemainingSec;

  /// Elapsed active racing time in seconds since `GO!`.
  double raceElapsedSec = 0.0;

  /// Seconds until the next knockout in [GameMode.elimination].
  double eliminationTimerSec;

  /// Count of eliminations triggered in the current session.
  int eliminationRound = 0;

  /// Display name of the most recently eliminated racer, if any.
  String? lastEliminatedName;

  SplineTrack? _track;
  final vm.Vector3 _resetPos = vm.Vector3.zero();
  final List<double> _savedDamageZones = List<double>.filled(4, 0.0);

  /// Integer countdown readout (`3`, `2`, `1`, or `0` for `GO!`).
  int get countdownDisplayNumber {
    if (phase != RacePhase.countdown || countdownRemainingSec <= 0.0) {
      return 0;
    }
    return countdownRemainingSec.ceil();
  }

  /// Whether cars are still waiting on the starting grid.
  bool get isCountdown => phase == RacePhase.countdown;

  /// Whether the race clock is actively running.
  bool get isRacing => phase == RacePhase.racing;

  /// Whether the race session has concluded.
  bool get isFinished => phase == RacePhase.finished;

  /// Resets rule timers and enters [RacePhase.countdown] (or [RacePhase.racing]
  /// when [skipCountdown] is `true`).
  void startRace({
    GameMode? mode,
    int? totalLaps,
    bool skipCountdown = false,
    SplineTrack? track,
  }) {
    if (mode != null) {
      this.mode = mode;
    }
    if (totalLaps != null && totalLaps > 0) {
      this.totalLaps = totalLaps;
    }
    if (track != null) {
      _track = track;
    }
    phase = skipCountdown ? RacePhase.racing : RacePhase.countdown;
    countdownRemainingSec = skipCountdown ? 0.0 : countdownDurationSec;
    raceElapsedSec = 0.0;
    eliminationTimerSec = eliminationIntervalSec;
    eliminationRound = 0;
    lastEliminatedName = null;
  }

  /// Returns `true` if [racer] is currently free to accelerate off the grid.
  bool canRacerMove(RacerProgress racer) {
    return phase != RacePhase.countdown &&
        !racer.eliminated &&
        racer.falseStartPenaltySec <= 0.0;
  }

  /// Advances countdown, false starts, checkpoint validation, sectors, laps,
  /// wrong-way detection, drift scoring, elimination, and standings.
  void update(
    double dt,
    SplineTrack track,
    List<RacerProgress> racers,
    List<VehiclePhysics> cars, {
    required bool playerHoldingThrottle,
  }) {
    _track = track;
    if (!dt.isFinite || dt <= 0.0) {
      return;
    }
    final count = math.min(racers.length, cars.length);
    if (count == 0) {
      return;
    }

    if (phase == RacePhase.countdown) {
      if (playerHoldingThrottle) {
        for (var i = 0; i < count; i++) {
          final r = racers[i];
          if (r.isPlayer && !r.falseStart) {
            r.falseStart = true;
            r.falseStartPenaltySec = falseStartPenaltyDurationSec;
          }
        }
      }
      _syncGridTelemetry(track, racers, cars, count);
      computePositionsInPlace(racers);

      countdownRemainingSec -= dt;
      if (countdownRemainingSec <= 0.0) {
        countdownRemainingSec = 0.0;
        phase = RacePhase.racing;
      }
      return;
    }

    if (phase == RacePhase.racing) {
      raceElapsedSec += dt;
    }

    final totalLength = track.totalLength;
    var activeCount = 0;
    var playerFinished = false;
    var hasPlayer = false;

    for (var i = 0; i < count; i++) {
      final prog = racers[i];
      final car = cars[i];
      if (prog.isPlayer) {
        hasPlayer = true;
      }

      if (prog.eliminated) {
        prog.wrongWay = false;
        continue;
      }

      if (prog.finished) {
        prog.wrongWay = false;
        if (prog.isPlayer) {
          playerFinished = true;
        }
        continue;
      }

      activeCount++;

      // Apply false-start launch hold penalty briefly after GO!.
      if (phase == RacePhase.racing && prog.falseStartPenaltySec > 0.0) {
        prog.falseStartPenaltySec = math.max(
          0.0,
          prog.falseStartPenaltySec - dt,
        );
        car.state.velocity.x *= 0.85;
        car.state.velocity.z *= 0.85;
        car.state.speedMs = car.state.velocity.length;
        car.state.speedKmh = car.state.speedMs * 3.6;
      }

      prog.raceTimeSec = raceElapsedSec;
      _updateDriftScore(prog, car);

      if (track.samples.isEmpty || totalLength <= 1e-3) {
        continue;
      }

      final pos = car.state.position;
      final sampleIndex = track.findClosestSampleIndex(
        pos.x,
        pos.z,
        hintIndex: prog.lastSampleIndex,
      );
      final sample = track.samples[sampleIndex];
      final newS = sample.arcLength;

      // Wrong-way detection requires meaningful speed opposite tangent.
      final forwardDot = car.state.forward.dot(sample.tangent);
      prog.wrongWay =
          car.state.speedMs > wrongWayMinSpeedMs &&
          forwardDot < wrongWayDotThreshold;

      // First observation on the track initializes previous arc length cleanly.
      if (prog.lastSampleIndex < 0) {
        prog.lastSampleIndex = sampleIndex;
        prog.arcLength = newS;
        prog.prevArcLength = newS;
        prog.totalProgress = _computeTotalProgress(prog, newS, totalLength);
        continue;
      }

      final prevS = prog.prevArcLength;
      final signedDelta = _signedTrackDelta(prevS, newS, totalLength);
      prog.lapDistanceAccum = math.max(
        0.0,
        prog.lapDistanceAccum + signedDelta,
      );

      if (phase == RacePhase.racing) {
        _advanceCheckpoints(track, prog, prevS, newS, signedDelta);
        _advanceSectors(track, prog, prevS, newS, signedDelta);
        _checkLapCompletion(track, prog, prevS, newS, signedDelta);
      }

      prog.lastSampleIndex = sampleIndex;
      prog.arcLength = newS;
      prog.prevArcLength = newS;
      prog.totalProgress = _computeTotalProgress(prog, newS, totalLength);

      if (prog.finished) {
        activeCount--;
        if (prog.isPlayer) {
          playerFinished = true;
        }
      }
    }

    if (phase == RacePhase.racing && mode == GameMode.elimination) {
      _updateElimination(dt, racers, count, activeCount);
    }

    computePositionsInPlace(racers);

    if (phase == RacePhase.racing && mode != GameMode.freeRoam) {
      if (mode == GameMode.timeTrial) {
        if (hasPlayer && playerFinished) {
          phase = RacePhase.finished;
        }
      } else if (mode == GameMode.elimination) {
        var remaining = 0;
        for (var i = 0; i < count; i++) {
          if (!racers[i].eliminated && !racers[i].finished) {
            remaining++;
          }
        }
        if (remaining <= 1) {
          for (var i = 0; i < count; i++) {
            final r = racers[i];
            if (!r.eliminated && !r.finished) {
              r.finished = true;
              r.raceTimeSec = raceElapsedSec;
            }
          }
          phase = RacePhase.finished;
          computePositionsInPlace(racers);
        }
      } else {
        if ((hasPlayer && playerFinished) || activeCount == 0) {
          phase = RacePhase.finished;
        }
      }
    }
  }

  /// Places [car] cleanly back on the track centerline facing the tangent with
  /// zero velocity, preserving nitro fuel and accumulated chassis damage.
  void resetToTrack(
    VehiclePhysics car,
    RacerProgress prog, {
    SplineTrack? track,
  }) {
    final activeTrack = track ?? _track;
    if (activeTrack == null || activeTrack.samples.isEmpty) {
      return;
    }

    var sampleIndex = prog.lastSampleIndex;
    if (sampleIndex < 0 || sampleIndex >= activeTrack.samples.length) {
      sampleIndex = activeTrack.findClosestSampleIndex(
        car.state.position.x,
        car.state.position.z,
      );
    }
    final sample = activeTrack.samples[sampleIndex];
    final yawRad = activeTrack.headingAtIndex(sampleIndex);

    final savedNitro = car.state.nitroFuel;
    final savedTotalDamage = car.state.totalDamage;
    for (var i = 0; i < _savedDamageZones.length; i++) {
      _savedDamageZones[i] = car.state.damageZones[i];
    }

    _resetPos.setValues(
      sample.position.x,
      sample.position.y + car.spec.cgHeight + 0.08,
      sample.position.z,
    );
    car.reset(_resetPos, yawRad);

    car.state.nitroFuel = savedNitro;
    car.state.totalDamage = savedTotalDamage;
    for (var i = 0; i < _savedDamageZones.length; i++) {
      car.state.damageZones[i] = _savedDamageZones[i];
    }

    prog.wrongWay = false;
    prog.lastSampleIndex = sampleIndex;
    prog.arcLength = sample.arcLength;
    prog.prevArcLength = sample.arcLength;
    prog.prevDriftBuffer = 0.0;
  }

  void _syncGridTelemetry(
    SplineTrack track,
    List<RacerProgress> racers,
    List<VehiclePhysics> cars,
    int count,
  ) {
    final totalLength = track.totalLength;
    if (track.samples.isEmpty || totalLength <= 1e-3) {
      return;
    }
    for (var i = 0; i < count; i++) {
      final prog = racers[i];
      final pos = cars[i].state.position;
      final idx = track.findClosestSampleIndex(
        pos.x,
        pos.z,
        hintIndex: prog.lastSampleIndex,
      );
      final s = track.samples[idx].arcLength;
      prog.lastSampleIndex = idx;
      prog.arcLength = s;
      prog.prevArcLength = s;
      prog.totalProgress = _computeTotalProgress(prog, s, totalLength);
      prog.wrongWay = false;
    }
  }

  void _updateDriftScore(RacerProgress prog, VehiclePhysics car) {
    if (car.state.isDrifting) {
      final delta = car.state.driftScoreBuffer - prog.prevDriftBuffer;
      if (delta > 0.0 && delta.isFinite) {
        prog.driftScore += delta;
      }
      prog.prevDriftBuffer = car.state.driftScoreBuffer;
    } else {
      prog.prevDriftBuffer = 0.0;
    }
  }

  void _advanceCheckpoints(
    SplineTrack track,
    RacerProgress prog,
    double prevS,
    double newS,
    double signedDelta,
  ) {
    final checkpoints = track.checkpointIndices;
    if (checkpoints.isEmpty) {
      if (prog.lapDistanceAccum >= track.totalLength * 0.65) {
        prog.allCheckpointsCleared = true;
      }
      return;
    }

    if (prog.allCheckpointsCleared ||
        signedDelta <= 0.0 ||
        signedDelta > track.totalLength * 0.4) {
      return;
    }

    final totalLength = track.totalLength;
    while (prog.nextCheckpoint < checkpoints.length) {
      final sampleIdx = checkpoints[prog.nextCheckpoint].clamp(
        0,
        track.samples.length - 1,
      );
      final cpS = track.samples[sampleIdx].arcLength;
      final distToCp = SplineTrack.distanceAlongTrack(prevS, cpS, totalLength);
      if (distToCp <= signedDelta + 2.0) {
        prog.nextCheckpoint++;
        if (prog.nextCheckpoint >= checkpoints.length) {
          prog.allCheckpointsCleared = true;
          break;
        }
      } else {
        break;
      }
    }
  }

  void _advanceSectors(
    SplineTrack track,
    RacerProgress prog,
    double prevS,
    double newS,
    double signedDelta,
  ) {
    final sectors = track.sectorIndices;
    if (sectors.isEmpty ||
        signedDelta <= 0.0 ||
        signedDelta > track.totalLength * 0.4) {
      return;
    }

    final totalLength = track.totalLength;
    // `sectorIndices` holds sector START indices (`[0, N ~/ 3, 2 * N ~/ 3]`).
    // Passing `sectorIndices[1]` finishes S1 (`sectorTimes[0]`); passing
    // `sectorIndices[2]` finishes S2 (`sectorTimes[1]`); S3 finishes at the
    // start/finish line inside `_checkLapCompletion`.
    final firstSplit = (sectors[0] == 0 && sectors.length > 1) ? 1 : 0;
    final splitCount = sectors.length - firstSplit;
    final maxSectorIdx = math.min(splitCount, prog.sectorTimes.length);
    while (prog.nextSector < maxSectorIdx) {
      final sampleIdx = sectors[firstSplit + prog.nextSector].clamp(
        0,
        track.samples.length - 1,
      );
      final secS = track.samples[sampleIdx].arcLength;
      final distToSec = SplineTrack.distanceAlongTrack(
        prevS,
        secS,
        totalLength,
      );
      if (distToSec <= signedDelta + 2.0) {
        final split = math.max(
          0.0,
          raceElapsedSec - prog.currentSectorStartSec,
        );
        prog.sectorTimes[prog.nextSector] = split;
        if (split > 0.05 && split < prog.bestSectorSec) {
          prog.bestSectorSec = split;
        }
        prog.currentSectorStartSec = raceElapsedSec;
        prog.nextSector++;
      } else {
        break;
      }
    }
  }

  void _checkLapCompletion(
    SplineTrack track,
    RacerProgress prog,
    double prevS,
    double newS,
    double signedDelta,
  ) {
    final totalLength = track.totalLength;
    if (!prog.allCheckpointsCleared ||
        signedDelta <= 0.0 ||
        signedDelta > totalLength * 0.4) {
      return;
    }

    // Wrapped forward across the start/finish line (s = 0).
    final wrappedForward =
        prevS > totalLength * 0.5 && newS < totalLength * 0.5;
    if (!wrappedForward) {
      return;
    }

    final lapDuration = math.max(0.0, raceElapsedSec - prog.currentLapStartSec);
    // Finalize final sector split (S3) if not already recorded.
    final lastSectorSlot = prog.sectorTimes.length - 1;
    if (prog.nextSector <= lastSectorSlot) {
      final split = math.max(0.0, raceElapsedSec - prog.currentSectorStartSec);
      prog.sectorTimes[lastSectorSlot] = split;
      if (split > 0.05 && split < prog.bestSectorSec) {
        prog.bestSectorSec = split;
      }
    }

    prog.lastLapSec = lapDuration;
    prog.lapTimes.add(lapDuration);
    if (lapDuration > 0.1 && lapDuration < prog.bestLapSec) {
      prog.bestLapSec = lapDuration;
    }

    prog.currentLapStartSec = raceElapsedSec;
    prog.currentSectorStartSec = raceElapsedSec;
    prog.nextSector = 0;
    prog.lapDistanceAccum = newS;
    prog.allCheckpointsCleared = false;
    prog.nextCheckpoint = 0;

    // If checkpoint 0 sits right on the start/finish line, immediately advance
    // past it so the new lap looks directly for checkpoint 1.
    final checkpoints = track.checkpointIndices;
    if (checkpoints.isNotEmpty) {
      final cp0Idx = checkpoints[0].clamp(0, track.samples.length - 1);
      final cp0S = track.samples[cp0Idx].arcLength;
      if (cp0S <= 5.0 || cp0S >= totalLength - 5.0) {
        prog.nextCheckpoint = 1;
        if (checkpoints.length == 1) {
          prog.allCheckpointsCleared = true;
        }
      }
    }

    if (mode != GameMode.freeRoam && prog.lap >= totalLaps) {
      prog.finished = true;
      prog.raceTimeSec = raceElapsedSec;
      prog.wrongWay = false;
    } else {
      prog.lap++;
    }
  }

  void _updateElimination(
    double dt,
    List<RacerProgress> racers,
    int count,
    int activeCount,
  ) {
    if (activeCount <= 1) {
      return;
    }
    eliminationTimerSec -= dt;
    if (eliminationTimerSec > 0.0) {
      return;
    }

    RacerProgress? victim;
    for (var i = 0; i < count; i++) {
      final r = racers[i];
      if (r.eliminated || r.finished) {
        continue;
      }
      if (victim == null || r.totalProgress < victim.totalProgress) {
        victim = r;
      } else if (r.totalProgress == victim.totalProgress &&
          r.id.compareTo(victim.id) > 0) {
        victim = r;
      }
    }

    if (victim != null) {
      eliminationRound++;
      victim.eliminated = true;
      victim.wrongWay = false;
      victim.eliminationRound = eliminationRound;
      lastEliminatedName = victim.name;
    }

    eliminationTimerSec += eliminationIntervalSec;
    if (eliminationTimerSec <= 0.0) {
      eliminationTimerSec = eliminationIntervalSec;
    }
  }

  static double _signedTrackDelta(
    double prevS,
    double newS,
    double totalLength,
  ) {
    var delta = newS - prevS;
    final half = totalLength * 0.5;
    if (delta < -half) {
      delta += totalLength;
    } else if (delta > half) {
      delta -= totalLength;
    }
    return delta;
  }

  static double _computeTotalProgress(
    RacerProgress prog,
    double s,
    double totalLength,
  ) {
    if (prog.finished) {
      return totalLength * prog.lap;
    }
    // Keep racers staged behind the start/finish line at negative lap-1
    // distance so grid slots rank P1..P8 accurately before crossing s = 0.
    final beforeLine =
        prog.lapDistanceAccum < totalLength * 0.25 && s > totalLength * 0.5;
    final effectiveS = beforeLine ? s - totalLength : s;
    return (prog.lap - 1) * totalLength + effectiveS;
  }
}