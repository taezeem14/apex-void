import 'dart:math' as math;

import '../ai/ai_driver.dart';
import '../race/race_rules.dart';
import '../vehicle/vehicle_spec.dart';
import 'garage_state.dart';

/// Input summary describing a finished race for reward calculation.
final class RaceFinishReport {
  /// Creates a race finish report used by [Economy.calculateRaceReward].
  const RaceFinishReport({
    required this.mode,
    required this.difficulty,
    required this.position,
    this.totalRacers = 8,
    this.driftScore = 0.0,
    this.cleanLaps = 0,
    this.dailyBonusCredits = 0,
    this.dailyBonusXp = 0,
    this.dailyChallengeCompleted = false,
  });

  /// Race mode played.
  final GameMode mode;

  /// AI difficulty tier.
  final AiDifficulty difficulty;

  /// Final 1-based standing (`1..totalRacers`).
  final int position;

  /// Total number of racers in the event.
  final int totalRacers;

  /// Banked player drift score accrued during the race.
  final double driftScore;

  /// Count of completed laps with zero heavy collisions.
  final int cleanLaps;

  /// Optional daily challenge bonus credits awarded when completed.
  final int dailyBonusCredits;

  /// Optional daily challenge bonus XP awarded when completed.
  final int dailyBonusXp;

  /// Whether this finish satisfied the active daily challenge objective.
  final bool dailyChallengeCompleted;
}

/// Breakdown of credits and XP awarded after completing a race.
final class RaceReward {
  /// Creates an immutable race reward breakdown.
  const RaceReward({
    required this.positionCredits,
    required this.driftCredits,
    required this.cleanLapCredits,
    required this.dailyBonusCredits,
    required this.positionXp,
    required this.driftXp,
    required this.cleanLapXp,
    required this.dailyBonusXp,
    required this.modeMultiplier,
    required this.difficultyMultiplier,
  });

  /// Credits earned from finishing position, mode, and difficulty.
  final int positionCredits;

  /// Credits earned from banked drift score.
  final int driftCredits;

  /// Credits earned from clean collision-free laps.
  final int cleanLapCredits;

  /// Bonus credits from completing the UTC daily challenge.
  final int dailyBonusCredits;

  /// XP earned from finishing position, mode, and difficulty.
  final int positionXp;

  /// XP earned from banked drift score.
  final int driftXp;

  /// XP earned from clean collision-free laps.
  final int cleanLapXp;

  /// Bonus XP from completing the UTC daily challenge.
  final int dailyBonusXp;

  /// Scaling multiplier applied for [GameMode].
  final double modeMultiplier;

  /// Scaling multiplier applied for [AiDifficulty].
  final double difficultyMultiplier;

  /// Sum of all credit payouts.
  int get totalCredits =>
      positionCredits + driftCredits + cleanLapCredits + dailyBonusCredits;

  /// Sum of all XP payouts.
  int get totalXp => positionXp + driftXp + cleanLapXp + dailyBonusXp;
}

/// Reason a garage purchase request was rejected.
enum PurchaseFailureReason {
  /// Wallet balance is lower than the required credit cost.
  insufficientCredits,

  /// Vehicle or wheel style is already unlocked.
  alreadyOwned,

  /// Target vehicle does not exist in [VehicleSpec.roster].
  unknownVehicle,

  /// Vehicle must be purchased before buying wheels or upgrades.
  vehicleNotOwned,

  /// Upgrade category is already at [maxUpgradeLevel].
  alreadyMaxLevel,

  /// Upgrade target level is outside `[1, maxUpgradeLevel]`.
  invalidTargetLevel,
}

/// Immutable result of validating and executing a credit purchase.
final class PurchaseResult<T> {
  /// Creates a successful purchase result.
  const PurchaseResult.success({
    required this.value,
    required this.cost,
    required this.remainingCredits,
  }) : succeeded = true,
       failureReason = null;

  /// Creates a rejected purchase result leaving balance unchanged.
  const PurchaseResult.failure({
    required this.failureReason,
    required this.cost,
    required this.remainingCredits,
  }) : succeeded = false,
       value = null;

  /// Whether the transaction succeeded.
  final bool succeeded;

  /// Updated state object when [succeeded] is `true`.
  final T? value;

  /// Credit cost evaluated for the transaction.
  final int cost;

  /// Wallet balance after the transaction (unchanged on failure).
  final int remainingCredits;

  /// Failure explanation when [succeeded] is `false`.
  final PurchaseFailureReason? failureReason;
}

/// Pure-Dart APEX//VOID progression economy.
///
/// Strictly zero ads and zero in-app purchases: every car, wheel style, and
/// performance upgrade is earned exclusively through in-game credits and XP.
abstract final class Economy {
  /// Whether advertisements are enabled (always `false`).
  static const bool adsEnabled = false;

  /// Whether real-money in-app purchases are enabled (always `false`).
  static const bool iapEnabled = false;

  /// Credit payout per clean lap before difficulty scaling.
  static const int baseCleanLapCredits = 450;

  /// XP payout per clean lap before difficulty scaling.
  static const int baseCleanLapXp = 90;

  /// Drift score points required per bonus credit.
  static const double driftPointsPerCredit = 2.5;

  /// Drift score points required per bonus XP.
  static const double driftPointsPerXp = 15.0;

  /// Cumulative XP required to reach [level] (level 1 requires `0` XP).
  static int xpForLevel(int level) {
    if (level <= 1) {
      return 0;
    }
    var total = 0;
    for (var k = 1; k < level; k++) {
      final step = k - 1;
      total += 500 + step * 250 + step * step * 25;
    }
    return total;
  }

  /// Additional XP required to advance from [level] to `level + 1`.
  static int xpDeltaForNextLevel(int level) {
    final safeLevel = math.max(1, level);
    return xpForLevel(safeLevel + 1) - xpForLevel(safeLevel);
  }

  /// Computes the 1-based player level for cumulative [totalXp].
  static int levelForTotalXp(int totalXp) {
    if (totalXp <= 0) {
      return 1;
    }
    var level = 1;
    while (xpForLevel(level + 1) <= totalXp) {
      level++;
    }
    return level;
  }

  /// Returns normalized progress `[0.0, 1.0)` within the player's current level.
  static double levelProgressFraction(int totalXp) {
    final safeXp = math.max(0, totalXp);
    final level = levelForTotalXp(safeXp);
    final floorXp = xpForLevel(level);
    final span = xpDeltaForNextLevel(level);
    if (span <= 0) {
      return 0.0;
    }
    return ((safeXp - floorXp) / span).clamp(0.0, 1.0);
  }

  /// Returns the credit multiplier for [mode].
  static double modeMultiplierFor(GameMode mode) {
    switch (mode) {
      case GameMode.quickRace:
        return 1.0;
      case GameMode.championship:
        return 1.45;
      case GameMode.timeTrial:
        return 0.85;
      case GameMode.driftChallenge:
        return 1.15;
      case GameMode.elimination:
        return 1.30;
      case GameMode.freeRoam:
        return 0.25;
    }
  }

  /// Returns the credit and XP multiplier for [difficulty].
  static double difficultyMultiplierFor(AiDifficulty difficulty) {
    switch (difficulty) {
      case AiDifficulty.rookie:
        return 0.85;
      case AiDifficulty.pro:
        return 1.0;
      case AiDifficulty.apex:
        return 1.30;
      case AiDifficulty.voidTier:
        return 1.65;
    }
  }

  /// Calculates credits and XP earned for a finished race.
  static RaceReward calculateRaceReward(RaceFinishReport report) {
    final modeMult = modeMultiplierFor(report.mode);
    final diffMult = difficultyMultiplierFor(report.difficulty);
    final combinedMult = modeMult * diffMult;

    final clampedTotal = math.max(1, report.totalRacers);
    final clampedPos = report.position.clamp(1, clampedTotal);

    final basePositionCredits = switch (clampedPos) {
      1 => 4200,
      2 => 3000,
      3 => 2200,
      4 => 1650,
      5 => 1300,
      6 => 1050,
      7 => 850,
      _ => 700,
    };
    final basePositionXp = switch (clampedPos) {
      1 => 420,
      2 => 320,
      3 => 250,
      4 => 200,
      5 => 165,
      6 => 140,
      7 => 120,
      _ => 100,
    };

    final posCredits = (basePositionCredits * combinedMult).round();
    final posXp = (basePositionXp * combinedMult).round();

    final safeDrift = report.driftScore.isFinite && report.driftScore > 0.0
        ? report.driftScore
        : 0.0;
    final driftWeight = report.mode == GameMode.driftChallenge ? 1.5 : 1.0;
    final driftCredits = math.min(
      6000,
      ((safeDrift / driftPointsPerCredit) * driftWeight).round(),
    );
    final driftXp = math.min(
      500,
      ((safeDrift / driftPointsPerXp) * driftWeight).round(),
    );

    final safeCleanLaps = math.max(0, report.cleanLaps);
    final cleanLapCredits = (safeCleanLaps * baseCleanLapCredits * diffMult)
        .round();
    final cleanLapXp = (safeCleanLaps * baseCleanLapXp * diffMult).round();

    final dailyCredits = report.dailyChallengeCompleted
        ? math.max(0, report.dailyBonusCredits)
        : 0;
    final dailyXp = report.dailyChallengeCompleted
        ? math.max(0, report.dailyBonusXp)
        : 0;

    return RaceReward(
      positionCredits: posCredits,
      driftCredits: driftCredits,
      cleanLapCredits: cleanLapCredits,
      dailyBonusCredits: dailyCredits,
      positionXp: posXp,
      driftXp: driftXp,
      cleanLapXp: cleanLapXp,
      dailyBonusXp: dailyXp,
      modeMultiplier: modeMult,
      difficultyMultiplier: diffMult,
    );
  }

  /// Purchase price in credits for [spec].
  static int carPrice(VehicleSpec spec) => math.max(0, spec.price);

  /// Purchase price in credits for unlocking a [WheelStyle].
  static int wheelPrice(WheelStyle style) {
    switch (style) {
      case WheelStyle.stockSpoke:
        return 0;
      case WheelStyle.aeroDish:
        return 6500;
      case WheelStyle.meshSplit:
        return 12000;
      case WheelStyle.deepConcave:
        return 18500;
      case WheelStyle.voidForged:
        return 28000;
    }
  }

  /// Upgrade price in credits for installing [targetLevel] (`1..5`) of
  /// [category] on [spec].
  static int upgradePrice(
    VehicleSpec spec,
    UpgradeCategory category,
    int targetLevel,
  ) {
    if (targetLevel <= 0 || targetLevel > maxUpgradeLevel) {
      return 0;
    }
    final baseTier = 1800.0 + spec.price * 0.045;
    final categoryMult = switch (category) {
      UpgradeCategory.engine => 1.15,
      UpgradeCategory.turbo => 1.25,
      UpgradeCategory.tyres => 1.00,
      UpgradeCategory.brakes => 0.90,
      UpgradeCategory.nitro => 1.10,
    };
    final levelMult = switch (targetLevel) {
      1 => 1.0,
      2 => 1.75,
      3 => 2.8,
      4 => 4.2,
      _ => 6.0,
    };
    final rawCost = baseTier * categoryMult * levelMult;
    return math.max(100, (rawCost / 100.0).round() * 100);
  }

  /// Validates and purchases [carId] from [garage] using [credits].
  static PurchaseResult<GarageState> purchaseCar({
    required GarageState garage,
    required int credits,
    required String carId,
    bool autoSelect = true,
  }) {
    final spec = GarageState.specById(carId);
    if (spec == null) {
      return PurchaseResult<GarageState>.failure(
        failureReason: PurchaseFailureReason.unknownVehicle,
        cost: 0,
        remainingCredits: credits,
      );
    }
    if (garage.ownsCar(carId)) {
      return PurchaseResult<GarageState>.failure(
        failureReason: PurchaseFailureReason.alreadyOwned,
        cost: carPrice(spec),
        remainingCredits: credits,
      );
    }
    final cost = carPrice(spec);
    if (credits < cost) {
      return PurchaseResult<GarageState>.failure(
        failureReason: PurchaseFailureReason.insufficientCredits,
        cost: cost,
        remainingCredits: credits,
      );
    }
    var nextGarage = garage.unlockCar(carId);
    if (autoSelect) {
      nextGarage = nextGarage.selectCar(carId);
    }
    return PurchaseResult<GarageState>.success(
      value: nextGarage,
      cost: cost,
      remainingCredits: credits - cost,
    );
  }

  /// Validates and purchases [style] for owned [carId] using [credits].
  static PurchaseResult<GarageState> purchaseWheel({
    required GarageState garage,
    required int credits,
    required String carId,
    required WheelStyle style,
    bool autoEquip = true,
  }) {
    final spec = GarageState.specById(carId);
    if (spec == null) {
      return PurchaseResult<GarageState>.failure(
        failureReason: PurchaseFailureReason.unknownVehicle,
        cost: 0,
        remainingCredits: credits,
      );
    }
    if (!garage.ownsCar(carId)) {
      return PurchaseResult<GarageState>.failure(
        failureReason: PurchaseFailureReason.vehicleNotOwned,
        cost: wheelPrice(style),
        remainingCredits: credits,
      );
    }
    if (garage.ownsWheel(carId, style)) {
      return PurchaseResult<GarageState>.failure(
        failureReason: PurchaseFailureReason.alreadyOwned,
        cost: wheelPrice(style),
        remainingCredits: credits,
      );
    }
    final cost = wheelPrice(style);
    if (credits < cost) {
      return PurchaseResult<GarageState>.failure(
        failureReason: PurchaseFailureReason.insufficientCredits,
        cost: cost,
        remainingCredits: credits,
      );
    }
    final nextGarage = garage.unlockWheel(carId, style, equip: autoEquip);
    return PurchaseResult<GarageState>.success(
      value: nextGarage,
      cost: cost,
      remainingCredits: credits - cost,
    );
  }

  /// Validates and purchases the next level of [category] on owned [carId].
  static PurchaseResult<GarageState> purchaseUpgrade({
    required GarageState garage,
    required int credits,
    required String carId,
    required UpgradeCategory category,
  }) {
    final spec = GarageState.specById(carId);
    if (spec == null) {
      return PurchaseResult<GarageState>.failure(
        failureReason: PurchaseFailureReason.unknownVehicle,
        cost: 0,
        remainingCredits: credits,
      );
    }
    if (!garage.ownsCar(carId)) {
      return PurchaseResult<GarageState>.failure(
        failureReason: PurchaseFailureReason.vehicleNotOwned,
        cost: 0,
        remainingCredits: credits,
      );
    }
    final currentLevel = garage
        .customizationFor(carId)
        .upgrades
        .levelFor(category);
    if (currentLevel >= maxUpgradeLevel) {
      return PurchaseResult<GarageState>.failure(
        failureReason: PurchaseFailureReason.alreadyMaxLevel,
        cost: 0,
        remainingCredits: credits,
      );
    }
    final targetLevel = currentLevel + 1;
    final cost = upgradePrice(spec, category, targetLevel);
    if (targetLevel <= 0 || targetLevel > maxUpgradeLevel) {
      return PurchaseResult<GarageState>.failure(
        failureReason: PurchaseFailureReason.invalidTargetLevel,
        cost: 0,
        remainingCredits: credits,
      );
    }
    if (credits < cost) {
      return PurchaseResult<GarageState>.failure(
        failureReason: PurchaseFailureReason.insufficientCredits,
        cost: cost,
        remainingCredits: credits,
      );
    }
    final nextGarage = garage.setUpgradeLevel(carId, category, targetLevel);
    return PurchaseResult<GarageState>.success(
      value: nextGarage,
      cost: cost,
      remainingCredits: credits - cost,
    );
  }
}