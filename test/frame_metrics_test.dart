import 'package:apex_void/core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FrameMetrics', () {
    test('starts in a zeroed state', () {
      final metrics = FrameMetrics();

      expect(metrics.fps, 0.0);
      expect(metrics.frameTimeMs, 0.0);
      expect(metrics.cpuMs, 0.0);
      expect(metrics.draws, 0);
      expect(metrics.instances, 0);
      expect(metrics.vertices, 0);
      expect(metrics.batches, 0);
      expect(metrics.frameCount, 0);
    });

    test('records frame counters and increments frameCount', () {
      final metrics = FrameMetrics();

      metrics.recordFrame(
        deltaSeconds: 1.0 / 60.0,
        cpuMs: 4.2,
        draws: 38,
        instances: 120,
        vertices: 42000,
        batches: 12,
      );

      expect(metrics.cpuMs, closeTo(4.2, 1e-6));
      expect(metrics.draws, 38);
      expect(metrics.instances, 120);
      expect(metrics.vertices, 42000);
      expect(metrics.batches, 12);
      expect(metrics.frameCount, 1);
    });

    test('applies EMA smoothing across multiple 60 FPS ticks', () {
      final metrics = FrameMetrics();

      for (var i = 0; i < 120; i++) {
        metrics.recordFrame(
          deltaSeconds: 1.0 / 60.0,
          cpuMs: 5.0,
          draws: 40,
          instances: 100,
          vertices: 50000,
          batches: 10,
        );
      }

      expect(metrics.frameCount, 120);
      expect(metrics.fps, closeTo(60.0, 1.0));
      expect(metrics.frameTimeMs, closeTo(1000.0 / 60.0, 0.5));

      // A single 30 FPS spike should pull the smoothed values toward 30 FPS
      // without snapping directly to the raw sample.
      metrics.recordFrame(
        deltaSeconds: 1.0 / 30.0,
        cpuMs: 9.0,
        draws: 42,
        instances: 104,
        vertices: 52000,
        batches: 11,
      );

      expect(metrics.frameCount, 121);
      expect(metrics.fps, lessThan(60.0));
      expect(metrics.fps, greaterThan(30.0));
      expect(metrics.frameTimeMs, greaterThan(1000.0 / 60.0));
      expect(metrics.frameTimeMs, lessThan(1000.0 / 30.0));
    });

    test('ignores zero, negative, and NaN frame deltas safely', () {
      final metrics = FrameMetrics();

      for (var i = 0; i < 10; i++) {
        metrics.recordFrame(
          deltaSeconds: 1.0 / 60.0,
          cpuMs: 3.5,
          draws: 25,
          instances: 60,
          vertices: 15000,
          batches: 8,
        );
      }

      final prevFps = metrics.fps;
      final prevFrameTimeMs = metrics.frameTimeMs;
      final prevFrameCount = metrics.frameCount;

      metrics.recordFrame(
        deltaSeconds: 0.0,
        cpuMs: 1.0,
        draws: 1,
        instances: 1,
        vertices: 1,
        batches: 1,
      );
      metrics.recordFrame(
        deltaSeconds: -0.016,
        cpuMs: 1.0,
        draws: 1,
        instances: 1,
        vertices: 1,
        batches: 1,
      );
      metrics.recordFrame(
        deltaSeconds: double.nan,
        cpuMs: 1.0,
        draws: 1,
        instances: 1,
        vertices: 1,
        batches: 1,
      );

      expect(metrics.fps, prevFps);
      expect(metrics.frameTimeMs, prevFrameTimeMs);
      expect(metrics.frameCount, prevFrameCount);
      expect(metrics.fps.isFinite, isTrue);
      expect(metrics.frameTimeMs.isFinite, isTrue);
    });

    test('reset returns all counters and smoothed timings to zero', () {
      final metrics = FrameMetrics();

      metrics.recordFrame(
        deltaSeconds: 1.0 / 60.0,
        cpuMs: 4.0,
        draws: 30,
        instances: 90,
        vertices: 20000,
        batches: 9,
      );

      metrics.reset();

      expect(metrics.fps, 0.0);
      expect(metrics.frameTimeMs, 0.0);
      expect(metrics.cpuMs, 0.0);
      expect(metrics.draws, 0);
      expect(metrics.instances, 0);
      expect(metrics.vertices, 0);
      expect(metrics.batches, 0);
      expect(metrics.frameCount, 0);
    });
  });
}
