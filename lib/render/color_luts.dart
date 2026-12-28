import 'dart:math' as math;

import 'package:apex_void/world/world.dart';
import 'package:flutter_scene/scene.dart';

/// Color-grading 3D LUT presets built as procedural Adobe `.cube` tables.
enum ColorGradingPreset {
  /// Crisp sunlit coastal daylight with punchy contrast and cool shadows.
  day,

  /// Golden alpine dusk with warm highlights and soft violet-teal shadows.
  sunset,

  /// High-contrast midnight synthwave palette tuned for neon emissives.
  neonNight,

  /// Overcast steel-blue storm look with lifted blacks and muted saturation.
  storm,
}

/// Generates and loads procedural 17x17x17 Adobe `.cube` 3D LUTs for
/// `scene.postProcess.colorGrading.lut`.
abstract final class ColorLutPresets {
  /// Default cube edge length (17x17x17 = 4,913 entries).
  static const int defaultSize = 17;

  /// Returns the matching [ColorGradingPreset] for [biome] and [weather].
  static ColorGradingPreset forBiomeAndWeather(
    BiomeType biome,
    WeatherType weather,
  ) {
    if (weather == WeatherType.rain || weather == WeatherType.fog) {
      return ColorGradingPreset.storm;
    }
    return switch (biome) {
      BiomeType.coastal => ColorGradingPreset.day,
      BiomeType.mountain => ColorGradingPreset.sunset,
      BiomeType.neonCity => ColorGradingPreset.neonNight,
    };
  }

  /// Synthesizes an Adobe `.cube` 3D LUT string for [preset].
  ///
  /// Outputs R-fastest rows (`for b`, `for g`, `for r`) per the Adobe Cube
  /// specification, clamped cleanly to `[0.0, 1.0]`.
  static String buildCubeString(
    ColorGradingPreset preset, {
    int size = defaultSize,
  }) {
    final safeSize = size.clamp(2, 33);
    final inv = 1.0 / (safeSize - 1);
    final buf = StringBuffer()
      ..writeln('TITLE "APEX_VOID_${preset.name.toUpperCase()}"')
      ..writeln('LUT_3D_SIZE $safeSize')
      ..writeln('DOMAIN_MIN 0.0 0.0 0.0')
      ..writeln('DOMAIN_MAX 1.0 1.0 1.0');

    for (var bi = 0; bi < safeSize; bi++) {
      final b = bi * inv;
      for (var gi = 0; gi < safeSize; gi++) {
        final g = gi * inv;
        for (var ri = 0; ri < safeSize; ri++) {
          final r = ri * inv;
          final graded = _gradeRgb(preset, r, g, b);
          buf
            ..write(graded.$1.toStringAsFixed(4))
            ..write(' ')
            ..write(graded.$2.toStringAsFixed(4))
            ..write(' ')
            ..writeln(graded.$3.toStringAsFixed(4));
        }
      }
    }

    return buf.toString();
  }

  /// Parses and uploads the 3D LUT texture for [preset] via
  /// `ColorLut.fromCubeString(...)`.
  static ColorLut load(ColorGradingPreset preset, {int size = defaultSize}) =>
      ColorLut.fromCubeString(buildCubeString(preset, size: size));

  static (double, double, double) _gradeRgb(
    ColorGradingPreset preset,
    double r,
    double g,
    double b,
  ) {
    var rr = r;
    var gg = g;
    var bb = b;

    switch (preset) {
      case ColorGradingPreset.day:
        // Gentle S-curve contrast + crisp sky blues and warm sunlit highlights.
        rr = _sCurve(rr, 0.22);
        gg = _sCurve(gg, 0.20);
        bb = _sCurve(bb, 0.20);
        final lum = _luma(rr, gg, bb);
        final shadowMask = (1.0 - lum).clamp(0.0, 1.0);
        final highMask = lum.clamp(0.0, 1.0);
        rr += highMask * 0.035 - shadowMask * 0.015;
        gg += highMask * 0.015;
        bb += shadowMask * 0.030 - highMask * 0.010;
        (rr, gg, bb) = _saturate(rr, gg, bb, 1.12);

      case ColorGradingPreset.sunset:
        // Golden amber highlights balanced with cool indigo-plum shadows.
        rr = _sCurve(rr, 0.28);
        gg = _sCurve(gg, 0.24);
        bb = _sCurve(bb, 0.22);
        final lum = _luma(rr, gg, bb);
        final shadowMask = (1.0 - lum).clamp(0.0, 1.0);
        final highMask = lum.clamp(0.0, 1.0);
        rr += highMask * 0.085 + shadowMask * 0.015;
        gg += highMask * 0.020 - shadowMask * 0.020;
        bb += shadowMask * 0.075 - highMask * 0.055;
        (rr, gg, bb) = _saturate(rr, gg, bb, 1.18);

      case ColorGradingPreset.neonNight:
        // Deep violet-indigo shadows with cyan/magenta mid-high neon snap.
        rr = _sCurve(rr, 0.36);
        gg = _sCurve(gg, 0.32);
        bb = _sCurve(bb, 0.34);
        final lum = _luma(rr, gg, bb);
        final shadowMask = (1.0 - lum).clamp(0.0, 1.0);
        final midMask = (1.0 - (lum - 0.5).abs() * 2.0).clamp(0.0, 1.0);
        final highMask = lum.clamp(0.0, 1.0);
        rr += shadowMask * 0.028 + highMask * 0.030 - midMask * 0.020;
        gg -= shadowMask * 0.020;
        gg += midMask * 0.028;
        bb += shadowMask * 0.080 + midMask * 0.045;
        (rr, gg, bb) = _saturate(rr, gg, bb, 1.24);

      case ColorGradingPreset.storm:
        // Cool overcast steel-blue look with slightly lifted misty blacks.
        rr = _lift(rr, 0.028);
        gg = _lift(gg, 0.036);
        bb = _lift(bb, 0.052);
        rr = _sCurve(rr, 0.14);
        gg = _sCurve(gg, 0.16);
        bb = _sCurve(bb, 0.16);
        final lum = _luma(rr, gg, bb);
        final midHigh = lum.clamp(0.0, 1.0);
        rr -= midHigh * 0.035;
        gg += midHigh * 0.005;
        bb += midHigh * 0.055;
        (rr, gg, bb) = _saturate(rr, gg, bb, 0.78);
    }

    return (rr.clamp(0.0, 1.0), gg.clamp(0.0, 1.0), bb.clamp(0.0, 1.0));
  }

  static double _luma(double r, double g, double b) =>
      r * 0.2126 + g * 0.7152 + b * 0.0722;

  static double _sCurve(double v, double strength) {
    final c = v.clamp(0.0, 1.0);
    final smooth = c * c * (3.0 - 2.0 * c);
    return c + (smooth - c) * strength;
  }

  static double _lift(double v, double offset) {
    final c = v.clamp(0.0, 1.0);
    return offset + c * (1.0 - offset);
  }

  static (double, double, double) _saturate(
    double r,
    double g,
    double b,
    double factor,
  ) {
    final lum = _luma(r, g, b);
    return (
      lum + (r - lum) * factor,
      lum + (g - lum) * factor,
      lum + (b - lum) * factor,
    );
  }
}

/// Lazy per-scene cache preventing redundant `.cube` parsing on weather swaps.
final class ColorLutCache {
  final Map<ColorGradingPreset, ColorLut> _cache =
      <ColorGradingPreset, ColorLut>{};

  /// Returns the cached [ColorLut] for [preset], synthesizing it on first use.
  ColorLut getOrLoad(ColorGradingPreset preset) {
    final existing = _cache[preset];
    if (existing != null) {
      return existing;
    }
    final created = ColorLutPresets.load(preset);
    _cache[preset] = created;
    return created;
  }

  /// Clears references to cached LUTs when a scene is disposed.
  void clear() => _cache.clear();
}

/// Helper converting an `0xAARRGGBB` integer to a normalized linear-space RGB
/// triple without importing `dart:ui` where not needed.
double srgbByteToLinear(int byte) {
  final s = (byte & 0xFF) / 255.0;
  return s <= 0.04045
      ? s / 12.92
      : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
}