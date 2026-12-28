import 'dart:math' as math;

import 'package:apex_void/race/race.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

void _placeCarAtSample(
  VehiclePhysics car,
  SplineTrack track,
  int index, {
  double speedMs = 0.0,
  double yawOffsetRad = 0.0,
}) {
  final sample = track.samples[index];
  final pos = vm.Vector3(
    sample.position.x,
    sample.position.y + car.spec.cgHeight,
    sample.position.z,
  );
  final yaw = track.headingAtIndex(index) + yawOffsetRad;
  car.reset(pos, yaw);
  if (speedMs > 0.0) {
    car.state.velocity.setFrom(car.state.forward);
    car.state.velocity.scale(speedMs);
    car.state.speedMs = speedMs;
    car.state.speedKmh = speedMs * 3.6;
  }
}

void main() {
  late SplineTrack track;

  setUpAll(() {
    track = SplineTrack.generate(
      const TrackGenerationConfig(seed: 31415, biome: BiomeType.coastal),
    );
  });

  group('RaceRulesEngine countdown and false start', () {
    test('transitions from countdown to racing after 3 seconds', () {
      final car = VehiclePhysics(spec: VehicleSpec.phantom);
      final player = RacerProgress(
        id: 'player',
        name: 'PLAYER',
        isPlayer: true,
      );
      final engine = RaceRulesEngine(track: track);
      _placeCarAtSample(car, track, track.samples.length - 2);

      expect(engine.phase, equals(RacePhase.countdown));
      expect(engine.canRacerMove(player), isFalse);

      // Step 2.5s (150 ticks at 60 Hz) — still in countdown.
      const dt = 1.0 / 60.0;
      for (var i = 0; i < 150; i++) {
        engine.update(
          dt,
          track,
          <RacerProgress>[player],
          <VehiclePhysics>[car],
          playerHoldingThrottle: false,
        );
      }
      expect(engine.phase, equals(RacePhase.countdown));
      expect(engine.countdownRemainingSec, greaterThan(0.0));
      expect(player.falseStart, isFalse);

      // Step remaining 0.6s (36 ticks at 60 Hz) — transitions to racing.
      for (var i = 0; i < 36; i++) {
        engine.update(
          dt,
          track,
          <RacerProgress>[player],
          <VehiclePhysics>[car],
          playerHoldingThrottle: false,
        );
      }
      expect(engine.phase, equals(RacePhase.racing));
      expect(engine.countdownDisplayNumber, equals(0));
      expect(engine.canRacerMove(player), isTrue);
    });

    test('flags false start when player holds throttle before GO!', () {
      final playerCar = VehiclePhysics(spec: VehicleSpec.phantom);
      final aiCar = VehiclePhysics(spec: VehicleSpec.vectra);
      final player = RacerProgress(
        id: 'player',
        name: 'PLAYER',
        isPlayer: true,
      );
      final ai = RacerProgress(id: 'ai_1', name: 'KAI-01', isPlayer: false);
      final engine = RaceRulesEngine(track: track);
      _placeCarAtSample(playerCar, track, track.samples.length - 2);
      _placeCarAtSample(aiCar, track, track.samples.length - 3);

      engine.update(
        0.1,
        track,
        <RacerProgress>[player, ai],
        <VehiclePhysics>[playerCar, aiCar],
        playerHoldingThrottle: true,
      );

      expect(engine.phase, equals(RacePhase.countdown));
      expect(player.falseStart, isTrue);
      expect(player.falseStartPenaltySec, greaterThan(0.0));
      expect(ai.falseStart, isFalse);
    });
  });

  group('RaceRulesEngine checkpoints, laps, and finish', () {
    test('skipping checkpoints does not increment lap count', () {
      final car = VehiclePhysics(spec: VehicleSpec.phantom);
      final player = RacerProgress(
        id: 'player',
        name: 'PLAYER',
        isPlayer: true,
      );
      final engine = RaceRulesEngine(totalLaps: 2, track: track)
        ..startRace(skipCountdown: true);

      final n = track.samples.length;
      final racers = <RacerProgress>[player];
      final cars = <VehiclePhysics>[car];

      // Initialize just past start/finish, then jump near end and cross line.
      _placeCarAtSample(car, track, 1, speedMs: 40.0);
      engine.update(
        1.0 / 60.0,
        track,
        racers,
        cars,
        playerHoldingThrottle: true,
      );

      _placeCarAtSample(car, track, n - 3, speedMs: 40.0);
      engine.update(
        1.0 / 60.0,
        track,
        racers,
        cars,
        playerHoldingThrottle: true,
      );

      for (final idx in <int>[n - 2, n - 1, 0, 1, 2]) {
        _placeCarAtSample(car, track, idx, speedMs: 40.0);
        engine.update(
          1.0 / 60.0,
          track,
          racers,
          cars,
          playerHoldingThrottle: true,
        );
      }

      expect(player.lap, equals(1));
      expect(player.finished, isFalse);
      expect(engine.phase, equals(RacePhase.racing));
    });

    test('crossing all checkpoints in order increments lap and finishes', () {
      final car = VehiclePhysics(spec: VehicleSpec.phantom);
      final player = RacerProgress(
        id: 'player',
        name: 'PLAYER',
        isPlayer: true,
      );
      const totalLaps = 2;
      final engine = RaceRulesEngine(totalLaps: totalLaps, track: track)
        ..startRace(skipCountdown: true);

      final n = track.samples.length;
      final racers = <RacerProgress>[player];
      final cars = <VehiclePhysics>[car];

      // Spawn just behind start/finish so checkpoint 0 is hit immediately.
      _placeCarAtSample(car, track, n - 2, speedMs: 45.0);
      engine.update(
        1.0 / 60.0,
        track,
        racers,
        cars,
        playerHoldingThrottle: true,
      );

      // Walk through lap 1 (indices n-1, 0..n-1, 0).
      _placeCarAtSample(car, track, n - 1, speedMs: 45.0);
      engine.update(0.1, track, racers, cars, playerHoldingThrottle: true);
      for (var idx = 0; idx < n; idx++) {
        _placeCarAtSample(car, track, idx, speedMs: 45.0);
        engine.update(0.1, track, racers, cars, playerHoldingThrottle: true);
      }
      _placeCarAtSample(car, track, 0, speedMs: 45.0);
      engine.update(0.1, track, racers, cars, playerHoldingThrottle: true);

      expect(player.lap, equals(2));
      expect(player.finished, isFalse);
      expect(player.lapTimes, hasLength(1));
      expect(player.bestLapSec, greaterThan(0.0));
      expect(engine.phase, equals(RacePhase.racing));

      // Complete lap 2.
      for (var idx = 1; idx < n; idx++) {
        _placeCarAtSample(car, track, idx, speedMs: 45.0);
        engine.update(0.1, track, racers, cars, playerHoldingThrottle: true);
      }
      _placeCarAtSample(car, track, 0, speedMs: 45.0);
      engine.update(0.1, track, racers, cars, playerHoldingThrottle: true);

      expect(player.lap, equals(totalLaps));
      expect(player.lapTimes, hasLength(totalLaps));
      expect(player.finished, isTrue);
      expect(engine.phase, equals(RacePhase.finished));
    });
  });

  group('RaceRulesEngine wrong-way detection', () {
    test('sets wrongWay when facing opposite tangent while moving', () {
      final car = VehiclePhysics(spec: VehicleSpec.phantom);
      final player = RacerProgress(
        id: 'player',
        name: 'PLAYER',
        isPlayer: true,
      );
      final engine = RaceRulesEngine(track: track)
        ..startRace(skipCountdown: true);

      final racers = <RacerProgress>[player];
      final cars = <VehiclePhysics>[car];

      // Moving forward along tangent: wrongWay must be false.
      _placeCarAtSample(car, track, 20, speedMs: 12.0);
      engine.update(
        1.0 / 60.0,
        track,
        racers,
        cars,
        playerHoldingThrottle: true,
      );
      expect(player.wrongWay, isFalse);

      // Facing opposite tangent while moving above threshold: wrongWay true.
      _placeCarAtSample(car, track, 20, speedMs: 12.0, yawOffsetRad: math.pi);
      engine.update(
        1.0 / 60.0,
        track,
        racers,
        cars,
        playerHoldingThrottle: true,
      );
      expect(player.wrongWay, isTrue);
    });
  });

  group('updateStandings', () {
    test(
      'sorts finished by raceTimeSec asc and active by totalProgress desc',
      () {
        final finSlow =
            RacerProgress(id: 'r1', name: 'FIN-SLOW', isPlayer: false)
              ..finished = true
              ..raceTimeSec = 52.4
              ..totalProgress = 2400.0;
        final finFast =
            RacerProgress(id: 'r2', name: 'FIN-FAST', isPlayer: true)
              ..finished = true
              ..raceTimeSec = 48.1
              ..totalProgress = 2400.0;
        final activeBack = RacerProgress(
          id: 'r3',
          name: 'ACTIVE-BACK',
          isPlayer: false,
        )..totalProgress = 1100.0;
        final activeFront = RacerProgress(
          id: 'r4',
          name: 'ACTIVE-FRONT',
          isPlayer: false,
        )..totalProgress = 1850.0;
        final elim = RacerProgress(id: 'r5', name: 'ELIM', isPlayer: false)
          ..eliminated = true
          ..eliminationRound = 1
          ..totalProgress = 900.0;

        final list = <RacerProgress>[
          elim,
          activeBack,
          finSlow,
          activeFront,
          finFast,
        ];
        updateStandings(list);

        expect(
          list.map((r) => r.id).toList(),
          equals(<String>['r2', 'r1', 'r4', 'r3', 'r5']),
        );
        expect(
          list.map((r) => r.position).toList(),
          equals(<int>[1, 2, 3, 4, 5]),
        );
      },
    );
  });
}
