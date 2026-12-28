/// Zero-allocation mutable container for smoothed per-frame render telemetry.
///
/// Timing metrics use an exponential moving average (EMA) with smoothing factor
/// [emaAlpha] so diagnostic HUD readouts remain stable and legible.
final class FrameMetrics {
  /// Creates a frame telemetry tracker.
  FrameMetrics({this.emaAlpha = defaultEmaAlpha})
    : assert(emaAlpha > 0.0 && emaAlpha <= 1.0, 'emaAlpha must be in (0, 1]');

  /// Default exponential moving average smoothing factor.
  static const double defaultEmaAlpha = 0.1;

  /// Smoothing factor applied to timing samples after the first valid frame.
  final double emaAlpha;

  /// Smoothed frames per second.
  double fps = 0.0;

  /// Smoothed total frame duration in milliseconds.
  double frameTimeMs = 0.0;

  /// Smoothed CPU frame work duration in milliseconds.
  double cpuMs = 0.0;

  /// Draw calls submitted in the most recent valid frame.
  int draws = 0;

  /// Instances rendered in the most recent valid frame.
  int instances = 0;

  /// Vertices processed in the most recent valid frame.
  int vertices = 0;

  /// Render batches recorded in the most recent valid frame.
  int batches = 0;

  /// Number of valid frames recorded since creation or last [reset].
  int frameCount = 0;

  /// Records telemetry for a completed frame.
  ///
  /// Non-finite, zero, and negative [deltaSeconds] values are ignored safely.
  void recordFrame({
    required double deltaSeconds,
    required double cpuMs,
    required int draws,
    required int instances,
    required int vertices,
    required int batches,
  }) {
    if (!deltaSeconds.isFinite || deltaSeconds <= 0.0) {
      return;
    }

    final sampleFrameMs = deltaSeconds * 1000.0;
    final sampleFps = 1.0 / deltaSeconds;
    final sampleCpuMs = cpuMs.isFinite && cpuMs >= 0.0 ? cpuMs : 0.0;

    if (frameCount == 0) {
      frameTimeMs = sampleFrameMs;
      fps = sampleFps;
      this.cpuMs = sampleCpuMs;
    } else {
      frameTimeMs += emaAlpha * (sampleFrameMs - frameTimeMs);
      fps += emaAlpha * (sampleFps - fps);
      this.cpuMs += emaAlpha * (sampleCpuMs - this.cpuMs);
    }

    this.draws = draws;
    this.instances = instances;
    this.vertices = vertices;
    this.batches = batches;
    frameCount++;
  }

  /// Clears all smoothed timing and geometry counter fields.
  void reset() {
    fps = 0.0;
    frameTimeMs = 0.0;
    cpuMs = 0.0;
    draws = 0;
    instances = 0;
    vertices = 0;
    batches = 0;
    frameCount = 0;
  }
}
