import 'dart:math' as math;
import 'dart:typed_data';

/// Engine synthesis layer voice matched to [AudioMixer] RPM crossfades.
enum EngineLayer {
  /// Deep low-frequency sub-bass firing rumble.
  sub,

  /// Rich odd/even harmonic mid-range growl with soft saturation.
  mid,

  /// Aggressive upper-harmonic high-RPM scream.
  high,

  /// Spooled turbine/nitro whine with subtle blade-pass modulation.
  turbo,
}

/// Pure Dart procedural PCM16 RIFF/WAVE synthesizer.
///
/// Produces completely self-generated, license-clean audio buffers (`Uint8List`
/// containing a canonical 44-byte RIFF/WAVE header and little-endian signed
/// 16-bit mono samples) with zero external assets or Flutter dependencies.
final class PcmSynth {
  /// Private constructor; all synthesis methods are static.
  const PcmSynth._();

  /// Default audio sample rate in hertz.
  static const int defaultSampleRate = 44100;

  /// Canonical RIFF/WAVE PCM header size in bytes.
  static const int wavHeaderSize = 44;

  static const double _twoPi = math.pi * 2.0;

  /// Encodes signed 16-bit mono [samples] into a RIFF/WAVE byte buffer.
  static Uint8List encodeWavPcm16(
    Int16List samples, {
    int sampleRate = defaultSampleRate,
  }) {
    final safeRate = sampleRate > 0 ? sampleRate : defaultSampleRate;
    final dataSize = samples.length * 2;
    final buffer = Uint8List(wavHeaderSize + dataSize);
    final view = ByteData.sublistView(buffer);

    // RIFF chunk descriptor.
    buffer[0] = 0x52; // R
    buffer[1] = 0x49; // I
    buffer[2] = 0x46; // F
    buffer[3] = 0x46; // F
    view.setUint32(4, 36 + dataSize, Endian.little);
    buffer[8] = 0x57; // W
    buffer[9] = 0x41; // A
    buffer[10] = 0x56; // V
    buffer[11] = 0x45; // E

    // fmt sub-chunk (uncompressed mono PCM16).
    buffer[12] = 0x66; // f
    buffer[13] = 0x6D; // m
    buffer[14] = 0x74; // t
    buffer[15] = 0x20; // ' '
    view.setUint32(16, 16, Endian.little); // PCM subchunk size
    view.setUint16(20, 1, Endian.little); // AudioFormat = PCM
    view.setUint16(22, 1, Endian.little); // NumChannels = 1 (mono)
    view.setUint32(24, safeRate, Endian.little); // SampleRate
    view.setUint32(28, safeRate * 2, Endian.little); // ByteRate
    view.setUint16(32, 2, Endian.little); // BlockAlign
    view.setUint16(34, 16, Endian.little); // BitsPerSample

    // data sub-chunk.
    buffer[36] = 0x64; // d
    buffer[37] = 0x61; // a
    buffer[38] = 0x74; // t
    buffer[39] = 0x61; // a
    view.setUint32(40, dataSize, Endian.little);

    var byteOffset = wavHeaderSize;
    for (var i = 0; i < samples.length; i++) {
      view.setInt16(byteOffset, samples[i], Endian.little);
      byteOffset += 2;
    }

    return buffer;
  }

  /// Generates a seamless loopable engine harmonic drone WAV buffer.
  ///
  /// The fundamental frequency is snapped to an exact integer cycle count over
  /// the buffer length so playback loops with zero phase discontinuity.
  static Uint8List generateEngineDrone({
    int sampleRate = defaultSampleRate,
    double baseFrequencyHz = 110.0,
    double durationSeconds = 1.0,
    EngineLayer layer = EngineLayer.mid,
  }) {
    final safeRate = _safeRate(sampleRate);
    final frameCount = _frameCount(safeRate, durationSeconds, minFrames: 64);
    final cycles = math.max(
      1,
      (math.max(20.0, baseFrequencyHz) * frameCount / safeRate).round(),
    );
    final baseOmega = _twoPi * cycles / frameCount;
    final out = Float32List(frameCount);

    for (var i = 0; i < frameCount; i++) {
      final phase = baseOmega * i;
      final sample = switch (layer) {
        EngineLayer.sub =>
          0.72 * math.sin(phase) +
              0.26 * math.sin(phase * 2.0 + 0.35) +
              0.14 * math.sin(phase * 3.0 - 0.15) +
              0.08 * math.sin(phase * 4.0),
        EngineLayer.mid => _softClip(
          0.55 * math.sin(phase) +
              0.42 * math.sin(phase * 2.0 + 0.12) +
              0.30 * math.sin(phase * 3.0 - 0.25) +
              0.18 * math.sin(phase * 4.0 + 0.40) +
              0.12 * math.sin(phase * 6.0),
          drive: 1.45,
        ),
        EngineLayer.high => _softClip(
          0.42 * math.sin(phase * 2.0) +
              0.36 * math.sin(phase * 3.0 + 0.2) +
              0.28 * math.sin(phase * 4.0 - 0.1) +
              0.22 * math.sin(phase * 5.0 + 0.5) +
              0.16 * math.sin(phase * 7.0) +
              0.10 * math.sin(phase * 9.0),
          drive: 1.65,
        ),
        EngineLayer.turbo =>
          (0.62 * math.sin(phase * 8.0) +
                  0.24 * math.sin(phase * 12.0 + 0.3) +
                  0.10 * math.sin(phase * 16.0)) *
              (0.84 + 0.16 * math.sin(phase)),
      };
      out[i] = sample;
    }

    return _normalizeAndEncode(out, safeRate, targetPeak: 0.88);
  }

  /// Generates a seamless loopable tyre squeal WAV using filtered noise and
  /// resonant slip harmonics with a crossfaded loop boundary.
  static Uint8List generateTyreSqueal({
    int sampleRate = defaultSampleRate,
    double durationSeconds = 1.0,
    int seed = 0x51A1,
  }) {
    final safeRate = _safeRate(sampleRate);
    final frameCount = _frameCount(safeRate, durationSeconds, minFrames: 256);
    final fadeLen = math.max(32, frameCount ~/ 10);
    final totalCount = frameCount + fadeLen;
    final rng = _XorShift32(seed);
    final raw = Float32List(totalCount);

    // Two-pole state-variable band-pass filter tuned for tarmac squeal.
    final fNorm =
        2.0 * math.sin(math.pi * _clampFreq(2150.0, safeRate) / safeRate);
    const q = 0.22;
    var low = 0.0;
    var band = 0.0;

    final scrubCycles = math.max(1, (1950.0 * frameCount / safeRate).round());
    final scrubOmega = _twoPi * scrubCycles / frameCount;
    final wobbleCycles = math.max(1, (7.0 * frameCount / safeRate).round());
    final wobbleOmega = _twoPi * wobbleCycles / frameCount;

    for (var i = 0; i < totalCount; i++) {
      final white = rng.nextSigned();
      final mod = 1.0 + 0.08 * math.sin(wobbleOmega * i);
      final f = math.min(0.85, fNorm * mod);
      low += f * band;
      final high = white - low - q * band;
      band += f * high;

      final harmonic =
          0.22 * math.sin(scrubOmega * i + 0.35 * math.sin(wobbleOmega * i));
      raw[i] = _softClip(band * 1.15 + harmonic, drive: 1.35);
    }

    final looped = _crossfadeLoop(raw, frameCount, fadeLen);
    return _normalizeAndEncode(looped, safeRate, targetPeak: 0.85);
  }

  /// Generates a seamless loopable aerodynamic wind rush WAV buffer.
  static Uint8List generateWindRush({
    int sampleRate = defaultSampleRate,
    double durationSeconds = 2.0,
    int seed = 0x771D,
  }) {
    final safeRate = _safeRate(sampleRate);
    final frameCount = _frameCount(safeRate, durationSeconds, minFrames: 256);
    final fadeLen = math.max(64, frameCount ~/ 8);
    final totalCount = frameCount + fadeLen;
    final rng = _XorShift32(seed);
    final raw = Float32List(totalCount);

    // Gentle pink-ish tilt followed by slow gust-modulated low-pass filter.
    var b0 = 0.0;
    var b1 = 0.0;
    var lp = 0.0;
    final gustOmega = _twoPi / frameCount;

    for (var i = 0; i < totalCount; i++) {
      final white = rng.nextSigned();
      b0 = 0.997 * b0 + white * 0.029;
      b1 = 0.965 * b1 + white * 0.085;
      final pink = b0 + b1 + white * 0.12;

      final gust = 0.55 + 0.45 * math.sin(gustOmega * i * 2.0);
      final cutoff = 0.045 + 0.085 * gust;
      lp += cutoff * (pink - lp);
      raw[i] = lp * (0.78 + 0.22 * gust);
    }

    final looped = _crossfadeLoop(raw, frameCount, fadeLen);
    return _normalizeAndEncode(looped, safeRate, targetPeak: 0.82);
  }

  /// Generates a one-shot chassis/barrier impact thud WAV buffer.
  static Uint8List generateImpactThud({
    int sampleRate = defaultSampleRate,
    double durationSeconds = 0.35,
    double intensity = 1.0,
    int seed = 0x1FA7,
  }) {
    final safeRate = _safeRate(sampleRate);
    final frameCount = _frameCount(safeRate, durationSeconds, minFrames: 64);
    final safeIntensity = _clamp01(intensity);
    final rng = _XorShift32(seed);
    final out = Float32List(frameCount);

    var phase = 0.0;
    var lpNoise = 0.0;

    for (var i = 0; i < frameCount; i++) {
      final t = i / safeRate;
      final attack = math.min(1.0, t / 0.0025);
      final bodyEnv = math.exp(-t * 14.0) * attack;
      final crunchEnv = math.exp(-t * 36.0) * attack;

      final freq = 46.0 + 135.0 * math.exp(-t * 28.0);
      phase += _twoPi * freq / safeRate;
      final subBody = math.sin(phase) * bodyEnv;

      final white = rng.nextSigned();
      lpNoise += 0.28 * (white - lpNoise);
      final crunch = lpNoise * crunchEnv * (0.45 + 0.55 * safeIntensity);

      out[i] =
          _softClip(subBody * 1.1 + crunch * 0.95, drive: 1.55) *
          (0.45 + 0.55 * safeIntensity);
    }

    return _normalizeAndEncode(out, safeRate, targetPeak: 0.92);
  }

  /// Generates a crisp race countdown beep WAV buffer.
  static Uint8List generateCountdownBeep({
    int sampleRate = defaultSampleRate,
    double durationSeconds = 0.18,
    double frequencyHz = 660.0,
  }) {
    final safeRate = _safeRate(sampleRate);
    final frameCount = _frameCount(safeRate, durationSeconds, minFrames: 32);
    final safeFreq = _clampFreq(frequencyHz, safeRate);
    final out = Float32List(frameCount);

    for (var i = 0; i < frameCount; i++) {
      final t = i / safeRate;
      final u = i / frameCount;
      final attack = math.min(1.0, t / 0.006);
      final release = math.min(1.0, (1.0 - u) / 0.28);
      final env = attack * release * math.exp(-t * 5.0);
      final phase = _twoPi * safeFreq * t;
      out[i] =
          (0.75 * math.sin(phase) +
              0.18 * math.sin(phase * 2.0) +
              0.07 * math.sin(phase * 3.0)) *
          env;
    }

    return _normalizeAndEncode(out, safeRate, targetPeak: 0.86);
  }

  /// Generates an ascending harmonic GO chime WAV buffer for race starts.
  static Uint8List generateGoChime({
    int sampleRate = defaultSampleRate,
    double durationSeconds = 0.55,
  }) {
    final safeRate = _safeRate(sampleRate);
    final frameCount = _frameCount(safeRate, durationSeconds, minFrames: 64);
    const notes = <double>[523.25, 783.99, 1046.50, 1318.51]; // C5 G5 C6 E6
    const offsets = <double>[0.0, 0.032, 0.064, 0.096];
    final out = Float32List(frameCount);

    for (var i = 0; i < frameCount; i++) {
      final t = i / safeRate;
      var sum = 0.0;
      for (var n = 0; n < notes.length; n++) {
        final localT = t - offsets[n];
        if (localT < 0.0) {
          continue;
        }
        final attack = math.min(1.0, localT / 0.005);
        final decay = math.exp(-localT * (4.8 + n * 0.6));
        final phase = _twoPi * _clampFreq(notes[n], safeRate) * localT;
        final voice =
            0.72 * math.sin(phase) +
            0.20 * math.sin(phase * 2.0) +
            0.08 * math.sin(phase * 3.0);
        sum += voice * attack * decay;
      }
      out[i] = _softClip(sum * 0.55, drive: 1.15);
    }

    return _normalizeAndEncode(out, safeRate, targetPeak: 0.90);
  }

  /// Generates a short tactile UI click WAV buffer.
  static Uint8List generateUiClick({
    int sampleRate = defaultSampleRate,
    double durationSeconds = 0.045,
  }) {
    final safeRate = _safeRate(sampleRate);
    final frameCount = _frameCount(safeRate, durationSeconds, minFrames: 16);
    final out = Float32List(frameCount);

    for (var i = 0; i < frameCount; i++) {
      final t = i / safeRate;
      final attack = math.min(1.0, t / 0.0012);
      final env = attack * math.exp(-t * 95.0);
      final pitch = 920.0 + 780.0 * math.exp(-t * 140.0);
      out[i] = math.sin(_twoPi * pitch * t) * env;
    }

    return _normalizeAndEncode(out, safeRate, targetPeak: 0.78);
  }

  /// Generates a seamless bar-aligned adaptive synthwave pulse loop WAV.
  ///
  /// [intensity] in `[0.0, 1.0]` controls arp harmonics, offbeat hats, and
  /// punchy bass presence so multiple stems or re-rendered loops can adapt to
  /// race pace.
  static Uint8List generateSynthwavePulseLoop({
    int sampleRate = defaultSampleRate,
    double bpm = 128.0,
    int bars = 2,
    double intensity = 0.8,
    int seed = 0x5E47,
  }) {
    final safeRate = _safeRate(sampleRate);
    final safeBpm = bpm.isFinite && bpm >= 60.0 && bpm <= 220.0 ? bpm : 128.0;
    final safeBars = math.max(1, bars);
    final safeIntensity = _clamp01(intensity);

    final secondsPerBeat = 60.0 / safeBpm;
    final totalBeats = safeBars * 4;
    final totalDuration = secondsPerBeat * totalBeats;
    final frameCount = _frameCount(safeRate, totalDuration, minFrames: 256);
    final samplesPerBeat = frameCount / totalBeats;
    final samplesPerStep = samplesPerBeat * 0.25; // 16th-note grid

    // Dark minor synthwave progression: A1, F1, C2, G1.
    const bassRootsHz = <double>[55.0, 43.65, 65.41, 49.0];
    const arpStepsHz = <double>[
      220.0, 261.63, 329.63, 392.0, // Am7
      174.61, 220.0, 261.63, 329.63, // Fmaj7
      261.63, 329.63, 392.0, 493.88, // Cmaj7
      196.0, 246.94, 293.66, 392.0, // G
    ];

    final rng = _XorShift32(seed);
    final out = Float32List(frameCount);
    var bassFilter = 0.0;
    var arpPhase = 0.0;

    for (var i = 0; i < frameCount; i++) {
      final t = i / safeRate;
      final beatPos = i / samplesPerBeat;
      final beatIndex = beatPos.floor() % totalBeats;
      final beatFrac = beatPos - beatPos.floor();
      final beatTime = beatFrac * secondsPerBeat;

      final stepPos = i / samplesPerStep;
      final stepIndex = stepPos.floor() % (totalBeats * 4);
      final stepFrac = stepPos - stepPos.floor();

      final chordIndex = (beatIndex ~/ 2) % bassRootsHz.length;
      final bassFreq = bassRootsHz[chordIndex];

      // 1. Punchy quarter-note kick pulse.
      final kickEnv = math.exp(-beatTime * 15.0);
      final kickPitch = 48.0 + 115.0 * math.exp(-beatTime * 34.0);
      final kick = math.sin(_twoPi * kickPitch * beatTime) * kickEnv;

      // 2. Sidechained driving 8th-note synthwave bassline.
      final sidechain = 0.25 + 0.75 * math.min(1.0, beatFrac * 2.4);
      final eighthGate = math.exp(-((beatFrac * 2.0) % 1.0) * 5.2);
      final rawBass =
          0.65 * math.sin(_twoPi * bassFreq * t) +
          0.35 * _sawtooth(_twoPi * bassFreq * t);
      final bassCutoff = 0.08 + 0.20 * safeIntensity;
      bassFilter += bassCutoff * (rawBass - bassFilter);
      final bass = bassFilter * sidechain * (0.55 + 0.45 * eighthGate);

      // 3. Shimmering 16th-note synth arpeggio layered with intensity.
      final arpFreq = arpStepsHz[(chordIndex * 4) + (stepIndex % 4)];
      arpPhase += _twoPi * _clampFreq(arpFreq, safeRate) / safeRate;
      if (arpPhase >= _twoPi) {
        arpPhase -= _twoPi;
      }
      final arpEnv = math.exp(-stepFrac * 4.5);
      final arp =
          (0.65 * math.sin(arpPhase) + 0.35 * math.sin(arpPhase * 2.0)) *
          arpEnv *
          (0.18 + 0.48 * safeIntensity);

      // 4. Crisp offbeat hi-hat noise scaled by intensity.
      final offbeatDist = (beatFrac - 0.5).abs();
      final hatEnv = beatFrac >= 0.5 ? math.exp(-(beatFrac - 0.5) * 32.0) : 0.0;
      final hat =
          (offbeatDist < 0.25 ? rng.nextSigned() * hatEnv : 0.0) *
          0.22 *
          safeIntensity;

      // Gentle end-of-loop micro-fade guarantees zero click at wrap boundary.
      final loopEnv = _boundaryFade(
        i,
        frameCount,
        math.min(128, frameCount ~/ 32),
      );
      final mix = kick * 0.58 + bass * 0.62 + arp * 0.45 + hat;
      out[i] = _softClip(mix, drive: 1.25) * loopEnv;
    }

    return _normalizeAndEncode(out, safeRate, targetPeak: 0.90);
  }

  /// Generates a seamless loopable crowd ambience bed WAV buffer.
  static Uint8List generateCrowdBed({
    int sampleRate = defaultSampleRate,
    double durationSeconds = 2.0,
    int seed = 0xC80D,
  }) {
    final safeRate = _safeRate(sampleRate);
    final frameCount = _frameCount(safeRate, durationSeconds, minFrames: 256);
    final fadeLen = math.max(64, frameCount ~/ 8);
    final totalCount = frameCount + fadeLen;
    final rng = _XorShift32(seed);
    final raw = Float32List(totalCount);

    final fNorm = math.min(
      0.85,
      2.0 * math.sin(math.pi * _clampFreq(680.0, safeRate) / safeRate),
    );
    var low = 0.0;
    var band = 0.0;
    final swellOmega = _twoPi / frameCount;

    for (var i = 0; i < totalCount; i++) {
      final white = rng.nextSigned();
      low += fNorm * band;
      final high = white - low - 0.65 * band;
      band += fNorm * high;

      final swell =
          0.74 +
          0.16 * math.sin(swellOmega * i * 3.0) +
          0.10 * math.sin(swellOmega * i * 5.0 + 1.1);
      raw[i] = (band * 0.85 + low * 0.25) * swell;
    }

    final looped = _crossfadeLoop(raw, frameCount, fadeLen);
    return _normalizeAndEncode(looped, safeRate, targetPeak: 0.80);
  }

  static int _safeRate(int sampleRate) =>
      sampleRate >= 8000 ? sampleRate : defaultSampleRate;

  static int _frameCount(
    int sampleRate,
    double durationSeconds, {
    required int minFrames,
  }) {
    final safeDur = durationSeconds.isFinite && durationSeconds > 0.01
        ? durationSeconds
        : 0.1;
    return math.max(minFrames, (sampleRate * safeDur).round());
  }

  static double _clampFreq(double freqHz, int sampleRate) {
    final nyquistSafe = sampleRate * 0.45;
    if (!freqHz.isFinite) {
      return 440.0;
    }
    return freqHz.clamp(20.0, nyquistSafe);
  }

  static double _clamp01(double value) {
    if (!value.isFinite) {
      return 0.0;
    }
    return value.clamp(0.0, 1.0);
  }

  static double _softClip(double x, {required double drive}) {
    final driven = x * drive;
    final exp2x = math.exp((2.0 * driven).clamp(-20.0, 20.0));
    return (exp2x - 1.0) / (exp2x + 1.0);
  }

  static double _sawtooth(double phase) {
    final wrapped = (phase / _twoPi) % 1.0;
    return wrapped * 2.0 - 1.0;
  }

  static double _boundaryFade(int index, int length, int fadeSamples) {
    if (fadeSamples <= 0) {
      return 1.0;
    }
    if (index < fadeSamples) {
      return index / fadeSamples;
    }
    final remaining = length - 1 - index;
    if (remaining < fadeSamples) {
      return remaining / fadeSamples;
    }
    return 1.0;
  }

  static Float32List _crossfadeLoop(
    Float32List raw,
    int loopLength,
    int fadeLen,
  ) {
    final looped = Float32List(loopLength);
    for (var i = 0; i < loopLength; i++) {
      if (i < fadeLen) {
        final t = i / fadeLen;
        final fadeIn = 0.5 - 0.5 * math.cos(math.pi * t);
        final fadeOut = 1.0 - fadeIn;
        looped[i] = raw[i] * fadeIn + raw[loopLength + i] * fadeOut;
      } else {
        looped[i] = raw[i];
      }
    }
    return looped;
  }

  static Uint8List _normalizeAndEncode(
    Float32List samples,
    int sampleRate, {
    required double targetPeak,
  }) {
    var peak = 0.0;
    for (var i = 0; i < samples.length; i++) {
      final absValue = samples[i].abs();
      if (absValue > peak) {
        peak = absValue;
      }
    }

    final scale = peak > 1e-6 ? targetPeak / peak : 0.0;
    final pcm = Int16List(samples.length);
    for (var i = 0; i < samples.length; i++) {
      final value = (samples[i] * scale).clamp(-1.0, 1.0);
      pcm[i] = (value * 32767.0).round();
    }
    return encodeWavPcm16(pcm, sampleRate: sampleRate);
  }
}

/// Deterministic fast 32-bit xorshift PRNG for reproducible noise synthesis.
final class _XorShift32 {
  _XorShift32(int seed) : _state = seed == 0 ? 0x9E3779B9 : seed & 0xFFFFFFFF;

  int _state;

  double nextSigned() {
    var x = _state;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= (x >> 17) & 0xFFFFFFFF;
    x ^= (x << 5) & 0xFFFFFFFF;
    _state = x;
    return (x / 2147483647.5) - 1.0;
  }
}