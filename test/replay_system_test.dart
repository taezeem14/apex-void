import 'package:apex_void/meta/meta.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

void main() {
  group('ReplaySystem', () {
    test('records, round-trips JSON & binary, and interpolates pose', () {
      final recorder = ReplayRecorder(
        trackSeed: 4242,
        biome: BiomeType.neonCity,
        weather: WeatherType.rain,
        carId: VehicleSpec.phantom.id,
        snapshotIntervalTicks: 6,
      );
      final state = VehicleState(spec: VehicleSpec.phantom);
      final input = VehicleInput();

      for (var tick = 0; tick <= 24; tick++) {
        input.throttle = tick < 12 ? 1.0 : 0.4;
        input.steer = tick < 12 ? 0.0 : 0.5;
        state.position.setValues(tick * 0.25, 0.5, -tick * 1.2);
        state.velocity.setValues(0.0, 0.0, -30.0);
        state.rpm = 3000.0 + tick * 150.0;
        recorder.recordTick(tick: tick, input: input, state: state);
      }

      final replay = recorder.finalize(
        raceTimeSec: 0.2,
        finalState: state,
        recordedAtUtc: DateTime.utc(2026, 12, 28),
      );
      expect(replay.inputFrames.length, lessThan(25));
      expect(replay.snapshots.length, greaterThanOrEqualTo(4));

      final fromJson = ReplayData.fromJson(replay.toJson());
      final fromBytes = ReplayData.fromBytes(replay.toBytes());
      expect(fromJson.trackSeed, 4242);
      expect(fromBytes.trackSeed, 4242);
      expect(fromBytes.biome, BiomeType.neonCity);
      expect(fromBytes.weather, WeatherType.rain);
      expect(fromBytes.snapshots.length, replay.snapshots.length);

      final player = ReplayPlayer(fromBytes);
      final pose = ReplayPose();
      expect(player.sampleAtTick(3.0, pose), isTrue);
      expect(
        pose.position.distanceTo(vm.Vector3(0.75, 0.5, -3.6)),
        lessThan(0.1),
      );
      expect(pose.input.throttle, closeTo(1.0, 0.01));
    });
  });
}
