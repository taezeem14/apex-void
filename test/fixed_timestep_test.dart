import 'package:apex_void/core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FixedTimestep', () {
    const fixedDt = 1.0 / 120.0;

    test('default constructor aligns with GameConfig', () {
      final stepper = FixedTimestep();
      var steps = 0;

      final alpha = stepper.step(GameConfig.fixedDt, (_) => steps++);

      expect(GameConfig.fixedStepHz, 120);
      expect(GameConfig.fixedDt, closeTo(fixedDt, 1e-9));
      expect(steps, 1);
      expect(stepper.totalSteps, 1);
      expect(alpha, closeTo(0.0, 1e-6));
    });

    test('accumulates exact 120 Hz steps from a 60 Hz frame', () {
      final stepper = FixedTimestep(
        fixedDt: fixedDt,
        maxFrameDelta: 0.1,
        maxStepsPerFrame: 8,
      );
      final observedDts = <double>[];

      final alpha = stepper.step(1.0 / 60.0, observedDts.add);

      expect(observedDts, hasLength(2));
      expect(observedDts[0], closeTo(fixedDt, 1e-9));
      expect(observedDts[1], closeTo(fixedDt, 1e-9));
      expect(alpha, closeTo(0.0, 1e-6));
      expect(stepper.alpha, closeTo(0.0, 1e-6));
      expect(stepper.accumulator, closeTo(0.0, 1e-9));
      expect(stepper.totalSteps, 2);
    });

    test('preserves sub-step remainder and returns alpha in [0, 1]', () {
      final stepper = FixedTimestep(
        fixedDt: fixedDt,
        maxFrameDelta: 0.1,
        maxStepsPerFrame: 8,
      );
      var steps = 0;

      final alpha1 = stepper.step(fixedDt * 0.5, (_) => steps++);
      expect(steps, 0);
      expect(alpha1, closeTo(0.5, 1e-6));
      expect(alpha1, inInclusiveRange(0.0, 1.0));
      expect(stepper.accumulator, closeTo(fixedDt * 0.5, 1e-9));
      expect(stepper.totalSteps, 0);

      final alpha2 = stepper.step(fixedDt * 0.75, (_) => steps++);
      expect(steps, 1);
      expect(alpha2, closeTo(0.25, 1e-6));
      expect(alpha2, inInclusiveRange(0.0, 1.0));
      expect(stepper.accumulator, closeTo(fixedDt * 0.25, 1e-9));
      expect(stepper.totalSteps, 1);

      final alpha3 = stepper.step(fixedDt * 0.75, (_) => steps++);
      expect(steps, 2);
      expect(alpha3, closeTo(0.0, 1e-6));
      expect(stepper.accumulator, closeTo(0.0, 1e-9));
      expect(stepper.totalSteps, 2);
    });

    test('clamps frame delta to prevent spiral of death', () {
      final stepper = FixedTimestep(
        fixedDt: fixedDt,
        maxFrameDelta: fixedDt * 4,
        maxStepsPerFrame: 20,
      );
      var steps = 0;

      final alpha = stepper.step(1.0, (_) => steps++);

      expect(steps, 4);
      expect(stepper.totalSteps, 4);
      expect(alpha, inInclusiveRange(0.0, 1.0));
    });

    test('caps fixed steps per frame with maxStepsPerFrame', () {
      final stepper = FixedTimestep(
        fixedDt: fixedDt,
        maxFrameDelta: fixedDt * 20,
        maxStepsPerFrame: 5,
      );
      var steps = 0;

      final alpha = stepper.step(fixedDt * 12, (_) => steps++);

      expect(steps, 5);
      expect(stepper.totalSteps, 5);
      expect(alpha, inInclusiveRange(0.0, 1.0));
    });

    test('handles zero, negative, and NaN deltas safely', () {
      final stepper = FixedTimestep(
        fixedDt: fixedDt,
        maxFrameDelta: 0.1,
        maxStepsPerFrame: 8,
      );
      var steps = 0;

      // Seed a known sub-step remainder first.
      final baselineAlpha = stepper.step(fixedDt * 0.4, (_) => steps++);
      expect(steps, 0);
      expect(baselineAlpha, closeTo(0.4, 1e-6));

      expect(stepper.step(0.0, (_) => steps++), closeTo(0.4, 1e-6));
      expect(stepper.step(-0.016, (_) => steps++), closeTo(0.4, 1e-6));
      expect(stepper.step(double.nan, (_) => steps++), closeTo(0.4, 1e-6));

      expect(steps, 0);
      expect(stepper.totalSteps, 0);
      expect(stepper.accumulator, closeTo(fixedDt * 0.4, 1e-9));
      expect(stepper.alpha.isFinite, isTrue);
    });

    test('reset clears accumulator, alpha, and totalSteps', () {
      final stepper = FixedTimestep(
        fixedDt: fixedDt,
        maxFrameDelta: 0.1,
        maxStepsPerFrame: 8,
      );
      var steps = 0;

      stepper.step(fixedDt * 2.5, (_) => steps++);
      expect(steps, 2);
      expect(stepper.totalSteps, 2);
      expect(stepper.alpha, closeTo(0.5, 1e-6));

      stepper.reset();

      expect(stepper.accumulator, 0.0);
      expect(stepper.alpha, 0.0);
      expect(stepper.totalSteps, 0);
    });
  });
}
