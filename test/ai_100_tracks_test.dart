import 'package:apex_void/ai/ai.dart';
import 'package:apex_void/race/race.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

void main() {
  test(
    'AiDriver completes 1 full lap across 100 generated tracks without NaNs',
    () {
      const trackCount = 100;
      const dt = 1.0 / 30.0;
      const maxSimSeconds = 110.0;
      final maxTicks = (maxSimSeconds / dt).round();

      final assists = VehicleAssists();
      final input = VehicleInput();
      final wallHit = WallHit();
      final spawnPos = vm.Vector3.zero();
      final carHalfWidth = VehicleSpec.phantom.bodyWidth * 0.5;
      final emptyOthers = <VehiclePhysics>[];

      final failures = <String>[];

      for (var i = 0; i < trackCount; i++) {
        final seed = 5000 + i * 101;
        final biome = BiomeType.values[i % BiomeType.values.length];
        final weather =
            WeatherType.values[(i ~/ 3) % WeatherType.values.length];

        final track = SplineTrack.generate(
          TrackGenerationConfig(seed: seed, biome: biome, weather: weather),
        );
        final surface = TrackSurfaceSampler(track: track);
        final car = VehiclePhysics(spec: VehicleSpec.phantom);
        final driver = AiDriver(seed: seed, catchUpEnabled: false);
        final progress = RacerProgress(
          id: 'ai_$i',
          name: 'AI-$i',
          isPlayer: false,
        );
        final rules = RaceRulesEngine(totalLaps: 2, track: track)
          ..startRace(skipCountdown: true);

        track.computeGridSlot(
          0,
          spawnPos,
          lateralSpacing: 3.6,
          rowSpacing: 7.5,
        );
        final startIdx = track.findClosestSampleIndex(spawnPos.x, spawnPos.z);
        spawnPos.y += car.spec.cgHeight + 0.05;
        car.reset(spawnPos, track.headingAtIndex(startIdx));
        progress.lastSampleIndex = startIdx;
        progress.arcLength = track.samples[startIdx].arcLength;
        progress.prevArcLength = progress.arcLength;

        final racers = <RacerProgress>[progress];
        final cars = <VehiclePhysics>[car];
        var hadNaN = false;
        var completed = false;

        for (var tick = 0; tick < maxTicks; tick++) {
          driver.computeInput(
            dt: dt,
            track: track,
            car: car,
            progress: progress,
            otherCars: emptyOthers,
            playerTotalProgress: progress.totalProgress,
            outInput: input,
          );
          car.step(dt, input, assists, surface);
          surface.resolveWallCollision(
            car.state.position,
            car.state.velocity,
            carHalfWidth,
            wallHit,
          );
          rules.update(dt, track, racers, cars, playerHoldingThrottle: false);

          final s = car.state;
          if (!s.position.x.isFinite ||
              !s.position.y.isFinite ||
              !s.position.z.isFinite ||
              !s.velocity.x.isFinite ||
              !s.velocity.y.isFinite ||
              !s.velocity.z.isFinite ||
              !s.speedMs.isFinite ||
              !progress.totalProgress.isFinite) {
            hadNaN = true;
            break;
          }

          if (progress.lap >= 2 ||
              progress.totalProgress >= track.totalLength * 0.98) {
            completed = true;
            break;
          }
        }

        if (hadNaN) {
          failures.add('seed=$seed ($biome, $weather): NaN detected');
        } else if (!completed) {
          final pct = (progress.totalProgress / track.totalLength * 100.0)
              .toStringAsFixed(1);
          failures.add(
            'seed=$seed ($biome, $weather): stuck at $pct% '
            '(lap=${progress.lap}, speed=${car.state.speedKmh.toStringAsFixed(1)} km/h)',
          );
        }
      }

      expect(
        failures,
        isEmpty,
        reason:
            'Failed ${failures.length}/$trackCount tracks:\n${failures.join('\n')}',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
