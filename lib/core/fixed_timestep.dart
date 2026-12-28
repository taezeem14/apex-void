import 'game_config.dart';

/// Fixed-timestep accumulator with frame delta clamping and step limiting.
///
/// Advances simulation state in deterministic [fixedDt] increments and returns
/// an interpolation factor in `[0.0, 1.0]` for smooth visual rendering.
final class FixedTimestep {
  /// Creates a fixed-timestep driver.
  FixedTimestep({
    this.fixedDt = GameConfig.fixedDt,
    this.maxFrameDelta = GameConfig.maxFrameDeltaSeconds,
    this.maxStepsPerFrame = GameConfig.maxStepsPerFrame,
  }) : assert(fixedDt > 0.0, 'fixedDt must be positive'),
       assert(maxFrameDelta > 0.0, 'maxFrameDelta must be positive'),
       assert(maxStepsPerFrame > 0, 'maxStepsPerFrame must be positive');

  /// Duration of one simulation step in seconds.
  final double fixedDt;

  /// Upper clamp bound for incoming frame deltas in seconds.
  final double maxFrameDelta;

  /// Hard limit on simulation steps processed per rendered frame.
  final int maxStepsPerFrame;

  double _accumulator = 0.0;
  double _alpha = 0.0;
  int _totalSteps = 0;

  /// Current interpolation fraction in `[0.0, 1.0]` between the last two steps.
  double get alpha => _alpha;

  /// Unconsumed simulation time remaining in seconds.
  double get accumulator => _accumulator;

  /// Total number of fixed steps executed since creation or last [reset].
  int get totalSteps => _totalSteps;

  /// Advances the accumulator by [frameDeltaSeconds] and invokes [onStep] for
  /// each fixed step consumed.
  ///
  /// Non-finite, zero, and negative deltas are safely ignored. Returns the
  /// resulting interpolation alpha in `[0.0, 1.0]`.
  double step(double frameDeltaSeconds, void Function(double fixedDt) onStep) {
    if (!frameDeltaSeconds.isFinite || frameDeltaSeconds <= 0.0) {
      return _alpha;
    }

    final clampedDelta = frameDeltaSeconds > maxFrameDelta
        ? maxFrameDelta
        : frameDeltaSeconds;
    _accumulator += clampedDelta;

    var steps = 0;
    while (_accumulator >= fixedDt && steps < maxStepsPerFrame) {
      onStep(fixedDt);
      _accumulator -= fixedDt;
      steps++;
      _totalSteps++;
    }

    if (steps == maxStepsPerFrame && _accumulator >= fixedDt) {
      _accumulator = 0.0;
    }

    _alpha = (_accumulator / fixedDt).clamp(0.0, 1.0);
    return _alpha;
  }

  /// Clears accumulated time, interpolation alpha, and step count.
  void reset() {
    _accumulator = 0.0;
    _alpha = 0.0;
    _totalSteps = 0;
  }
}
