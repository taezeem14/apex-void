import '../ai/ai_driver.dart';
import '../race/race_rules.dart';
import '../vehicle/vehicle_spec.dart';
import '../world/biome.dart';
import '../world/track_seed.dart';
import 'garage_state.dart';

/// Metric evaluated to determine completion of a [DailyChallenge].
enum DailyTargetType {
  /// Finish at or better than `targetValue` (e.g. `1` = P1, `3` = podium).
  finishPosition,

  /// Finish the event within `targetValue` seconds.
  targetTimeSec,

  /// Score at least `targetValue` drift points.
  targetDriftScore,
}

/// Deterministic daily racing challenge seeded strictly from a UTC calendar day.
final class DailyChallenge {
  /// Creates an immutable daily challenge definition.
  const DailyChallenge({
    required this.dateKey,
    required this.seed,
    required this.biome,
    required this.weather,
    required this.mode,
    required this.difficulty,
    required this.carId,
    required this.laps,
    required this.targetType,
    required this.targetValue,
    required this.bonusCredits,
    required this.bonusXp,
  });

  /// Deterministically generates the challenge for [utcDate]'s UTC day.
  ///
  /// Any two [DateTime] instants referring to the same UTC calendar date
  /// produce identical [DailyChallenge] values across platforms.
  factory DailyChallenge.forUtcDate(DateTime utcDate) {
    final utc = utcDate.toUtc();
    final dayUtc = DateTime.utc(utc.year, utc.month, utc.day);
    final seed = SeededRandom.dailySeed(dayUtc);
    final rng = SeededRandom(seed);

    final dateKey = formatUtcDateKey(dayUtc);
    final biome = BiomeType.values[rng.nextInt(BiomeType.values.length)];
    final weather = WeatherType.values[rng.nextInt(WeatherType.values.length)];

    const challengeModes = <GameMode>[
      GameMode.quickRace,
      GameMode.timeTrial,
      GameMode.driftChallenge,
      GameMode.elimination,
    ];
    final mode = challengeModes[rng.nextInt(challengeModes.length)];

    const difficulties = <AiDifficulty>[
      AiDifficulty.pro,
      AiDifficulty.apex,
      AiDifficulty.voidTier,
    ];
    final difficulty = difficulties[rng.nextInt(difficulties.length)];

    final carSpec = VehicleSpec.roster[rng.nextInt(VehicleSpec.roster.length)];
    final laps = mode == GameMode.timeTrial ? 2 : 2 + rng.nextInt(2);

    DailyTargetType targetType;
    double targetValue;
    switch (mode) {
      case GameMode.driftChallenge:
        targetType = DailyTargetType.targetDriftScore;
        targetValue = (3000 + rng.nextInt(12) * 500).toDouble();
      case GameMode.timeTrial:
        targetType = DailyTargetType.targetTimeSec;
        targetValue = (75 + rng.nextInt(9) * 10 + (laps - 2) * 35).toDouble();
      case GameMode.elimination:
      case GameMode.quickRace:
      case GameMode.championship:
      case GameMode.freeRoam:
        targetType = DailyTargetType.finishPosition;
        targetValue = (1 + rng.nextInt(3)).toDouble();
    }

    final diffBonus = switch (difficulty) {
      AiDifficulty.rookie => 0,
      AiDifficulty.pro => 1500,
      AiDifficulty.apex => 3500,
      AiDifficulty.voidTier => 6000,
    };
    final weatherBonus = weather == WeatherType.clear ? 0 : 1200;
    final bonusCredits = 5000 + diffBonus + weatherBonus + rng.nextInt(4) * 500;
    final bonusXp = 450 + (bonusCredits ~/ 20);

    return DailyChallenge(
      dateKey: dateKey,
      seed: seed,
      biome: biome,
      weather: weather,
      mode: mode,
      difficulty: difficulty,
      carId: carSpec.id,
      laps: laps,
      targetType: targetType,
      targetValue: targetValue,
      bonusCredits: bonusCredits,
      bonusXp: bonusXp,
    );
  }

  /// Reconstructs a [DailyChallenge] from serialized JSON.
  factory DailyChallenge.fromJson(Map<String, dynamic> json) {
    final rawDateKey = json['dateKey'];
    final rawSeed = json['seed'];
    final rawBiome = json['biome'];
    final rawWeather = json['weather'];
    final rawMode = json['mode'];
    final rawDifficulty = json['difficulty'];
    final rawCarId = json['carId'];
    final rawLaps = json['laps'];
    final rawTargetType = json['targetType'];
    final rawTargetValue = json['targetValue'];
    final rawBonusCredits = json['bonusCredits'];
    final rawBonusXp = json['bonusXp'];

    return DailyChallenge(
      dateKey: rawDateKey is String ? rawDateKey : '1970-01-01',
      seed: rawSeed is int ? rawSeed : 0,
      biome: _enumByName(BiomeType.values, rawBiome, BiomeType.coastal),
      weather: _enumByName(WeatherType.values, rawWeather, WeatherType.clear),
      mode: _enumByName(GameMode.values, rawMode, GameMode.quickRace),
      difficulty: _enumByName(
        AiDifficulty.values,
        rawDifficulty,
        AiDifficulty.pro,
      ),
      carId: rawCarId is String && GarageState.specById(rawCarId) != null
          ? rawCarId
          : VehicleSpec.phantom.id,
      laps: rawLaps is int && rawLaps > 0 ? rawLaps : 2,
      targetType: _enumByName(
        DailyTargetType.values,
        rawTargetType,
        DailyTargetType.finishPosition,
      ),
      targetValue: rawTargetValue is num ? rawTargetValue.toDouble() : 1.0,
      bonusCredits: rawBonusCredits is int ? rawBonusCredits : 5000,
      bonusXp: rawBonusXp is int ? rawBonusXp : 450,
    );
  }

  /// UTC calendar key formatted as `YYYY-MM-DD`.
  final String dateKey;

  /// Deterministic 32-bit track & event seed from [SeededRandom.dailySeed].
  final int seed;

  /// Featured track biome.
  final BiomeType biome;

  /// Featured weather condition.
  final WeatherType weather;

  /// Featured race mode.
  final GameMode mode;

  /// AI difficulty tier required for the challenge.
  final AiDifficulty difficulty;

  /// Featured vehicle ID from [VehicleSpec.roster].
  final String carId;

  /// Number of laps required for the event.
  final int laps;

  /// Objective metric checked on race finish.
  final DailyTargetType targetType;

  /// Threshold for [targetType].
  final double targetValue;

  /// Bonus credits awarded on completion.
  final int bonusCredits;

  /// Bonus XP awarded on completion.
  final int bonusXp;

  /// Base [VehicleSpec] assigned to this daily challenge.
  VehicleSpec get carSpec => GarageState.specById(carId) ?? VehicleSpec.phantom;

  /// Human-readable objective text for menus and cards.
  String get description {
    switch (targetType) {
      case DailyTargetType.finishPosition:
        final targetPos = targetValue.round().clamp(1, 8);
        return 'Finish P$targetPos or better in ${carSpec.name}.';
      case DailyTargetType.targetTimeSec:
        return 'Finish within ${targetValue.toStringAsFixed(0)}s in '
            '${carSpec.name}.';
      case DailyTargetType.targetDriftScore:
        return 'Bank ${targetValue.round()} drift points in ${carSpec.name}.';
    }
  }

  /// Checks whether a race outcome satisfies this daily challenge.
  bool isCompletedBy({
    required bool finished,
    required int position,
    double? raceTimeSec,
    double driftScore = 0.0,
  }) {
    if (!finished) {
      return false;
    }
    switch (targetType) {
      case DailyTargetType.finishPosition:
        return position >= 1 && position <= targetValue.round();
      case DailyTargetType.targetTimeSec:
        return raceTimeSec != null &&
            raceTimeSec.isFinite &&
            raceTimeSec > 0.0 &&
            raceTimeSec <= targetValue;
      case DailyTargetType.targetDriftScore:
        return driftScore.isFinite && driftScore >= targetValue;
    }
  }

  /// Formats [utcDate] as an ISO UTC calendar day key (`YYYY-MM-DD`).
  static String formatUtcDateKey(DateTime utcDate) {
    final utc = utcDate.toUtc();
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Serializes this daily challenge to a JSON-compatible map.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'dateKey': dateKey,
    'seed': seed,
    'biome': biome.name,
    'weather': weather.name,
    'mode': mode.name,
    'difficulty': difficulty.name,
    'carId': carId,
    'laps': laps,
    'targetType': targetType.name,
    'targetValue': targetValue,
    'bonusCredits': bonusCredits,
    'bonusXp': bonusXp,
  };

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

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is DailyChallenge &&
            other.dateKey == dateKey &&
            other.seed == seed &&
            other.biome == biome &&
            other.weather == weather &&
            other.mode == mode &&
            other.difficulty == difficulty &&
            other.carId == carId &&
            other.laps == laps &&
            other.targetType == targetType &&
            other.targetValue == targetValue &&
            other.bonusCredits == bonusCredits &&
            other.bonusXp == bonusXp);
  }

  @override
  int get hashCode => Object.hash(
    dateKey,
    seed,
    biome,
    weather,
    mode,
    difficulty,
    carId,
    laps,
    targetType,
    targetValue,
    bonusCredits,
    bonusXp,
  );
}