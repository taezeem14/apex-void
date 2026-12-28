/// Environmental theme presets used by procedural track generation & rendering.
enum BiomeType {
  /// Bright cliffside coastal highway under clear azure skies.
  coastal,

  /// High-altitude alpine pass with warm sunset light and steeper grades.
  mountain,

  /// Midnight cyber-metro circuit bathed in neon reflections.
  neonCity,
}

/// Weather condition controlling atmospheric fog, lighting, and surface grip.
enum WeatherType {
  /// Dry conditions with full traction and crisp visibility.
  clear,

  /// Wet asphalt with reduced tyre friction and overcast sky.
  rain,

  /// Dense atmospheric mist reducing sightlines with mild grip drop.
  fog,
}

/// Immutable color, lighting, and grip palette describing a track biome.
final class BiomePalette {
  /// Creates a biome palette using `0xAARRGGBB` color integers.
  const BiomePalette({
    required this.skyZenithHex,
    required this.skyHorizonHex,
    required this.skyGroundHex,
    required this.asphaltHex,
    required this.kerbAHex,
    required this.kerbBHex,
    required this.barrierHex,
    required this.terrainHex,
    required this.accentHex,
    required this.sunHex,
    required this.sunIntensity,
    required this.fogDensity,
    required this.fogHex,
    required this.baseGrip,
    required this.label,
  });

  /// Zenith sky dome color (`0xAARRGGBB`).
  final int skyZenithHex;

  /// Horizon sky band color (`0xAARRGGBB`).
  final int skyHorizonHex;

  /// Lower sky/ground bounce color (`0xAARRGGBB`).
  final int skyGroundHex;

  /// Primary track asphalt tint (`0xAARRGGBB`).
  final int asphaltHex;

  /// Primary painted apex kerb stripe color (`0xAARRGGBB`).
  final int kerbAHex;

  /// Secondary alternating apex kerb stripe color (`0xAARRGGBB`).
  final int kerbBHex;

  /// Trackside collision barrier color (`0xAARRGGBB`).
  final int barrierHex;

  /// Surrounding ground terrain color (`0xAARRGGBB`).
  final int terrainHex;

  /// Signature biome emissive/UI accent color (`0xAARRGGBB`).
  final int accentHex;

  /// Directional sunlight/moonlight color (`0xAARRGGBB`).
  final int sunHex;

  /// Relative directional light intensity scalar.
  final double sunIntensity;

  /// Exponential distance fog density factor.
  final double fogDensity;

  /// Atmospheric distance fog color (`0xAARRGGBB`).
  final int fogHex;

  /// Baseline dry tarmac grip multiplier for this biome.
  final double baseGrip;

  /// Uppercase human-readable circuit label for menus and HUD.
  final String label;

  /// Sunlit coastal highway preset.
  static const BiomePalette coastal = BiomePalette(
    skyZenithHex: 0xFF1A6FC4,
    skyHorizonHex: 0xFF9BE4F7,
    skyGroundHex: 0xFF2B6777,
    asphaltHex: 0xFF262C34,
    kerbAHex: 0xFFE63946,
    kerbBHex: 0xFFF4F1EA,
    barrierHex: 0xFFDDE3EA,
    terrainHex: 0xFF3E7A50,
    accentHex: 0xFF00E5FF,
    sunHex: 0xFFFFF1C9,
    sunIntensity: 1.35,
    fogDensity: 0.0011,
    fogHex: 0xFF9FDDF0,
    baseGrip: 1.0,
    label: 'COASTAL CIRCUIT',
  );

  /// Sunset alpine mountain pass preset.
  static const BiomePalette mountain = BiomePalette(
    skyZenithHex: 0xFF243B6B,
    skyHorizonHex: 0xFFF2A679,
    skyGroundHex: 0xFF364147,
    asphaltHex: 0xFF252930,
    kerbAHex: 0xFFF4A261,
    kerbBHex: 0xFFEDF2F4,
    barrierHex: 0xFFBAC4CE,
    terrainHex: 0xFF355245,
    accentHex: 0xFFFFB703,
    sunHex: 0xFFFFD6A5,
    sunIntensity: 1.15,
    fogDensity: 0.0016,
    fogHex: 0xFFD9A78C,
    baseGrip: 0.96,
    label: 'ALPINE PASS',
  );

  /// Midnight neon metropolis preset.
  static const BiomePalette neonCity = BiomePalette(
    skyZenithHex: 0xFF090B1A,
    skyHorizonHex: 0xFF2B1B4E,
    skyGroundHex: 0xFF101524,
    asphaltHex: 0xFF1A1E28,
    kerbAHex: 0xFFFF2E63,
    kerbBHex: 0xFF00E5FF,
    barrierHex: 0xFF2A3242,
    terrainHex: 0xFF171E2E,
    accentHex: 0xFF00F0FF,
    sunHex: 0xFFB8D4FF,
    sunIntensity: 0.72,
    fogDensity: 0.0022,
    fogHex: 0xFF1F163D,
    baseGrip: 0.98,
    label: 'NEON METRO',
  );

  /// Returns a copy of this palette adjusted for [weather].
  BiomePalette withWeather(WeatherType weather) {
    switch (weather) {
      case WeatherType.clear:
        return this;
      case WeatherType.rain:
        return BiomePalette(
          skyZenithHex: _blendHex(skyZenithHex, 0xFF1E293B, 0.55),
          skyHorizonHex: _blendHex(skyHorizonHex, 0xFF475569, 0.55),
          skyGroundHex: _blendHex(skyGroundHex, 0xFF1E293B, 0.45),
          asphaltHex: _blendHex(asphaltHex, 0xFF0F141A, 0.45),
          kerbAHex: kerbAHex,
          kerbBHex: kerbBHex,
          barrierHex: barrierHex,
          terrainHex: _blendHex(terrainHex, 0xFF1F2D27, 0.35),
          accentHex: accentHex,
          sunHex: _blendHex(sunHex, 0xFF94A3B8, 0.5),
          sunIntensity: sunIntensity * 0.62,
          fogDensity: fogDensity * 2.1,
          fogHex: _blendHex(fogHex, 0xFF4B5B6E, 0.55),
          baseGrip: baseGrip * weatherGripMultiplier(weather),
          label: label,
        );
      case WeatherType.fog:
        return BiomePalette(
          skyZenithHex: _blendHex(skyZenithHex, 0xFF94A3B8, 0.55),
          skyHorizonHex: _blendHex(skyHorizonHex, 0xFFCBD5E1, 0.62),
          skyGroundHex: _blendHex(skyGroundHex, 0xFF64748B, 0.45),
          asphaltHex: asphaltHex,
          kerbAHex: kerbAHex,
          kerbBHex: kerbBHex,
          barrierHex: barrierHex,
          terrainHex: _blendHex(terrainHex, 0xFF64748B, 0.30),
          accentHex: accentHex,
          sunHex: _blendHex(sunHex, 0xFFE2E8F0, 0.45),
          sunIntensity: sunIntensity * 0.76,
          fogDensity: fogDensity * 3.8,
          fogHex: _blendHex(fogHex, 0xFFCBD5E1, 0.62),
          baseGrip: baseGrip * weatherGripMultiplier(weather),
          label: label,
        );
    }
  }
}

/// Returns the default [BiomePalette] preset for [biome].
BiomePalette paletteForBiome(BiomeType biome) {
  switch (biome) {
    case BiomeType.coastal:
      return BiomePalette.coastal;
    case BiomeType.mountain:
      return BiomePalette.mountain;
    case BiomeType.neonCity:
      return BiomePalette.neonCity;
  }
}

/// Returns the tyre grip multiplier imposed by [weather].
double weatherGripMultiplier(WeatherType weather) {
  switch (weather) {
    case WeatherType.clear:
      return 1.0;
    case WeatherType.fog:
      return 0.94;
    case WeatherType.rain:
      return 0.72;
  }
}

int _blendHex(int a, int b, double t) {
  final inv = 1.0 - t;
  final r = (((a >> 16) & 0xFF) * inv + ((b >> 16) & 0xFF) * t).round();
  final g = (((a >> 8) & 0xFF) * inv + ((b >> 8) & 0xFF) * t).round();
  final bl = ((a & 0xFF) * inv + (b & 0xFF) * t).round();
  return 0xFF000000 | (r << 16) | (g << 8) | bl;
}