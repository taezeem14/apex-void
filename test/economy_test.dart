import 'package:apex_void/ai/ai.dart';
import 'package:apex_void/meta/meta.dart';
import 'package:apex_void/race/race.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Economy', () {
    test('zero ads and zero IAP invariant holds', () {
      expect(Economy.adsEnabled, isFalse);
      expect(Economy.iapEnabled, isFalse);
    });

    test('XP curve is strictly increasing and round-trips levels', () {
      var prev = -1;
      for (var lvl = 1; lvl <= 25; lvl++) {
        final xp = Economy.xpForLevel(lvl);
        expect(xp, greaterThan(prev));
        expect(Economy.levelForTotalXp(xp), lvl);
        prev = xp;
      }
      expect(Economy.levelProgressFraction(0), 0.0);
    });

    test('race rewards scale by position, mode, and difficulty', () {
      const p1Void = RaceFinishReport(
        mode: GameMode.championship,
        difficulty: AiDifficulty.voidTier,
        position: 1,
        driftScore: 1500.0,
        cleanLaps: 2,
      );
      const p6Rookie = RaceFinishReport(
        mode: GameMode.quickRace,
        difficulty: AiDifficulty.rookie,
        position: 6,
      );
      final high = Economy.calculateRaceReward(p1Void);
      final low = Economy.calculateRaceReward(p6Rookie);
      expect(high.totalCredits, greaterThan(low.totalCredits));
      expect(high.totalXp, greaterThan(low.totalXp));
      expect(high.driftCredits, greaterThan(0));
      expect(high.cleanLapCredits, greaterThan(0));
    });

    test(
      'car, wheel, and upgrade purchases validate credits and ownership',
      () {
        final garage = GarageState.initial();
        const targetCar = VehicleSpec.vectra;
        final tooPoor = Economy.purchaseCar(
          garage: garage,
          credits: targetCar.price - 1,
          carId: targetCar.id,
        );
        expect(tooPoor.succeeded, isFalse);
        expect(
          tooPoor.failureReason,
          PurchaseFailureReason.insufficientCredits,
        );

        final boughtCar = Economy.purchaseCar(
          garage: garage,
          credits: 200000,
          carId: targetCar.id,
        );
        expect(boughtCar.succeeded, isTrue);
        expect(boughtCar.value!.ownsCar(targetCar.id), isTrue);

        final duplicate = Economy.purchaseCar(
          garage: boughtCar.value!,
          credits: boughtCar.remainingCredits,
          carId: targetCar.id,
        );
        expect(duplicate.succeeded, isFalse);
        expect(duplicate.failureReason, PurchaseFailureReason.alreadyOwned);

        final wheel = Economy.purchaseWheel(
          garage: boughtCar.value!,
          credits: boughtCar.remainingCredits,
          carId: targetCar.id,
          style: WheelStyle.aeroDish,
        );
        expect(wheel.succeeded, isTrue);

        final upgrade = Economy.purchaseUpgrade(
          garage: wheel.value!,
          credits: wheel.remainingCredits,
          carId: targetCar.id,
          category: UpgradeCategory.engine,
        );
        expect(upgrade.succeeded, isTrue);
        expect(
          upgrade.value!
              .customizationFor(targetCar.id)
              .upgrades
              .levelFor(UpgradeCategory.engine),
          1,
        );
      },
    );
  });
}
