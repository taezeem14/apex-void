import 'package:apex_void/meta/meta.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DailyChallenge', () {
    test('produces identical challenge for same UTC calendar day', () {
      final morning = DailyChallenge.forUtcDate(DateTime.utc(2026, 12, 28, 3));
      final night = DailyChallenge.forUtcDate(
        DateTime.utc(2026, 12, 28, 23, 59),
      );
      expect(morning, equals(night));
      expect(morning.dateKey, '2026-12-28');
    });

    test('differs across distinct UTC days and round-trips JSON', () {
      final dayA = DailyChallenge.forUtcDate(DateTime.utc(2026, 12, 28));
      final dayB = DailyChallenge.forUtcDate(DateTime.utc(2026, 12, 29));
      expect(dayA.seed, isNot(equals(dayB.seed)));
      final roundTripped = DailyChallenge.fromJson(dayA.toJson());
      expect(roundTripped, equals(dayA));
    });
  });
}
