import 'dart:math' as math;

import 'package:apex_void/vehicle/vehicle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TyreModel', () {
    const model = TyreModel();

    test('zero normal load produces zero forces and zero skid', () {
      final out = TyreForces();

      model.computeForces(
        normalLoadN: 0.0,
        slipRatio: 0.35,
        slipAngleRad: 0.25,
        gripMu: 1.2,
        surfaceGrip: 1.0,
        handbrakeFactor: 0.0,
        out: out,
      );

      expect(out.longitudinalForce, 0.0);
      expect(out.lateralForce, 0.0);
      expect(out.skidIntensity, 0.0);
      expect(out.totalSlip.isFinite, isTrue);
    });

    test('zero slip produces zero longitudinal and lateral forces', () {
      final out = TyreForces();

      model.computeForces(
        normalLoadN: 3500.0,
        slipRatio: 0.0,
        slipAngleRad: 0.0,
        gripMu: 1.2,
        surfaceGrip: 1.0,
        handbrakeFactor: 0.0,
        out: out,
      );

      expect(out.longitudinalForce, 0.0);
      expect(out.lateralForce, 0.0);
      expect(out.totalSlip, 0.0);
      expect(out.skidIntensity, 0.0);
    });

    test(
      'positive slip ratio drives forward and negative slip ratio brakes',
      () {
        final driveOut = TyreForces();
        final brakeOut = TyreForces();

        model.computeForces(
          normalLoadN: 3500.0,
          slipRatio: 0.15,
          slipAngleRad: 0.0,
          gripMu: 1.2,
          surfaceGrip: 1.0,
          handbrakeFactor: 0.0,
          out: driveOut,
        );
        model.computeForces(
          normalLoadN: 3500.0,
          slipRatio: -0.15,
          slipAngleRad: 0.0,
          gripMu: 1.2,
          surfaceGrip: 1.0,
          handbrakeFactor: 0.0,
          out: brakeOut,
        );

        expect(driveOut.longitudinalForce, greaterThan(0.0));
        expect(brakeOut.longitudinalForce, lessThan(0.0));
        expect(driveOut.lateralForce, closeTo(0.0, 1e-6));
        expect(brakeOut.lateralForce, closeTo(0.0, 1e-6));
        expect(
          driveOut.longitudinalForce.abs(),
          closeTo(brakeOut.longitudinalForce.abs(), 1e-3),
        );
      },
    );

    test('lower surface grip scales peak force proportionally', () {
      const normalLoadN = 4000.0;
      const gripMu = 1.15;
      final dryLong = TyreForces();
      final wetLong = TyreForces();
      final dryLat = TyreForces();
      final wetLat = TyreForces();

      model.computeForces(
        normalLoadN: normalLoadN,
        slipRatio: 0.2,
        slipAngleRad: 0.0,
        gripMu: gripMu,
        surfaceGrip: 1.0,
        handbrakeFactor: 0.0,
        out: dryLong,
      );
      model.computeForces(
        normalLoadN: normalLoadN,
        slipRatio: 0.2,
        slipAngleRad: 0.0,
        gripMu: gripMu,
        surfaceGrip: 0.5,
        handbrakeFactor: 0.0,
        out: wetLong,
      );
      model.computeForces(
        normalLoadN: normalLoadN,
        slipRatio: 0.0,
        slipAngleRad: 0.2,
        gripMu: gripMu,
        surfaceGrip: 1.0,
        handbrakeFactor: 0.0,
        out: dryLat,
      );
      model.computeForces(
        normalLoadN: normalLoadN,
        slipRatio: 0.0,
        slipAngleRad: 0.2,
        gripMu: gripMu,
        surfaceGrip: 0.5,
        handbrakeFactor: 0.0,
        out: wetLat,
      );

      expect(dryLong.longitudinalForce, greaterThan(0.0));
      expect(
        wetLong.longitudinalForce / dryLong.longitudinalForce,
        closeTo(0.5, 0.05),
      );
      expect(dryLat.lateralForce.abs(), greaterThan(0.0));
      expect(
        wetLat.lateralForce.abs() / dryLat.lateralForce.abs(),
        closeTo(0.5, 0.05),
      );
    });

    test('combined high slip is clamped by the friction circle', () {
      const normalLoadN = 3800.0;
      const gripMu = 1.25;
      const surfaceGrip = 0.9;
      const maxGripForce = normalLoadN * gripMu * surfaceGrip * 1.05;
      final out = TyreForces();

      model.computeForces(
        normalLoadN: normalLoadN,
        slipRatio: 1.5,
        slipAngleRad: 0.9,
        gripMu: gripMu,
        surfaceGrip: surfaceGrip,
        handbrakeFactor: 0.0,
        out: out,
      );

      final combinedForce = math.sqrt(
        out.longitudinalForce * out.longitudinalForce +
            out.lateralForce * out.lateralForce,
      );

      expect(out.longitudinalForce.isFinite, isTrue);
      expect(out.lateralForce.isFinite, isTrue);
      expect(out.totalSlip, greaterThan(0.0));
      expect(combinedForce, lessThanOrEqualTo(maxGripForce));
      expect(combinedForce, greaterThan(0.0));
    });

    test('handbrake reduces force capacity and increases skid intensity', () {
      final gripOut = TyreForces();
      final handbrakeOut = TyreForces();

      model.computeForces(
        normalLoadN: 3600.0,
        slipRatio: 0.05,
        slipAngleRad: 0.18,
        gripMu: 1.2,
        surfaceGrip: 1.0,
        handbrakeFactor: 0.0,
        out: gripOut,
      );
      model.computeForces(
        normalLoadN: 3600.0,
        slipRatio: 0.05,
        slipAngleRad: 0.18,
        gripMu: 1.2,
        surfaceGrip: 1.0,
        handbrakeFactor: 1.0,
        out: handbrakeOut,
      );

      final gripMagnitude = math.sqrt(
        gripOut.longitudinalForce * gripOut.longitudinalForce +
            gripOut.lateralForce * gripOut.lateralForce,
      );
      final handbrakeMagnitude = math.sqrt(
        handbrakeOut.longitudinalForce * handbrakeOut.longitudinalForce +
            handbrakeOut.lateralForce * handbrakeOut.lateralForce,
      );

      expect(handbrakeMagnitude, lessThan(gripMagnitude));
      expect(handbrakeOut.skidIntensity, greaterThan(gripOut.skidIntensity));
    });
  });
}
