/// Deterministic 32-bit pseudo-random number generator (Mulberry32).
///
/// Produces identical sequences across Dart VM, AOT mobile, and web targets by
/// performing explicit 32-bit masked multiplication.
final class SeededRandom {
  /// Creates a generator seeded with the lower 32 bits of [seed].
  SeededRandom(int seed) : _state = seed & 0xFFFFFFFF;

  int _state;

  /// Computes a deterministic integer seed for a UTC calendar day.
  ///
  /// Packs `YYYYMMDD` and mixes it through a 32-bit avalanche finalizer so
  /// consecutive dates produce uncorrelated tracks.
  static int dailySeed(DateTime utcDate) {
    final utc = utcDate.toUtc();
    final packed = utc.year * 10000 + utc.month * 100 + utc.day;
    var h = (packed ^ 0x9E3779B9) & 0xFFFFFFFF;
    h = _mul32(h ^ (h >>> 16), 0x85EBCA6B);
    h = _mul32(h ^ (h >>> 13), 0xC2B2AE35);
    return (h ^ (h >>> 16)) & 0xFFFFFFFF;
  }

  /// Returns the next uniformly distributed double in `[0.0, 1.0)`.
  double nextDouble() => _nextUint32() / 4294967296.0;

  /// Returns the next uniformly distributed double in `[min, max)`.
  double nextRange(double min, double max) => min + (max - min) * nextDouble();

  /// Returns the next uniformly distributed integer in `[0, max)`.
  int nextInt(int max) {
    if (max <= 0) {
      throw RangeError.range(max, 1, null, 'max');
    }
    return _nextUint32() % max;
  }

  int _nextUint32() {
    _state = (_state + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = _state;
    t = _mul32(t ^ (t >>> 15), t | 1);
    final mixed = _mul32(t ^ (t >>> 7), t | 61);
    t = (t ^ ((t + mixed) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    return (t ^ (t >>> 14)) & 0xFFFFFFFF;
  }

  static int _mul32(int a, int b) {
    final aLow = a & 0xFFFF;
    final aHigh = (a >>> 16) & 0xFFFF;
    final bLow = b & 0xFFFF;
    final bHigh = (b >>> 16) & 0xFFFF;
    final low = aLow * bLow;
    final mid = (aLow * bHigh + aHigh * bLow) & 0xFFFF;
    return (low + (mid << 16)) & 0xFFFFFFFF;
  }
}