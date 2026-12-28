import 'package:vector_math/vector_math.dart' as vm;

import '../race/race_rules.dart';
import '../vehicle/vehicle.dart';
import '../world/world.dart';
import 'ai_driver.dart';

/// Immutable identity profile for one original APEX//VOID AI opponent.
final class AiOpponentProfile {
  /// Creates an opponent identity mapped to a roster [spec].
  const AiOpponentProfile({
    required this.id,
    required this.name,
    required this.spec,
    required this.laneOffsetBias,
    required this.skillDelta,
    required this.seedOffset,
  });

  /// Stable internal opponent identifier.
  final String id;

  /// Original call-sign displayed on HUD and standings.
  final String name;

  /// Vehicle specification chosen from `VehicleSpec.roster`.
  final VehicleSpec spec;

  /// Preferred racing-line lateral bias in `[-0.55, +0.55]`.
  final double laneOffsetBias;

  /// Small relative skill spread around the chosen [AiDifficulty].
  final double skillDelta;

  /// Per-driver deterministic PRNG seed offset.
  final int seedOffset;
}

/// Manages the full 7-opponent AI field, grid spawning, and zero-alloc updates.
final class AiField {
  /// Creates the 7-car AI grid tailored to [difficulty].
  AiField({
    AiDifficulty difficulty = AiDifficulty.pro,
    bool catchUpEnabled = true,
    this.playerGridSlot = 7,
    int baseSeed = 1337,
  }) : _difficulty = difficulty {
    const count = 7;
    final baseSkill = AiDriver.defaultSkillFor(difficulty);
    cars = List<VehiclePhysics>.generate(
      count,
      (i) => VehiclePhysics(spec: roster[i].spec),
      growable: false,
    );
    inputs = List<VehicleInput>.generate(
      count,
      (_) => VehicleInput(),
      growable: false,
    );
    progress = List<RacerProgress>.generate(
      count,
      (i) => RacerProgress(
        id: roster[i].id,
        name: roster[i].name,
        isPlayer: false,
        position: i + 1,
      ),
      growable: false,
    );
    drivers = List<AiDriver>.generate(
      count,
      (i) => AiDriver(
        difficulty: difficulty,
        seed: baseSeed + roster[i].seedOffset,
        laneOffsetBias: roster[i].laneOffsetBias,
        catchUpEnabled: catchUpEnabled,
        skillFactor: (baseSkill + roster[i].skillDelta).clamp(0.72, 1.05),
      ),
      growable: false,
    );
    _allCars = List<VehiclePhysics>.filled(count + 1, cars[0]);
    for (var i = 0; i < count; i++) {
      _allCars[i] = cars[i];
    }
  }

  /// Number of AI opponents on a standard 8-car APEX//VOID grid.
  static const int opponentCount = 7;

  /// Seven original APEX//VOID AI identities (zero real names or brands).
  static const List<AiOpponentProfile> roster = <AiOpponentProfile>[
    AiOpponentProfile(
      id: 'ai_kai_01',
      name: 'KAI-01',
      spec: VehicleSpec.vectra,
      laneOffsetBias: -0.22,
      skillDelta: 0.03,
      seedOffset: 101,
    ),
    AiOpponentProfile(
      id: 'ai_vex_02',
      name: 'VEX-02',
      spec: VehicleSpec.eclipse,
      laneOffsetBias: 0.24,
      skillDelta: 0.02,
      seedOffset: 211,
    ),
    AiOpponentProfile(
      id: 'ai_sol_03',
      name: 'SOL-03',
      spec: VehicleSpec.valkyrie,
      laneOffsetBias: -0.10,
      skillDelta: 0.01,
      seedOffset: 307,
    ),
    AiOpponentProfile(
      id: 'ai_nyx_04',
      name: 'NYX-04',
      spec: VehicleSpec.tempest,
      laneOffsetBias: 0.14,
      skillDelta: 0.0,
      seedOffset: 409,
    ),
    AiOpponentProfile(
      id: 'ai_rho_05',
      name: 'RHO-05',
      spec: VehicleSpec.kraken,
      laneOffsetBias: -0.32,
      skillDelta: -0.01,
      seedOffset: 503,
    ),
    AiOpponentProfile(
      id: 'ai_zed_06',
      name: 'ZED-06',
      spec: VehicleSpec.hyperion,
      laneOffsetBias: 0.30,
      skillDelta: -0.02,
      seedOffset: 617,
    ),
    AiOpponentProfile(
      id: 'ai_ion_07',
      name: 'ION-07',
      spec: VehicleSpec.voidrunner,
      laneOffsetBias: 0.0,
      skillDelta: -0.03,
      seedOffset: 733,
    ),
  ];

  /// Player's starting grid slot (`0..7`), skipped when placing AI cars.
  int playerGridSlot;

  /// Physics engines for the 7 AI opponents.
  late final List<VehiclePhysics> cars;

  /// AI controllers paired 1:1 with [cars].
  late final List<AiDriver> drivers;

  /// Reusable input buffers paired 1:1 with [cars].
  late final List<VehicleInput> inputs;

  /// Reusable progress trackers paired 1:1 with [cars].
  late final List<RacerProgress> progress;

  AiDifficulty _difficulty;
  late final List<VehiclePhysics> _allCars;
  final VehicleAssists _defaultAssists = VehicleAssists();
  final vm.Vector3 _spawnPos = vm.Vector3.zero();

  /// Active field difficulty preset.
  AiDifficulty get difficulty => _difficulty;

  /// Applies [difficulty] (and optional [catchUpEnabled]) across all 7 drivers.
  void setDifficulty(AiDifficulty difficulty, {bool? catchUpEnabled}) {
    _difficulty = difficulty;
    final baseSkill = AiDriver.defaultSkillFor(difficulty);
    for (var i = 0; i < opponentCount; i++) {
      final driver = drivers[i];
      driver.setDifficulty(
        difficulty,
        skillFactor: (baseSkill + roster[i].skillDelta).clamp(0.72, 1.05),
      );
      if (catchUpEnabled != null) {
        driver.catchUpEnabled = catchUpEnabled;
      }
    }
  }

  /// Places all 7 AI cars onto the starting grid of [track], skipping
  /// [playerGridSlot], and resets their physics, inputs, drivers, and progress.
  void spawnOnGrid(
    SplineTrack track, {
    double lateralSpacing = 3.6,
    double rowSpacing = 7.5,
  }) {
    var slot = 0;
    for (var i = 0; i < opponentCount; i++) {
      if (slot == playerGridSlot) {
        slot++;
      }
      track.computeGridSlot(
        slot,
        _spawnPos,
        lateralSpacing: lateralSpacing,
        rowSpacing: rowSpacing,
      );
      final sampleIdx = track.findClosestSampleIndex(_spawnPos.x, _spawnPos.z);
      final yawRad = track.headingAtIndex(sampleIdx);
      final car = cars[i];
      _spawnPos.y += car.spec.cgHeight + 0.05;
      car.reset(_spawnPos, yawRad);

      inputs[i].clear();
      drivers[i].reset();

      final prog = progress[i];
      prog.reset();
      prog.position = slot + 1;
      if (track.samples.isNotEmpty) {
        final s = track.samples[sampleIdx].arcLength;
        prog.lastSampleIndex = sampleIdx;
        prog.arcLength = s;
        prog.prevArcLength = s;
      }
      slot++;
    }
  }

  /// Resets all AI inputs, driver timers, and race progress trackers.
  void reset() {
    for (var i = 0; i < opponentCount; i++) {
      inputs[i].clear();
      drivers[i].reset();
      progress[i].reset();
      progress[i].position = i + 1;
    }
  }

  /// Computes AI steering/pedal inputs and advances physics for all 7 AI cars.
  void stepAll({
    required double dt,
    required SplineTrack track,
    required SurfaceSampler surface,
    required VehiclePhysics playerCar,
    required RacerProgress playerProgress,
    VehicleAssists? assists,
    bool allowMotion = true,
    double globalGripScale = 1.0,
  }) {
    _allCars[opponentCount] = playerCar;
    final activeAssists = assists ?? _defaultAssists;
    final playerTotal = playerProgress.totalProgress;

    for (var i = 0; i < opponentCount; i++) {
      final car = cars[i];
      final input = inputs[i];
      drivers[i].computeInput(
        dt: dt,
        track: track,
        car: car,
        progress: progress[i],
        otherCars: _allCars,
        playerTotalProgress: playerTotal,
        outInput: input,
        allowRecovery: allowMotion,
      );
      car.step(
        dt,
        input,
        activeAssists,
        surface,
        allowMotion: allowMotion,
        globalGripScale: globalGripScale,
      );
    }
  }
}