import '../vehicle/vehicle_input.dart';

/// Separate normalized volume sliders (`0.0..1.0`) for each audio bus.
final class AudioVolumes {
  /// Creates audio bus volumes with all channels clamped to `[0.0, 1.0]`.
  const AudioVolumes({
    double master = 0.85,
    double engine = 0.80,
    double sfx = 0.80,
    double music = 0.65,
    double crowd = 0.55,
  }) : master = master < 0.0 ? 0.0 : (master > 1.0 ? 1.0 : master),
       engine = engine < 0.0 ? 0.0 : (engine > 1.0 ? 1.0 : engine),
       sfx = sfx < 0.0 ? 0.0 : (sfx > 1.0 ? 1.0 : sfx),
       music = music < 0.0 ? 0.0 : (music > 1.0 ? 1.0 : music),
       crowd = crowd < 0.0 ? 0.0 : (crowd > 1.0 ? 1.0 : crowd);

  /// Reconstructs audio bus volumes from a JSON-compatible map.
  factory AudioVolumes.fromJson(Map<String, dynamic> json) {
    double read(String key, double fallback) {
      final raw = json[key];
      return raw is num ? raw.toDouble() : fallback;
    }

    return AudioVolumes(
      master: read('master', 0.85),
      engine: read('engine', 0.80),
      sfx: read('sfx', 0.80),
      music: read('music', 0.65),
      crowd: read('crowd', 0.55),
    );
  }

  /// Master output volume scalar `[0.0, 1.0]`.
  final double master;

  /// Engine synth & exhaust bus volume `[0.0, 1.0]`.
  final double engine;

  /// Collisions, tyre screech, & UI sound-effect bus volume `[0.0, 1.0]`.
  final double sfx;

  /// Background soundtrack bus volume `[0.0, 1.0]`.
  final double music;

  /// Trackside crowd & ambient bus volume `[0.0, 1.0]`.
  final double crowd;

  /// Master-scaled effective engine bus gain.
  double get effectiveEngine => master * engine;

  /// Master-scaled effective sound-effects bus gain.
  double get effectiveSfx => master * sfx;

  /// Master-scaled effective music bus gain.
  double get effectiveMusic => master * music;

  /// Master-scaled effective crowd/ambient bus gain.
  double get effectiveCrowd => master * crowd;

  /// Returns a copy with selectively replaced volume levels.
  AudioVolumes copyWith({
    double? master,
    double? engine,
    double? sfx,
    double? music,
    double? crowd,
  }) {
    return AudioVolumes(
      master: master ?? this.master,
      engine: engine ?? this.engine,
      sfx: sfx ?? this.sfx,
      music: music ?? this.music,
      crowd: crowd ?? this.crowd,
    );
  }

  /// Serializes all five bus volumes to a JSON-compatible map.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'master': master,
    'engine': engine,
    'sfx': sfx,
    'music': music,
    'crowd': crowd,
  };

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AudioVolumes &&
            other.master == master &&
            other.engine == engine &&
            other.sfx == sfx &&
            other.music == music &&
            other.crowd == crowd);
  }

  @override
  int get hashCode => Object.hash(master, engine, sfx, music, crowd);
}

/// Player accessibility, control tuning, gameplay assist, & audio settings.
final class AccessibilitySettings {
  /// Creates settings with all numeric parameters safely clamped.
  const AccessibilitySettings({
    this.colorBlindSafeHud = false,
    this.reducedMotion = false,
    double textScale = 1.0,
    this.hapticsEnabled = true,
    this.controlScheme = ControlScheme.touch,
    double steeringSensitivity = 1.0,
    double tiltSensitivity = 1.0,
    double gamepadDeadzone = 0.12,
    this.catchUpEnabled = true,
    this.audioVolumes = const AudioVolumes(),
  }) : textScale = textScale < minTextScale
           ? minTextScale
           : (textScale > maxTextScale ? maxTextScale : textScale),
       steeringSensitivity = steeringSensitivity < minSensitivity
           ? minSensitivity
           : (steeringSensitivity > maxSensitivity
                 ? maxSensitivity
                 : steeringSensitivity),
       tiltSensitivity = tiltSensitivity < minSensitivity
           ? minSensitivity
           : (tiltSensitivity > maxSensitivity
                 ? maxSensitivity
                 : tiltSensitivity),
       gamepadDeadzone = gamepadDeadzone < minDeadzone
           ? minDeadzone
           : (gamepadDeadzone > maxDeadzone ? maxDeadzone : gamepadDeadzone);

  /// Reconstructs settings from serialized JSON, preserving safe defaults.
  factory AccessibilitySettings.fromJson(Map<String, dynamic> json) {
    bool readBool(String key, bool fallback) {
      final raw = json[key];
      return raw is bool ? raw : fallback;
    }

    double readDouble(String key, double fallback) {
      final raw = json[key];
      return raw is num ? raw.toDouble() : fallback;
    }

    final rawScheme = json['controlScheme'];
    final scheme = _parseControlScheme(rawScheme);

    final rawAudio = json['audioVolumes'];
    final audio = rawAudio is Map<String, dynamic>
        ? AudioVolumes.fromJson(rawAudio)
        : const AudioVolumes();

    return AccessibilitySettings(
      colorBlindSafeHud: readBool('colorBlindSafeHud', false),
      reducedMotion: readBool('reducedMotion', false),
      textScale: readDouble('textScale', 1.0),
      hapticsEnabled: readBool('hapticsEnabled', true),
      controlScheme: scheme,
      steeringSensitivity: readDouble('steeringSensitivity', 1.0),
      tiltSensitivity: readDouble('tiltSensitivity', 1.0),
      gamepadDeadzone: readDouble('gamepadDeadzone', 0.12),
      catchUpEnabled: readBool('catchUpEnabled', true),
      audioVolumes: audio,
    );
  }

  /// Lower bound for [textScale].
  static const double minTextScale = 0.85;

  /// Upper bound for [textScale].
  static const double maxTextScale = 1.35;

  /// Lower bound for steering and tilt sensitivity multipliers.
  static const double minSensitivity = 0.5;

  /// Upper bound for steering and tilt sensitivity multipliers.
  static const double maxSensitivity = 2.0;

  /// Lower bound for [gamepadDeadzone].
  static const double minDeadzone = 0.0;

  /// Upper bound for [gamepadDeadzone].
  static const double maxDeadzone = 0.35;

  /// Enables color-blind-safe HUD accents, patterns, and contrast indicators.
  final bool colorBlindSafeHud;

  /// Reduces camera shake, speed lines, and aggressive screen transitions.
  final bool reducedMotion;

  /// UI text scale multiplier clamped to `[0.85, 1.35]`.
  final double textScale;

  /// Enables tactile vibration/haptic feedback on impacts and shifts.
  final bool hapticsEnabled;

  /// Active player control input scheme.
  final ControlScheme controlScheme;

  /// Steering response multiplier clamped to `[0.5, 2.0]`.
  final double steeringSensitivity;

  /// Accelerometer tilt steering gain clamped to `[0.5, 2.0]`.
  final double tiltSensitivity;

  /// Analog stick radial deadzone clamped to `[0.0, 0.35]`.
  final double gamepadDeadzone;

  /// Enables mild ±8% AI catch-up balancing during races.
  final bool catchUpEnabled;

  /// Per-bus audio volume sliders (`master`, `engine`, `sfx`, `music`, `crowd`).
  final AudioVolumes audioVolumes;

  /// Returns a copy with selectively replaced fields.
  AccessibilitySettings copyWith({
    bool? colorBlindSafeHud,
    bool? reducedMotion,
    double? textScale,
    bool? hapticsEnabled,
    ControlScheme? controlScheme,
    double? steeringSensitivity,
    double? tiltSensitivity,
    double? gamepadDeadzone,
    bool? catchUpEnabled,
    AudioVolumes? audioVolumes,
  }) {
    return AccessibilitySettings(
      colorBlindSafeHud: colorBlindSafeHud ?? this.colorBlindSafeHud,
      reducedMotion: reducedMotion ?? this.reducedMotion,
      textScale: textScale ?? this.textScale,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      controlScheme: controlScheme ?? this.controlScheme,
      steeringSensitivity: steeringSensitivity ?? this.steeringSensitivity,
      tiltSensitivity: tiltSensitivity ?? this.tiltSensitivity,
      gamepadDeadzone: gamepadDeadzone ?? this.gamepadDeadzone,
      catchUpEnabled: catchUpEnabled ?? this.catchUpEnabled,
      audioVolumes: audioVolumes ?? this.audioVolumes,
    );
  }

  /// Serializes these settings to a JSON-compatible map.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'colorBlindSafeHud': colorBlindSafeHud,
    'reducedMotion': reducedMotion,
    'textScale': textScale,
    'hapticsEnabled': hapticsEnabled,
    'controlScheme': controlScheme.name,
    'steeringSensitivity': steeringSensitivity,
    'tiltSensitivity': tiltSensitivity,
    'gamepadDeadzone': gamepadDeadzone,
    'catchUpEnabled': catchUpEnabled,
    'audioVolumes': audioVolumes.toJson(),
  };

  static ControlScheme _parseControlScheme(Object? raw) {
    if (raw is String) {
      for (final value in ControlScheme.values) {
        if (value.name == raw) {
          return value;
        }
      }
    }
    return ControlScheme.touch;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AccessibilitySettings &&
            other.colorBlindSafeHud == colorBlindSafeHud &&
            other.reducedMotion == reducedMotion &&
            other.textScale == textScale &&
            other.hapticsEnabled == hapticsEnabled &&
            other.controlScheme == controlScheme &&
            other.steeringSensitivity == steeringSensitivity &&
            other.tiltSensitivity == tiltSensitivity &&
            other.gamepadDeadzone == gamepadDeadzone &&
            other.catchUpEnabled == catchUpEnabled &&
            other.audioVolumes == audioVolumes);
  }

  @override
  int get hashCode => Object.hash(
    colorBlindSafeHud,
    reducedMotion,
    textScale,
    hapticsEnabled,
    controlScheme,
    steeringSensitivity,
    tiltSensitivity,
    gamepadDeadzone,
    catchUpEnabled,
    audioVolumes,
  );
}