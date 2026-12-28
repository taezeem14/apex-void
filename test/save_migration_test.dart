import 'package:apex_void/meta/meta.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SaveSnapshot migration', () {
    test('migrates legacy v1 flat JSON to v2 without mutating input', () {
      final v1 = <String, dynamic>{
        'schemaVersion': 1,
        'credits': 14250,
        'xp': 3200,
        'ownedCars': <String>[VehicleSpec.phantom.id, VehicleSpec.eclipse.id],
        'selectedCar': VehicleSpec.eclipse.id,
        'carUpgrades': <String, dynamic>{
          VehicleSpec.eclipse.id: <String, dynamic>{
            'engine': 2,
            'turbo': 1,
            'tyres': 0,
            'brakes': 1,
            'nitro': 3,
          },
        },
        'unlockedAchievements': <String>['firstVictory'],
        'settings': <String, dynamic>{
          'colorBlindSafeHud': true,
          'reducedMotion': true,
          'textScale': 1.15,
          'hapticsEnabled': false,
          'masterVolume': 0.7,
        },
        'bestLaps': <String, dynamic>{'coastal_1': 48.25},
        'racesCompleted': 7,
        'wins': 3,
      };

      final snapshot = SaveSnapshot.fromJson(v1);
      expect(snapshot.schemaVersion, currentSaveSchemaVersion);
      expect(snapshot.credits, 14250);
      expect(snapshot.totalXp, 3200);
      expect(snapshot.garage.selectedCarId, VehicleSpec.eclipse.id);
      expect(snapshot.garage.ownsCar(VehicleSpec.eclipse.id), isTrue);
      expect(snapshot.accessibility.colorBlindSafeHud, isTrue);
      expect(snapshot.accessibility.reducedMotion, isTrue);
      expect(snapshot.accessibility.textScale, closeTo(1.15, 1e-6));
      expect(snapshot.accessibility.hapticsEnabled, isFalse);
      expect(snapshot.bestLapTimesSec['coastal_1'], closeTo(48.25, 1e-6));
      expect(snapshot.totalRacesCompleted, 7);
      expect(snapshot.totalWins, 3);
      expect(v1['schemaVersion'], 1);
    });

    test('rejects future schema versions', () {
      expect(
        () => migrateSaveJson(<String, dynamic>{'schemaVersion': 99}),
        throwsFormatException,
      );
    });

    test('InMemorySaveStore round-trips JSON snapshots', () async {
      final store = InMemorySaveStore();
      final original = SaveSnapshot.initial(
        nowUtc: DateTime.utc(2026, 12, 28),
      ).copyWith(credits: 9000, totalXp: 1500, totalWins: 2);
      await store.save(original);
      final loaded = await store.load();
      expect(loaded, isNotNull);
      expect(loaded!.credits, 9000);
      expect(loaded.totalXp, 1500);
      expect(loaded.totalWins, 2);
    });
  });
}
