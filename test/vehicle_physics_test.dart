import 'package:apex_void/core/core.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

void main() {
  const fixedDt = GameConfig.fixedDt;
  const ticksPerSecond = GameConfig.fixedStepHz;

  void runTicks(
    VehiclePhysics physics,
    VehicleInput input,
    VehicleAssists assists,
    SurfaceSampler surface,
    int ticks, {
    double globalGripScale = 1.0,
  }) {
    for (var i = 0; i < ticks; i++) {
      physics.step(
        fixedDt,
        input,
        assists,
        surface,
        globalGripScale: globalGripScale,
      );
    }
  }

  void expectFiniteState(VehiclePhysics physics) {
    final s = physics.state;
    expect(s.position.x.isFinite, isTrue);
    expect(s.position.y.isFinite, isTrue);
    expect(s.position.z.isFinite, isTrue);
    expect(s.velocity.x.isFinite, isTrue);
    expect(s.velocity.y.isFinite, isTrue);
    expect(s.velocity.z.isFinite, isTrue);
    expect(s.speedKmh.isFinite, isTrue);
    expect(s.rpm.isFinite, isTrue);
    expect(s.nitroFuel.isFinite, isTrue);
    expect(s.nitroFuel, inInclusiveRange(0.0, 1.0));
  }

  group('VehicleSpec.roster', () {
    test('contains 8 distinct original cars with valid specifications', () {
      final roster = VehicleSpec.roster;
      expect(roster, hasLength(8));

      final ids = <String>{};
      for (final spec in roster) {
        expect(spec.id, isNotEmpty);
        expect(ids.add(spec.id), isTrue, reason: 'duplicate id: ${spec.id}');
        expect(spec.name, isNotEmpty);
        expect(spec.massKg, greaterThan(0.0));
        expect(spec.wheelbase, greaterThan(0.0));
        expect(spec.trackWidth, greaterThan(0.0));
        expect(spec.wheelRadius, greaterThan(0.0));
        expect(spec.gearRatios, isNotEmpty);
        for (final ratio in spec.gearRatios) {
          expect(ratio, greaterThan(0.0));
        }
        expect(spec.reverseRatio, greaterThan(0.0));
        expect(spec.finalDrive, greaterThan(0.0));
      }

      expect(ids, contains(VehicleSpec.phantom.id));
    });
  });

  group('VehiclePhysics', () {
    late VehiclePhysics physics;
    late VehicleInput input;
    late VehicleAssists assists;
    late SurfaceSampler surface;

    setUp(() {
      physics = VehiclePhysics(spec: VehicleSpec.phantom);
      input = VehicleInput();
      assists = VehicleAssists();
      surface = const FlatPlaneSurfaceSampler();
      physics.reset(vm.Vector3(0.0, 0.5, 0.0), 0.0);
    });

    test(
      'settles stably on FlatPlaneSurfaceSampler with all wheels grounded',
      () {
        runTicks(physics, input, assists, surface, ticksPerSecond * 2);

        expectFiniteState(physics);
        expect(physics.state.wheels, hasLength(4));
        for (final wheel in physics.state.wheels) {
          expect(wheel.grounded, isTrue);
        }
        expect(physics.state.position.y, inInclusiveRange(-0.1, 1.2));
        expect(physics.state.velocity.y.abs(), lessThan(0.5));
        expect(physics.state.speedKmh, lessThan(2.0));
      },
    );

    test('full throttle accelerates forward (-Z) and shifts gears up', () {
      runTicks(physics, input, assists, surface, ticksPerSecond ~/ 2);

      input.throttle = 1.0;
      runTicks(physics, input, assists, surface, ticksPerSecond * 5);

      expectFiniteState(physics);
      expect(physics.state.position.z, lessThan(-10.0));
      expect(physics.state.velocity.z, lessThan(0.0));
      expect(physics.state.speedKmh, greaterThan(60.0));
      expect(physics.state.gear, greaterThanOrEqualTo(2));
      expect(physics.state.rpm, greaterThan(0.0));
    });

    test('braking slows a moving car down toward zero speed', () {
      runTicks(physics, input, assists, surface, ticksPerSecond ~/ 2);

      input.throttle = 1.0;
      runTicks(physics, input, assists, surface, ticksPerSecond * 3);
      final peakSpeedKmh = physics.state.speedKmh;
      expect(peakSpeedKmh, greaterThan(40.0));

      input
        ..throttle = 0.0
        ..brake = 1.0;
      // Disable auto-reverse so sustained braking brings the car to rest.
      assists.autoGearbox = false;
      runTicks(physics, input, assists, surface, ticksPerSecond * 4);

      expectFiniteState(physics);
      expect(physics.state.speedKmh, lessThan(peakSpeedKmh * 0.25));
      expect(physics.state.speedKmh, lessThan(20.0));
    });

    test('steering left turns CCW (-X) and steering right turns CW (+X)', () {
      // Steer left (negative X velocity).
      runTicks(physics, input, assists, surface, ticksPerSecond ~/ 2);
      input.throttle = 0.8;
      runTicks(physics, input, assists, surface, ticksPerSecond);
      input.steer = -1.0;
      runTicks(physics, input, assists, surface, ticksPerSecond);
      expectFiniteState(physics);
      expect(physics.state.velocity.x, lessThan(-0.5));
      expect(physics.state.position.x, lessThan(-0.5));

      // Reset and steer right (positive X velocity).
      input.clear();
      physics.reset(vm.Vector3(0.0, 0.5, 0.0), 0.0);
      runTicks(physics, input, assists, surface, ticksPerSecond ~/ 2);
      input.throttle = 0.8;
      runTicks(physics, input, assists, surface, ticksPerSecond);
      input.steer = 1.0;
      runTicks(physics, input, assists, surface, ticksPerSecond);
      expectFiniteState(physics);
      expect(physics.state.velocity.x, greaterThan(0.5));
      expect(physics.state.position.x, greaterThan(0.5));
    });

    test('handbrake with steering initiates drift and charges nitroFuel', () {
      runTicks(physics, input, assists, surface, ticksPerSecond ~/ 2);

      // Build speed first so the handbrake initiates a sustained slide.
      input.throttle = 1.0;
      runTicks(physics, input, assists, surface, ticksPerSecond * 2);

      // Ensure nitroFuel is below 1.0 so charging is observable.
      if (physics.state.nitroFuel >= 0.99) {
        input.nitro = true;
        runTicks(physics, input, assists, surface, ticksPerSecond ~/ 2);
        input.nitro = false;
      }
      final nitroBeforeDrift = physics.state.nitroFuel;

      input
        ..steer = 1.0
        ..handbrake = true;

      var sawDrift = false;
      for (var i = 0; i < ticksPerSecond * 2; i++) {
        physics.step(fixedDt, input, assists, surface);
        if (physics.state.isDrifting) {
          sawDrift = true;
        }
      }

      expectFiniteState(physics);
      expect(sawDrift, isTrue);
      expect(physics.state.nitroFuel, greaterThan(nitroBeforeDrift));
    });

    test('nitro boost increases acceleration and consumes nitroFuel', () {
      final baseline = VehiclePhysics(spec: VehicleSpec.phantom);
      final boosted = VehiclePhysics(spec: VehicleSpec.phantom);
      final baseInput = VehicleInput();
      final boostInput = VehicleInput();

      baseline.reset(vm.Vector3(0.0, 0.5, 0.0), 0.0);
      boosted.reset(vm.Vector3(0.0, 0.5, 0.0), 0.0);

      runTicks(baseline, baseInput, assists, surface, ticksPerSecond ~/ 2);
      runTicks(boosted, boostInput, assists, surface, ticksPerSecond ~/ 2);

      // If starting nitroFuel is empty, charge both identically via a brief drift.
      if (boosted.state.nitroFuel < 0.2) {
        baseInput.throttle = 1.0;
        boostInput.throttle = 1.0;
        runTicks(baseline, baseInput, assists, surface, ticksPerSecond * 2);
        runTicks(boosted, boostInput, assists, surface, ticksPerSecond * 2);

        baseInput
          ..steer = 1.0
          ..handbrake = true;
        boostInput
          ..steer = 1.0
          ..handbrake = true;
        runTicks(baseline, baseInput, assists, surface, ticksPerSecond);
        runTicks(boosted, boostInput, assists, surface, ticksPerSecond);

        baseInput
          ..steer = 0.0
          ..handbrake = false;
        boostInput
          ..steer = 0.0
          ..handbrake = false;
      }

      final nitroBefore = boosted.state.nitroFuel;
      expect(nitroBefore, greaterThan(0.0));

      baseInput.throttle = 1.0;
      boostInput
        ..throttle = 1.0
        ..nitro = true;

      var sawBoosting = false;
      for (var i = 0; i < (ticksPerSecond * 1.5).round(); i++) {
        baseline.step(fixedDt, baseInput, assists, surface);
        boosted.step(fixedDt, boostInput, assists, surface);
        if (boosted.state.isBoosting) {
          sawBoosting = true;
        }
      }

      expectFiniteState(baseline);
      expectFiniteState(boosted);
      expect(sawBoosting, isTrue);
      expect(boosted.state.nitroFuel, lessThan(nitroBefore));
      expect(boosted.state.speedKmh, greaterThan(baseline.state.speedKmh));
    });

    test('reset restores clean stationary pose at spawn point', () {
      input
        ..throttle = 1.0
        ..steer = 0.6
        ..nitro = true;
      runTicks(physics, input, assists, surface, ticksPerSecond * 2);
      expect(physics.state.speedKmh, greaterThan(10.0));

      final spawn = vm.Vector3(12.5, 0.4, -34.0);
      const spawnYaw = 0.75;
      physics.reset(spawn, spawnYaw);

      expectFiniteState(physics);
      expect(physics.state.position.x, closeTo(spawn.x, 1e-4));
      expect(physics.state.position.y, closeTo(spawn.y, 1e-4));
      expect(physics.state.position.z, closeTo(spawn.z, 1e-4));
      expect(physics.state.velocity.length, closeTo(0.0, 1e-4));
      expect(physics.state.speedKmh, closeTo(0.0, 1e-3));
      expect(physics.state.isBoosting, isFalse);
      expect(physics.state.isDrifting, isFalse);
    });

    test('10 seconds of mixed hard driving stays finite with zero NaNs', () {
      const totalTicks = ticksPerSecond * 10;

      for (var i = 0; i < totalTicks; i++) {
        final phase = (i ~/ (ticksPerSecond ~/ 2)) % 6;
        input.clear();

        switch (phase) {
          case 0:
            input
              ..throttle = 1.0
              ..nitro = true;
          case 1:
            input
              ..throttle = 1.0
              ..steer = -1.0;
          case 2:
            input
              ..throttle = 1.0
              ..steer = 1.0
              ..handbrake = true;
          case 3:
            input
              ..brake = 1.0
              ..steer = 0.8;
          case 4:
            input
              ..throttle = 0.9
              ..steer = (i.isEven ? -1.0 : 1.0)
              ..shiftUp = i % 60 == 0;
          default:
            input
              ..throttle = 0.5
              ..brake = 0.5
              ..handbrake = i % 20 < 10
              ..shiftDown = i % 60 == 0;
        }

        physics.step(
          fixedDt,
          input,
          assists,
          surface,
          globalGripScale: phase == 2 ? 0.6 : 1.0,
        );
        expectFiniteState(physics);
      }
    });
  });
}
