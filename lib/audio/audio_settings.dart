/// Logical audio mix buses exposed to the player settings screen.
enum AudioBus {
  /// Global attenuation applied before every other bus.
  master,

  /// Engine harmonics, exhaust growl, and turbo/nitro whine.
  engine,

  /// Tyre squeal, aerodynamic wind rush, impacts, countdown, and UI clicks.
  sfx,

  /// Adaptive procedural synthwave soundtrack.
  music,

  /// Trackside crowd bed and gantry/finish swells.
  crowd,
}

/// Immutable per-bus volume configuration with mute and effective gain helpers.
///
/// Individual channel values are nominal linear gains in `[0.0, 1.0]`. Effective
/// gain getters clamp inputs into `[0.0, 1.0]` and return `0.0` while [muted]
/// is `true`.
final class AudioSettings {
  /// Creates an audio settings snapshot.
  const AudioSettings({
    this.master = 0.85,
    this.engine = 0.80,
    this.sfx = 0.85,
    this.music = 0.65,
    this.crowd = 0.55,
    this.muted = false,
  });

  /// Restores an [AudioSettings] instance from a serialized map.
  factory AudioSettings.fromMap(Map<String, Object?> map) {
    return AudioSettings(
      master: _readUnitDouble(map['master'], 0.85),
      engine: _readUnitDouble(map['engine'], 0.80),
      sfx: _readUnitDouble(map['sfx'], 0.85),
      music: _readUnitDouble(map['music'], 0.65),
      crowd: _readUnitDouble(map['crowd'], 0.55),
      muted: map['muted'] is bool ? map['muted']! as bool : false,
    );
  }

  /// Master output volume slider in `[0.0, 1.0]`.
  final double master;

  /// Engine layer bus volume slider in `[0.0, 1.0]`.
  final double engine;

  /// Sound-effects bus volume slider in `[0.0, 1.0]`.
  final double sfx;

  /// Adaptive music bus volume slider in `[0.0, 1.0]`.
  final double music;

  /// Trackside crowd bus volume slider in `[0.0, 1.0]`.
  final double crowd;

  /// Global mute toggle that silences every effective gain without losing levels.
  final bool muted;

  /// Effective master gain after clamping and mute gating.
  double get effectiveMaster => muted ? 0.0 : _clamp01(master);

  /// Effective engine gain (`effectiveMaster * engine`).
  double get effectiveEngine => effectiveMaster * _clamp01(engine);

  /// Effective SFX gain (`effectiveMaster * sfx`).
  double get effectiveSfx => effectiveMaster * _clamp01(sfx);

  /// Effective music gain (`effectiveMaster * music`).
  double get effectiveMusic => effectiveMaster * _clamp01(music);

  /// Effective crowd gain (`effectiveMaster * crowd`).
  double get effectiveCrowd => effectiveMaster * _clamp01(crowd);

  /// Returns the effective muted-and-clamped gain for [bus].
  double effectiveGainFor(AudioBus bus) {
    return switch (bus) {
      AudioBus.master => effectiveMaster,
      AudioBus.engine => effectiveEngine,
      AudioBus.sfx => effectiveSfx,
      AudioBus.music => effectiveMusic,
      AudioBus.crowd => effectiveCrowd,
    };
  }

  /// Returns a copy with specified sliders updated and clamped to `[0.0, 1.0]`.
  AudioSettings copyWith({
    double? master,
    double? engine,
    double? sfx,
    double? music,
    double? crowd,
    bool? muted,
  }) {
    return AudioSettings(
      master: _clamp01(master ?? this.master),
      engine: _clamp01(engine ?? this.engine),
      sfx: _clamp01(sfx ?? this.sfx),
      music: _clamp01(music ?? this.music),
      crowd: _clamp01(crowd ?? this.crowd),
      muted: muted ?? this.muted,
    );
  }

  /// Serializes settings into a plain JSON-compatible map.
  Map<String, Object> toMap() {
    return <String, Object>{
      'master': _clamp01(master),
      'engine': _clamp01(engine),
      'sfx': _clamp01(sfx),
      'music': _clamp01(music),
      'crowd': _clamp01(crowd),
      'muted': muted,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is AudioSettings &&
        other.master == master &&
        other.engine == engine &&
        other.sfx == sfx &&
        other.music == music &&
        other.crowd == crowd &&
        other.muted == muted;
  }

  @override
  int get hashCode => Object.hash(master, engine, sfx, music, crowd, muted);

  @override
  String toString() {
    return 'AudioSettings('
        'master: $master, '
        'engine: $engine, '
        'sfx: $sfx, '
        'music: $music, '
        'crowd: $crowd, '
        'muted: $muted)';
  }

  static double _clamp01(double value) {
    if (!value.isFinite) {
      return 0.0;
    }
    if (value < 0.0) {
      return 0.0;
    }
    if (value > 1.0) {
      return 1.0;
    }
    return value;
  }

  static double _readUnitDouble(Object? raw, double fallback) {
    if (raw is num) {
      return _clamp01(raw.toDouble());
    }
    return fallback;
  }
}