import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:vector_math/vector_math.dart' as vm;

import '../vehicle/vehicle_input.dart';
import '../vehicle/vehicle_state.dart';
import '../world/biome.dart';

/// Compact recorded driver input frame keyed by simulation [tick].
final class ReplayInputFrame {
  /// Creates an input frame for [tick].
  const ReplayInputFrame({
    required this.tick,
    required this.throttle,
    required this.brake,
    required this.steer,
    required this.handbrake,
    required this.nitro,
    required this.shiftUp,
    required this.shiftDown,
  });

  /// Captures a snapshot of [input] at [tick].
  factory ReplayInputFrame.fromInput(int tick, VehicleInput input) {
    return ReplayInputFrame(
      tick: tick,
      throttle: input.throttle.clamp(0.0, 1.0),
      brake: input.brake.clamp(0.0, 1.0),
      steer: input.steer.clamp(-1.0, 1.0),
      handbrake: input.handbrake,
      nitro: input.nitro,
      shiftUp: input.shiftUp,
      shiftDown: input.shiftDown,
    );
  }

  /// Reconstructs an input frame from a compact JSON array.
  factory ReplayInputFrame.fromJson(List<dynamic> row) {
    final tick = row[0] as int;
    final throttle = (row[1] as num).toDouble();
    final brake = (row[2] as num).toDouble();
    final steer = (row[3] as num).toDouble();
    final flags = row[4] as int;
    return ReplayInputFrame(
      tick: tick,
      throttle: throttle,
      brake: brake,
      steer: steer,
      handbrake: (flags & _flagHandbrake) != 0,
      nitro: (flags & _flagNitro) != 0,
      shiftUp: (flags & _flagShiftUp) != 0,
      shiftDown: (flags & _flagShiftDown) != 0,
    );
  }

  static const int _flagHandbrake = 1 << 0;
  static const int _flagNitro = 1 << 1;
  static const int _flagShiftUp = 1 << 2;
  static const int _flagShiftDown = 1 << 3;

  /// Fixed simulation tick index.
  final int tick;

  /// Throttle pedal `[0.0, 1.0]`.
  final double throttle;

  /// Brake pedal `[0.0, 1.0]`.
  final double brake;

  /// Steering axis `[-1.0, +1.0]`.
  final double steer;

  /// Handbrake pressed state.
  final bool handbrake;

  /// Nitro boost pressed state.
  final bool nitro;

  /// Manual upshift trigger.
  final bool shiftUp;

  /// Manual downshift trigger.
  final bool shiftDown;

  /// Bit-packed boolean control flags.
  int get flags =>
      (handbrake ? _flagHandbrake : 0) |
      (nitro ? _flagNitro : 0) |
      (shiftUp ? _flagShiftUp : 0) |
      (shiftDown ? _flagShiftDown : 0);

  /// Copies this frame's controls into [outInput] without allocating.
  void writeInto(VehicleInput outInput) {
    outInput.throttle = throttle;
    outInput.brake = brake;
    outInput.steer = steer;
    outInput.handbrake = handbrake;
    outInput.nitro = nitro;
    outInput.shiftUp = shiftUp;
    outInput.shiftDown = shiftDown;
    outInput.resetPressed = false;
  }

  /// Whether another input frame matches this frame within quantization tolerance.
  bool matchesInput(VehicleInput input) {
    return (throttle - input.throttle).abs() < 1e-3 &&
        (brake - input.brake).abs() < 1e-3 &&
        (steer - input.steer).abs() < 1e-3 &&
        handbrake == input.handbrake &&
        nitro == input.nitro &&
        shiftUp == input.shiftUp &&
        shiftDown == input.shiftDown;
  }

  /// Serializes this frame as a compact 5-element JSON array.
  List<Object> toJson() => <Object>[
    tick,
    _round4(throttle),
    _round4(brake),
    _round4(steer),
    flags,
  ];
}

/// Periodic vehicle physics snapshot captured for ghost car & replay playback.
final class ReplaySnapshot {
  /// Creates an immutable state snapshot at [tick].
  ReplaySnapshot({
    required this.tick,
    required vm.Vector3 position,
    required vm.Quaternion rotation,
    required vm.Vector3 velocity,
    required this.gear,
    required this.rpm,
    required this.nitroFuel,
  }) : position = position.clone(),
       rotation = rotation.clone(),
       velocity = velocity.clone();

  /// Captures a snapshot from live [state] at [tick].
  factory ReplaySnapshot.fromState(int tick, VehicleState state) {
    return ReplaySnapshot(
      tick: tick,
      position: state.position,
      rotation: state.rotation,
      velocity: state.velocity,
      gear: state.gear,
      rpm: state.rpm,
      nitroFuel: state.nitroFuel,
    );
  }

  /// Reconstructs a snapshot from a compact 14-element JSON array.
  factory ReplaySnapshot.fromJson(List<dynamic> row) {
    return ReplaySnapshot(
      tick: row[0] as int,
      position: vm.Vector3(
        (row[1] as num).toDouble(),
        (row[2] as num).toDouble(),
        (row[3] as num).toDouble(),
      ),
      rotation: vm.Quaternion(
        (row[4] as num).toDouble(),
        (row[5] as num).toDouble(),
        (row[6] as num).toDouble(),
        (row[7] as num).toDouble(),
      ),
      velocity: vm.Vector3(
        (row[8] as num).toDouble(),
        (row[9] as num).toDouble(),
        (row[10] as num).toDouble(),
      ),
      gear: row[11] as int,
      rpm: (row[12] as num).toDouble(),
      nitroFuel: (row[13] as num).toDouble(),
    );
  }

  /// Fixed simulation tick index.
  final int tick;

  /// World-space center-of-gravity position.
  final vm.Vector3 position;

  /// World-space orientation quaternion.
  final vm.Quaternion rotation;

  /// World-space linear velocity in m/s.
  final vm.Vector3 velocity;

  /// Active gearbox slot (`-1` = R, `0` = N, `1..N` = forward).
  final int gear;

  /// Engine speed in RPM.
  final double rpm;

  /// Normalized remaining nitro fuel `[0.0, 1.0]`.
  final double nitroFuel;

  /// Serializes this snapshot as a compact 14-element JSON array.
  List<Object> toJson() => <Object>[
    tick,
    _round4(position.x),
    _round4(position.y),
    _round4(position.z),
    _round4(rotation.x),
    _round4(rotation.y),
    _round4(rotation.z),
    _round4(rotation.w),
    _round4(velocity.x),
    _round4(velocity.y),
    _round4(velocity.z),
    gear,
    _round2(rpm),
    _round4(nitroFuel),
  ];
}

/// Complete replay recording supporting compact JSON and binary codecs.
final class ReplayData {
  /// Creates an immutable replay payload.
  ReplayData({
    this.schemaVersion = currentSchemaVersion,
    required this.trackSeed,
    required this.biome,
    required this.weather,
    required this.carId,
    required this.tickRateHz,
    required this.snapshotIntervalTicks,
    required this.totalTicks,
    required this.raceTimeSec,
    required DateTime recordedAtUtc,
    required List<ReplayInputFrame> inputFrames,
    required List<ReplaySnapshot> snapshots,
  }) : recordedAtUtc = recordedAtUtc.toUtc(),
       inputFrames = List<ReplayInputFrame>.unmodifiable(inputFrames),
       snapshots = List<ReplaySnapshot>.unmodifiable(snapshots);

  /// Reconstructs a [ReplayData] from a JSON map produced by [toJson].
  factory ReplayData.fromJson(Map<String, dynamic> json) {
    final rawInputs = json['inputs'];
    final inputs = <ReplayInputFrame>[];
    if (rawInputs is List<dynamic>) {
      for (final row in rawInputs) {
        if (row is List<dynamic> && row.length >= 5) {
          inputs.add(ReplayInputFrame.fromJson(row));
        }
      }
    }

    final rawSnaps = json['snapshots'];
    final snaps = <ReplaySnapshot>[];
    if (rawSnaps is List<dynamic>) {
      for (final row in rawSnaps) {
        if (row is List<dynamic> && row.length >= 14) {
          snaps.add(ReplaySnapshot.fromJson(row));
        }
      }
    }

    final rawBiome = json['biome'];
    final rawWeather = json['weather'];
    final rawRecorded = json['recordedAtUtc'];

    return ReplayData(
      schemaVersion: json['schemaVersion'] is int
          ? json['schemaVersion'] as int
          : currentSchemaVersion,
      trackSeed: json['trackSeed'] is int ? json['trackSeed'] as int : 0,
      biome: _enumByName(BiomeType.values, rawBiome, BiomeType.coastal),
      weather: _enumByName(WeatherType.values, rawWeather, WeatherType.clear),
      carId: json['carId'] is String ? json['carId'] as String : 'vx01_phantom',
      tickRateHz: json['tickRateHz'] is int ? json['tickRateHz'] as int : 120,
      snapshotIntervalTicks: json['snapshotIntervalTicks'] is int
          ? json['snapshotIntervalTicks'] as int
          : 6,
      totalTicks: json['totalTicks'] is int ? json['totalTicks'] as int : 0,
      raceTimeSec: json['raceTimeSec'] is num
          ? (json['raceTimeSec'] as num).toDouble()
          : 0.0,
      recordedAtUtc: rawRecorded is String
          ? (DateTime.tryParse(rawRecorded)?.toUtc() ??
                DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      inputFrames: inputs,
      snapshots: snaps,
    );
  }

  /// Decodes a compact little-endian binary replay produced by [toBytes].
  factory ReplayData.fromBytes(Uint8List bytes) {
    if (bytes.length < _binaryHeaderBytes) {
      throw const FormatException('Replay binary payload is too short.');
    }
    final data = ByteData.sublistView(bytes);
    var offset = 0;

    final magic = data.getUint32(offset, Endian.little);
    offset += 4;
    if (magic != _binaryMagic) {
      throw const FormatException('Invalid replay binary magic header.');
    }

    final schemaVersion = data.getUint16(offset, Endian.little);
    offset += 2;
    if (schemaVersion != currentSchemaVersion) {
      throw FormatException('Unsupported replay version: $schemaVersion');
    }

    final biomeIndex = data.getUint8(offset++);
    final weatherIndex = data.getUint8(offset++);
    final trackSeed = data.getInt32(offset, Endian.little);
    offset += 4;
    final tickRateHz = data.getUint16(offset, Endian.little);
    offset += 2;
    final snapshotIntervalTicks = data.getUint16(offset, Endian.little);
    offset += 2;
    final totalTicks = data.getUint32(offset, Endian.little);
    offset += 4;
    final raceTimeSec = data.getFloat32(offset, Endian.little);
    offset += 4;
    final recordedMs = data.getInt64(offset, Endian.little);
    offset += 8;

    final carIdLen = data.getUint16(offset, Endian.little);
    offset += 2;
    if (offset + carIdLen + 8 > bytes.length) {
      throw const FormatException('Truncated replay metadata.');
    }
    final carId = utf8.decode(bytes.sublist(offset, offset + carIdLen));
    offset += carIdLen;

    final inputCount = data.getUint32(offset, Endian.little);
    offset += 4;
    final snapCount = data.getUint32(offset, Endian.little);
    offset += 4;

    final expectedBytes =
        offset + inputCount * _binaryInputBytes + snapCount * _binarySnapBytes;
    if (expectedBytes > bytes.length) {
      throw const FormatException('Truncated replay frame payload.');
    }

    final inputs = <ReplayInputFrame>[];
    for (var i = 0; i < inputCount; i++) {
      final tick = data.getUint32(offset, Endian.little);
      offset += 4;
      final throttle = data.getUint16(offset, Endian.little) / 65535.0;
      offset += 2;
      final brake = data.getUint16(offset, Endian.little) / 65535.0;
      offset += 2;
      final steer = data.getInt16(offset, Endian.little) / 32767.0;
      offset += 2;
      final flags = data.getUint8(offset++);
      offset++; // reserved alignment byte
      inputs.add(
        ReplayInputFrame(
          tick: tick,
          throttle: throttle,
          brake: brake,
          steer: steer.clamp(-1.0, 1.0),
          handbrake: (flags & ReplayInputFrame._flagHandbrake) != 0,
          nitro: (flags & ReplayInputFrame._flagNitro) != 0,
          shiftUp: (flags & ReplayInputFrame._flagShiftUp) != 0,
          shiftDown: (flags & ReplayInputFrame._flagShiftDown) != 0,
        ),
      );
    }

    final snaps = <ReplaySnapshot>[];
    for (var i = 0; i < snapCount; i++) {
      final tick = data.getUint32(offset, Endian.little);
      offset += 4;
      final px = data.getFloat32(offset, Endian.little);
      offset += 4;
      final py = data.getFloat32(offset, Endian.little);
      offset += 4;
      final pz = data.getFloat32(offset, Endian.little);
      offset += 4;
      final qx = data.getFloat32(offset, Endian.little);
      offset += 4;
      final qy = data.getFloat32(offset, Endian.little);
      offset += 4;
      final qz = data.getFloat32(offset, Endian.little);
      offset += 4;
      final qw = data.getFloat32(offset, Endian.little);
      offset += 4;
      final vx = data.getFloat32(offset, Endian.little);
      offset += 4;
      final vy = data.getFloat32(offset, Endian.little);
      offset += 4;
      final vz = data.getFloat32(offset, Endian.little);
      offset += 4;
      final gear = data.getInt8(offset++);
      offset += 3; // reserved alignment padding
      final rpm = data.getFloat32(offset, Endian.little);
      offset += 4;
      final nitro = data.getFloat32(offset, Endian.little);
      offset += 4;
      snaps.add(
        ReplaySnapshot(
          tick: tick,
          position: vm.Vector3(px, py, pz),
          rotation: vm.Quaternion(qx, qy, qz, qw),
          velocity: vm.Vector3(vx, vy, vz),
          gear: gear,
          rpm: rpm,
          nitroFuel: nitro,
        ),
      );
    }

    return ReplayData(
      schemaVersion: schemaVersion,
      trackSeed: trackSeed,
      biome: BiomeType.values[biomeIndex.clamp(0, BiomeType.values.length - 1)],
      weather: WeatherType
          .values[weatherIndex.clamp(0, WeatherType.values.length - 1)],
      carId: carId,
      tickRateHz: tickRateHz,
      snapshotIntervalTicks: snapshotIntervalTicks,
      totalTicks: totalTicks,
      raceTimeSec: raceTimeSec,
      recordedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        recordedMs,
        isUtc: true,
      ),
      inputFrames: inputs,
      snapshots: snaps,
    );
  }

  /// Current replay serialization format version.
  static const int currentSchemaVersion = 1;

  static const int _binaryMagic = 0x50525641; // 'AVRP' little-endian.
  static const int _binaryHeaderBytes = 42;
  static const int _binaryInputBytes = 12;
  static const int _binarySnapBytes = 56;

  /// Replay codec schema version.
  final int schemaVersion;

  /// Track seed matching the recorded circuit.
  final int trackSeed;

  /// Track biome used during recording.
  final BiomeType biome;

  /// Track weather used during recording.
  final WeatherType weather;

  /// Vehicle ID used during recording.
  final String carId;

  /// Fixed physics tick rate in Hz.
  final int tickRateHz;

  /// Number of ticks between periodic state snapshots.
  final int snapshotIntervalTicks;

  /// Last recorded simulation tick count.
  final int totalTicks;

  /// Total elapsed race time in seconds.
  final double raceTimeSec;

  /// UTC timestamp when the recording finished.
  final DateTime recordedAtUtc;

  /// Delta-compressed input frames sorted by tick ascending.
  final List<ReplayInputFrame> inputFrames;

  /// Periodic physics state snapshots sorted by tick ascending.
  final List<ReplaySnapshot> snapshots;

  /// Replay duration in seconds derived from [totalTicks] and [tickRateHz].
  double get durationSec => tickRateHz > 0 ? totalTicks / tickRateHz : 0.0;

  /// Serializes this replay to a compact JSON-compatible map.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'schemaVersion': schemaVersion,
    'trackSeed': trackSeed,
    'biome': biome.name,
    'weather': weather.name,
    'carId': carId,
    'tickRateHz': tickRateHz,
    'snapshotIntervalTicks': snapshotIntervalTicks,
    'totalTicks': totalTicks,
    'raceTimeSec': _round4(raceTimeSec),
    'recordedAtUtc': recordedAtUtc.toUtc().toIso8601String(),
    'inputs': inputFrames.map((f) => f.toJson()).toList(),
    'snapshots': snapshots.map((s) => s.toJson()).toList(),
  };

  /// Encodes this replay into a compact little-endian binary buffer.
  Uint8List toBytes() {
    final carIdBytes = utf8.encode(carId);
    final totalSize =
        _binaryHeaderBytes +
        carIdBytes.length +
        inputFrames.length * _binaryInputBytes +
        snapshots.length * _binarySnapBytes;
    final bytes = Uint8List(totalSize);
    final data = ByteData.sublistView(bytes);
    var offset = 0;

    data.setUint32(offset, _binaryMagic, Endian.little);
    offset += 4;
    data.setUint16(offset, schemaVersion, Endian.little);
    offset += 2;
    data.setUint8(offset++, biome.index);
    data.setUint8(offset++, weather.index);
    data.setInt32(offset, trackSeed, Endian.little);
    offset += 4;
    data.setUint16(offset, tickRateHz, Endian.little);
    offset += 2;
    data.setUint16(offset, snapshotIntervalTicks, Endian.little);
    offset += 2;
    data.setUint32(offset, totalTicks, Endian.little);
    offset += 4;
    data.setFloat32(offset, raceTimeSec, Endian.little);
    offset += 4;
    data.setInt64(offset, recordedAtUtc.millisecondsSinceEpoch, Endian.little);
    offset += 8;

    data.setUint16(offset, carIdBytes.length, Endian.little);
    offset += 2;
    bytes.setRange(offset, offset + carIdBytes.length, carIdBytes);
    offset += carIdBytes.length;

    data.setUint32(offset, inputFrames.length, Endian.little);
    offset += 4;
    data.setUint32(offset, snapshots.length, Endian.little);
    offset += 4;

    for (var i = 0; i < inputFrames.length; i++) {
      final f = inputFrames[i];
      data.setUint32(offset, f.tick, Endian.little);
      offset += 4;
      data.setUint16(
        offset,
        (f.throttle.clamp(0.0, 1.0) * 65535.0).round(),
        Endian.little,
      );
      offset += 2;
      data.setUint16(
        offset,
        (f.brake.clamp(0.0, 1.0) * 65535.0).round(),
        Endian.little,
      );
      offset += 2;
      data.setInt16(
        offset,
        (f.steer.clamp(-1.0, 1.0) * 32767.0).round(),
        Endian.little,
      );
      offset += 2;
      data.setUint8(offset++, f.flags);
      data.setUint8(offset++, 0);
    }

    for (var i = 0; i < snapshots.length; i++) {
      final s = snapshots[i];
      data.setUint32(offset, s.tick, Endian.little);
      offset += 4;
      data.setFloat32(offset, s.position.x, Endian.little);
      offset += 4;
      data.setFloat32(offset, s.position.y, Endian.little);
      offset += 4;
      data.setFloat32(offset, s.position.z, Endian.little);
      offset += 4;
      data.setFloat32(offset, s.rotation.x, Endian.little);
      offset += 4;
      data.setFloat32(offset, s.rotation.y, Endian.little);
      offset += 4;
      data.setFloat32(offset, s.rotation.z, Endian.little);
      offset += 4;
      data.setFloat32(offset, s.rotation.w, Endian.little);
      offset += 4;
      data.setFloat32(offset, s.velocity.x, Endian.little);
      offset += 4;
      data.setFloat32(offset, s.velocity.y, Endian.little);
      offset += 4;
      data.setFloat32(offset, s.velocity.z, Endian.little);
      offset += 4;
      data.setInt8(offset++, s.gear);
      data.setUint8(offset++, 0);
      data.setUint8(offset++, 0);
      data.setUint8(offset++, 0);
      data.setFloat32(offset, s.rpm, Endian.little);
      offset += 4;
      data.setFloat32(offset, s.nitroFuel, Endian.little);
      offset += 4;
    }

    return bytes;
  }

  static T _enumByName<T extends Enum>(
    List<T> values,
    Object? raw,
    T fallback,
  ) {
    if (raw is String) {
      for (final value in values) {
        if (value.name == raw) {
          return value;
        }
      }
    }
    return fallback;
  }
}

/// Captures compact `(tick, input)` streams and periodic state snapshots.
final class ReplayRecorder {
  /// Creates a replay recorder configured for a specific track & car setup.
  ReplayRecorder({
    required this.trackSeed,
    required this.biome,
    required this.weather,
    required this.carId,
    this.tickRateHz = 120,
    this.snapshotIntervalTicks = 6,
  }) : assert(tickRateHz > 0, 'tickRateHz must be positive'),
       assert(
         snapshotIntervalTicks > 0,
         'snapshotIntervalTicks must be positive',
       );

  /// Seed identifying the recorded track.
  final int trackSeed;

  /// Biome active during recording.
  final BiomeType biome;

  /// Weather active during recording.
  final WeatherType weather;

  /// Vehicle ID used during recording.
  final String carId;

  /// Fixed physics tick rate in Hz.
  final int tickRateHz;

  /// Interval in ticks between periodic physics snapshots.
  final int snapshotIntervalTicks;

  final List<ReplayInputFrame> _inputFrames = <ReplayInputFrame>[];
  final List<ReplaySnapshot> _snapshots = <ReplaySnapshot>[];
  int _lastTick = -1;
  int _lastSnapshotTick = -1;

  /// Number of recorded input keyframes.
  int get inputFrameCount => _inputFrames.length;

  /// Number of recorded periodic state snapshots.
  int get snapshotCount => _snapshots.length;

  /// Clears all captured frames and snapshots for a fresh run.
  void reset() {
    _inputFrames.clear();
    _snapshots.clear();
    _lastTick = -1;
    _lastSnapshotTick = -1;
  }

  /// Records input changes and periodic snapshots for simulation [tick].
  void recordTick({
    required int tick,
    required VehicleInput input,
    required VehicleState state,
    bool forceSnapshot = false,
  }) {
    if (tick <= _lastTick) {
      return;
    }
    _lastTick = tick;

    if (_inputFrames.isEmpty || !_inputFrames.last.matchesInput(input)) {
      _inputFrames.add(ReplayInputFrame.fromInput(tick, input));
    }

    if (forceSnapshot ||
        _snapshots.isEmpty ||
        tick - _lastSnapshotTick >= snapshotIntervalTicks) {
      _snapshots.add(ReplaySnapshot.fromState(tick, state));
      _lastSnapshotTick = tick;
    }
  }

  /// Finalizes and returns an immutable [ReplayData] payload.
  ///
  /// When [finalState] is provided and newer than the last snapshot, a closing
  /// snapshot is appended so ghost playback ends accurately at the finish line.
  ReplayData finalize({
    required double raceTimeSec,
    VehicleState? finalState,
    DateTime? recordedAtUtc,
  }) {
    if (finalState != null && _lastTick >= 0 && _lastSnapshotTick < _lastTick) {
      _snapshots.add(ReplaySnapshot.fromState(_lastTick, finalState));
      _lastSnapshotTick = _lastTick;
    }
    return ReplayData(
      trackSeed: trackSeed,
      biome: biome,
      weather: weather,
      carId: carId,
      tickRateHz: tickRateHz,
      snapshotIntervalTicks: snapshotIntervalTicks,
      totalTicks: math.max(0, _lastTick),
      raceTimeSec: raceTimeSec,
      recordedAtUtc: (recordedAtUtc ?? DateTime.now()).toUtc(),
      inputFrames: _inputFrames,
      snapshots: _snapshots,
    );
  }
}

/// Pre-allocated interpolated pose & controls written by [ReplayPlayer].
final class ReplayPose {
  /// Creates a reusable replay sample target for zero-allocation playback.
  ReplayPose()
    : position = vm.Vector3.zero(),
      rotation = vm.Quaternion.identity(),
      velocity = vm.Vector3.zero(),
      input = VehicleInput();

  /// Interpolated world-space position.
  final vm.Vector3 position;

  /// Slerped world-space orientation quaternion.
  final vm.Quaternion rotation;

  /// Interpolated world-space linear velocity in m/s.
  final vm.Vector3 velocity;

  /// Active discrete gear.
  int gear = 1;

  /// Interpolated engine speed in RPM.
  double rpm = 0.0;

  /// Interpolated normalized nitro fuel `[0.0, 1.0]`.
  double nitroFuel = 1.0;

  /// Driver input active at the sampled tick.
  final VehicleInput input;
}

/// Zero-allocation replay & ghost-car playback engine for [ReplayData].
final class ReplayPlayer {
  /// Creates a playback cursor over [replay].
  ReplayPlayer(this.replay);

  /// Backing immutable replay recording.
  final ReplayData replay;

  int _snapshotCursor = 0;
  int _inputCursor = 0;

  /// Total replay duration in seconds.
  double get durationSec => replay.durationSec;

  /// Total recorded ticks.
  int get totalTicks => replay.totalTicks;

  /// Resets internal sequential search cursors to the beginning.
  void reset() {
    _snapshotCursor = 0;
    _inputCursor = 0;
  }

  /// Samples the interpolated ghost pose & active inputs at [timeSec].
  ///
  /// Returns `false` if [replay] contains no state snapshots.
  bool sampleAtTime(double timeSec, ReplayPose outPose) {
    final tick = timeSec <= 0.0 ? 0.0 : timeSec * replay.tickRateHz;
    return sampleAtTick(tick, outPose);
  }

  /// Samples the interpolated ghost pose & active inputs at fractional [tick].
  ///
  /// Returns `false` if [replay] contains no state snapshots.
  bool sampleAtTick(double tick, ReplayPose outPose) {
    final snaps = replay.snapshots;
    if (snaps.isEmpty) {
      return false;
    }

    _sampleInputAtTick(tick.floor(), outPose.input);

    if (snaps.length == 1 || tick <= snaps.first.tick) {
      _copySnapshot(snaps.first, outPose);
      return true;
    }
    if (tick >= snaps.last.tick) {
      _copySnapshot(snaps.last, outPose);
      return true;
    }

    var idx = _snapshotCursor.clamp(0, snaps.length - 2);
    while (idx + 1 < snaps.length - 1 && snaps[idx + 1].tick < tick) {
      idx++;
    }
    while (idx > 0 && snaps[idx].tick > tick) {
      idx--;
    }
    _snapshotCursor = idx;

    final a = snaps[idx];
    final b = snaps[idx + 1];
    final span = (b.tick - a.tick).toDouble();
    final t = span > 1e-6 ? ((tick - a.tick) / span).clamp(0.0, 1.0) : 0.0;

    outPose.position.setValues(
      a.position.x + (b.position.x - a.position.x) * t,
      a.position.y + (b.position.y - a.position.y) * t,
      a.position.z + (b.position.z - a.position.z) * t,
    );
    outPose.velocity.setValues(
      a.velocity.x + (b.velocity.x - a.velocity.x) * t,
      a.velocity.y + (b.velocity.y - a.velocity.y) * t,
      a.velocity.z + (b.velocity.z - a.velocity.z) * t,
    );
    _slerpInto(a.rotation, b.rotation, t, outPose.rotation);
    outPose.gear = a.gear;
    outPose.rpm = a.rpm + (b.rpm - a.rpm) * t;
    outPose.nitroFuel = a.nitroFuel + (b.nitroFuel - a.nitroFuel) * t;
    return true;
  }

  void _sampleInputAtTick(int tick, VehicleInput outInput) {
    final frames = replay.inputFrames;
    if (frames.isEmpty) {
      outInput.clear();
      return;
    }
    if (tick <= frames.first.tick) {
      frames.first.writeInto(outInput);
      return;
    }
    var idx = _inputCursor.clamp(0, frames.length - 1);
    while (idx + 1 < frames.length && frames[idx + 1].tick <= tick) {
      idx++;
    }
    while (idx > 0 && frames[idx].tick > tick) {
      idx--;
    }
    _inputCursor = idx;
    frames[idx].writeInto(outInput);
  }

  static void _copySnapshot(ReplaySnapshot snap, ReplayPose outPose) {
    outPose.position.setFrom(snap.position);
    outPose.rotation.setFrom(snap.rotation);
    outPose.velocity.setFrom(snap.velocity);
    outPose.gear = snap.gear;
    outPose.rpm = snap.rpm;
    outPose.nitroFuel = snap.nitroFuel;
  }

  static void _slerpInto(
    vm.Quaternion a,
    vm.Quaternion b,
    double t,
    vm.Quaternion out,
  ) {
    final ax = a.x;
    final ay = a.y;
    final az = a.z;
    final aw = a.w;

    var bx = b.x;
    var by = b.y;
    var bz = b.z;
    var bw = b.w;

    var cosHalfTheta = ax * bx + ay * by + az * bz + aw * bw;
    if (cosHalfTheta < 0.0) {
      bx = -bx;
      by = -by;
      bz = -bz;
      bw = -bw;
      cosHalfTheta = -cosHalfTheta;
    }

    double scaleA;
    double scaleB;
    if (cosHalfTheta > 0.9995) {
      scaleA = 1.0 - t;
      scaleB = t;
    } else {
      final halfTheta = math.acos(cosHalfTheta.clamp(-1.0, 1.0));
      final sinHalfTheta = math.sin(halfTheta);
      scaleA = math.sin((1.0 - t) * halfTheta) / sinHalfTheta;
      scaleB = math.sin(t * halfTheta) / sinHalfTheta;
    }

    final ox = ax * scaleA + bx * scaleB;
    final oy = ay * scaleA + by * scaleB;
    final oz = az * scaleA + bz * scaleB;
    final ow = aw * scaleA + bw * scaleB;
    final lenSq = ox * ox + oy * oy + oz * oz + ow * ow;
    if (lenSq > 1e-12) {
      final invLen = 1.0 / math.sqrt(lenSq);
      out.setValues(ox * invLen, oy * invLen, oz * invLen, ow * invLen);
    } else {
      out.setValues(0.0, 0.0, 0.0, 1.0);
    }
  }
}

double _round2(double value) => (value * 100.0).round() / 100.0;
double _round4(double value) => (value * 10000.0).round() / 10000.0;