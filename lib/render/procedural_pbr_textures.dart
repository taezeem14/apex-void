import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';

/// Trio of procedural tileable PBR maps (albedo, tangent normal, and ORM).
///
/// Channel packing follows glTF / `flutter_scene` conventions:
/// - [albedo]: sRGB RGBA8888 (`TextureContent.color`)
/// - [normal]: tangent-space normal RGBA8888 (`TextureContent.normal`)
/// - [orm]: linear RGBA8888 (`TextureContent.data`), with R = occlusion,
///   G = roughness, B = metallic, A = 255.
final class PbrTextureSet {
  /// Creates an immutable texture trio.
  const PbrTextureSet({
    required this.albedo,
    required this.normal,
    required this.orm,
  });

  /// Base color (sRGB) texture.
  final Texture2D albedo;

  /// Tangent-space normal map.
  final Texture2D normal;

  /// Packed occlusion (R), roughness (G), and metallic (B) map.
  final Texture2D orm;
}

/// Self-generated, seeded procedural PBR texture library for APEX//VOID.
///
/// Uses compact tileable buffers (`64x64` by default) synthesized in pure Dart
/// via `Texture2D.fromPixels(...)` with zero external image assets so startup
/// remains fast on Android phones.
final class ProceduralPbrTextures {
  const ProceduralPbrTextures._({
    required this.size,
    required this.asphalt,
    required this.wetAsphalt,
    required this.concrete,
    required this.metal,
    required this.rubber,
    required this.carPaint,
  });

  /// Generates all procedural PBR texture sets deterministically from [seed].
  ///
  /// [size] is clamped to `[16, 256]` (recommended: `64` or `128`).
  factory ProceduralPbrTextures.generate({int size = 64, int seed = 2026}) {
    final safeSize = size.clamp(16, 256);
    return ProceduralPbrTextures._(
      size: safeSize,
      asphalt: _buildAsphalt(safeSize, seed ^ 0x13572468),
      wetAsphalt: _buildWetAsphalt(safeSize, seed ^ 0x24681357),
      concrete: _buildConcrete(safeSize, seed ^ 0x35792468),
      metal: _buildMetal(safeSize, seed ^ 0x46801357),
      rubber: _buildRubber(safeSize, seed ^ 0x57913579),
      carPaint: _buildCarPaint(safeSize, seed ^ 0x68024680),
    );
  }

  /// Edge resolution in pixels of each tileable map.
  final int size;

  /// Dry granular racing asphalt.
  final PbrTextureSet asphalt;

  /// Damp asphalt with smooth, low-roughness puddle patches.
  final PbrTextureSet wetAsphalt;

  /// Cast architectural concrete with subtle formwork seams.
  final PbrTextureSet concrete;

  /// Brushed anodized steel/aluminum.
  final PbrTextureSet metal;

  /// Matte vulcanized tyre rubber with fine diagonal sipes.
  final PbrTextureSet rubber;

  /// Neutral metallic flake pattern intended to multiply with body paint color.
  final PbrTextureSet carPaint;

  static PbrTextureSet _buildAsphalt(int size, int seed) {
    final count = size * size;
    final albedoPx = Uint8List(count * 4);
    final ormPx = Uint8List(count * 4);
    final heights = Float32List(count);

    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final idx = y * size + x;
        final macro = _tileableFbm(x, y, size, 4, seed);
        final grain = _hash2D(x, y, size, seed + 17);
        final crackNoise = _tileableFbm(x, y, size, 8, seed + 91);
        final crack = crackNoise < 0.24 ? (0.24 - crackNoise) * 2.5 : 0.0;

        final h = (macro * 0.45 + grain * 0.55 - crack * 0.35).clamp(0.0, 1.0);
        heights[idx] = h;

        final base = 36.0 + macro * 18.0 + (grain - 0.5) * 26.0 - crack * 18.0;
        final o = idx * 4;
        albedoPx[o] = _byte(base);
        albedoPx[o + 1] = _byte(base + 2.0);
        albedoPx[o + 2] = _byte(base + 6.0);
        albedoPx[o + 3] = 255;

        final ao = (224.0 + h * 31.0 - crack * 55.0).clamp(150.0, 255.0);
        final roughness = (205.0 + (1.0 - h) * 38.0 + crack * 14.0).clamp(
          185.0,
          248.0,
        );
        ormPx[o] = _byte(ao);
        ormPx[o + 1] = _byte(roughness);
        ormPx[o + 2] = 0;
        ormPx[o + 3] = 255;
      }
    }

    return _finalizeSet(size, albedoPx, ormPx, heights, normalStrength: 2.2);
  }

  static PbrTextureSet _buildWetAsphalt(int size, int seed) {
    final count = size * size;
    final albedoPx = Uint8List(count * 4);
    final ormPx = Uint8List(count * 4);
    final heights = Float32List(count);

    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final idx = y * size + x;
        final macro = _tileableFbm(x, y, size, 4, seed);
        final puddleMask = _tileableFbm(x, y, size, 2, seed + 203);
        final puddle = _smoothstep(0.46, 0.62, puddleMask);
        final grain = _hash2D(x, y, size, seed + 31);

        final dryH = (macro * 0.45 + grain * 0.55).clamp(0.0, 1.0);
        // Flatten surface normal inside smooth rain puddles.
        heights[idx] = dryH * (1.0 - puddle) + 0.5 * puddle;

        final dryColor = 30.0 + macro * 15.0 + (grain - 0.5) * 20.0;
        final base = dryColor * (1.0 - puddle * 0.42);
        final o = idx * 4;
        albedoPx[o] = _byte(base);
        albedoPx[o + 1] = _byte(base + 3.0 + puddle * 3.0);
        albedoPx[o + 2] = _byte(base + 9.0 + puddle * 8.0);
        albedoPx[o + 3] = 255;

        final ao = 212.0 + heights[idx] * 43.0;
        final dampRough = 108.0 + (1.0 - dryH) * 60.0;
        final puddleRough = 14.0 + (grain - 0.5) * 10.0;
        final roughness = dampRough * (1.0 - puddle) + puddleRough * puddle;
        ormPx[o] = _byte(ao);
        ormPx[o + 1] = _byte(roughness.clamp(10.0, 185.0));
        ormPx[o + 2] = 0;
        ormPx[o + 3] = 255;
      }
    }

    return _finalizeSet(size, albedoPx, ormPx, heights, normalStrength: 2.0);
  }

  static PbrTextureSet _buildConcrete(int size, int seed) {
    final count = size * size;
    final albedoPx = Uint8List(count * 4);
    final ormPx = Uint8List(count * 4);
    final heights = Float32List(count);
    final seamStep = math.max(8, size ~/ 2);

    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final idx = y * size + x;
        final macro = _tileableFbm(x, y, size, 4, seed);
        final pores = _hash2D(x, y, size, seed + 53);
        final seamX = (x % seamStep == 0 || x % seamStep == seamStep - 1);
        final seamY = (y % seamStep == 0);
        final seam = (seamX || seamY) ? 1.0 : 0.0;

        final h = (macro * 0.68 + pores * 0.22 - seam * 0.45).clamp(0.0, 1.0);
        heights[idx] = h;

        final base =
            172.0 + (macro - 0.5) * 34.0 + (pores - 0.5) * 18.0 - seam * 28.0;
        final o = idx * 4;
        albedoPx[o] = _byte(base + 2.0);
        albedoPx[o + 1] = _byte(base + 1.0);
        albedoPx[o + 2] = _byte(base - 2.0);
        albedoPx[o + 3] = 255;

        final ao = 240.0 - seam * 64.0 - (1.0 - macro) * 20.0;
        final roughness = 208.0 + (1.0 - macro) * 28.0 + seam * 18.0;
        ormPx[o] = _byte(ao);
        ormPx[o + 1] = _byte(roughness);
        ormPx[o + 2] = 0;
        ormPx[o + 3] = 255;
      }
    }

    return _finalizeSet(size, albedoPx, ormPx, heights, normalStrength: 1.8);
  }

  static PbrTextureSet _buildMetal(int size, int seed) {
    final count = size * size;
    final albedoPx = Uint8List(count * 4);
    final ormPx = Uint8List(count * 4);
    final heights = Float32List(count);

    for (var y = 0; y < size; y++) {
      final rowStreak = _hash2D(0, y, size, seed + 7);
      for (var x = 0; x < size; x++) {
        final idx = y * size + x;
        final fine = _hash2D(x, y, size, seed + 29);
        final broad = _tileableFbm(x, y, size, 2, seed + 61);
        final brush = rowStreak * 0.65 + fine * 0.20 + broad * 0.15;
        heights[idx] = brush;

        final base = 188.0 + (brush - 0.5) * 44.0;
        final o = idx * 4;
        albedoPx[o] = _byte(base);
        albedoPx[o + 1] = _byte(base + 2.0);
        albedoPx[o + 2] = _byte(base + 8.0);
        albedoPx[o + 3] = 255;

        final roughness = 58.0 + (1.0 - brush) * 46.0;
        final metallic = 224.0 + brush * 22.0;
        ormPx[o] = 248;
        ormPx[o + 1] = _byte(roughness);
        ormPx[o + 2] = _byte(metallic);
        ormPx[o + 3] = 255;
      }
    }

    return _finalizeSet(size, albedoPx, ormPx, heights, normalStrength: 1.1);
  }

  static PbrTextureSet _buildRubber(int size, int seed) {
    final count = size * size;
    final albedoPx = Uint8List(count * 4);
    final ormPx = Uint8List(count * 4);
    final heights = Float32List(count);

    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final idx = y * size + x;
        final grain = _hash2D(x, y, size, seed + 13);
        final u = x / size;
        final v = y / size;
        final treadPhase = ((v * 6.0) + (u * 2.0)).remainder(1.0);
        final groove = treadPhase < 0.16 ? 1.0 : 0.0;
        final centerGroove = (u - 0.5).abs() < 0.045 ? 1.0 : 0.0;
        final cut = math.max(groove, centerGroove);

        final h = (0.72 + grain * 0.22 - cut * 0.58).clamp(0.0, 1.0);
        heights[idx] = h;

        final base = 28.0 + grain * 12.0 - cut * 10.0;
        final o = idx * 4;
        albedoPx[o] = _byte(base);
        albedoPx[o + 1] = _byte(base);
        albedoPx[o + 2] = _byte(base + 3.0);
        albedoPx[o + 3] = 255;

        final ao = 242.0 - cut * 75.0;
        final roughness = 212.0 + (1.0 - grain) * 26.0 + cut * 14.0;
        ormPx[o] = _byte(ao);
        ormPx[o + 1] = _byte(roughness);
        ormPx[o + 2] = 12;
        ormPx[o + 3] = 255;
      }
    }

    return _finalizeSet(size, albedoPx, ormPx, heights, normalStrength: 2.6);
  }

  static PbrTextureSet _buildCarPaint(int size, int seed) {
    final count = size * size;
    final albedoPx = Uint8List(count * 4);
    final ormPx = Uint8List(count * 4);
    final heights = Float32List(count);

    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final idx = y * size + x;
        final flake = _hash2D(x, y, size, seed + 41);
        final glint = flake > 0.86 ? (flake - 0.86) * 5.0 : 0.0;
        final micro = _tileableFbm(x, y, size, 4, seed + 83);

        heights[idx] = 0.5 + (flake - 0.5) * 0.18;

        // Keep albedo bright & neutral so material baseColorFactor tints cleanly.
        final base = 228.0 + glint * 27.0 + (micro - 0.5) * 10.0;
        final o = idx * 4;
        albedoPx[o] = _byte(base);
        albedoPx[o + 1] = _byte(base);
        albedoPx[o + 2] = _byte(base + glint * 6.0);
        albedoPx[o + 3] = 255;

        final roughness = 42.0 + (1.0 - glint) * 24.0 + (micro - 0.5) * 12.0;
        final metallic = 216.0 + glint * 30.0;
        ormPx[o] = 255;
        ormPx[o + 1] = _byte(roughness);
        ormPx[o + 2] = _byte(metallic);
        ormPx[o + 3] = 255;
      }
    }

    return _finalizeSet(size, albedoPx, ormPx, heights, normalStrength: 0.55);
  }

  static PbrTextureSet _finalizeSet(
    int size,
    Uint8List albedoPx,
    Uint8List ormPx,
    Float32List heights, {
    required double normalStrength,
  }) {
    final normalPx = _heightsToNormalRgba(heights, size, normalStrength);
    return PbrTextureSet(
      albedo: Texture2D.fromPixels(albedoPx, size, size),
      normal: Texture2D.fromPixels(
        normalPx,
        size,
        size,
        content: TextureContent.normal,
      ),
      orm: Texture2D.fromPixels(
        ormPx,
        size,
        size,
        content: TextureContent.data,
      ),
    );
  }

  static Uint8List _heightsToNormalRgba(
    Float32List heights,
    int size,
    double strength,
  ) {
    final out = Uint8List(size * size * 4);
    for (var y = 0; y < size; y++) {
      final yUp = (y - 1 + size) % size;
      final yDown = (y + 1) % size;
      for (var x = 0; x < size; x++) {
        final xLeft = (x - 1 + size) % size;
        final xRight = (x + 1) % size;

        final hL = heights[y * size + xLeft];
        final hR = heights[y * size + xRight];
        final hU = heights[yUp * size + x];
        final hD = heights[yDown * size + x];

        final dx = (hL - hR) * strength;
        final dy = (hU - hD) * strength;
        const dz = 1.0;
        final invLen = 1.0 / math.sqrt(dx * dx + dy * dy + dz * dz);

        final o = (y * size + x) * 4;
        out[o] = _byte((dx * invLen * 0.5 + 0.5) * 255.0);
        out[o + 1] = _byte((dy * invLen * 0.5 + 0.5) * 255.0);
        out[o + 2] = _byte((dz * invLen * 0.5 + 0.5) * 255.0);
        out[o + 3] = 255;
      }
    }
    return out;
  }

  static double _tileableFbm(int x, int y, int size, int basePeriod, int seed) {
    var total = 0.0;
    var amp = 0.55;
    var norm = 0.0;
    var period = basePeriod;
    for (var oct = 0; oct < 3; oct++) {
      final fx = (x / size) * period;
      final fy = (y / size) * period;
      final x0 = fx.floor();
      final y0 = fy.floor();
      final tx = fx - x0;
      final ty = fy - y0;
      final sx = tx * tx * (3.0 - 2.0 * tx);
      final sy = ty * ty * (3.0 - 2.0 * ty);

      final v00 = _hash2D(x0, y0, period, seed + oct * 97);
      final v10 = _hash2D(x0 + 1, y0, period, seed + oct * 97);
      final v01 = _hash2D(x0, y0 + 1, period, seed + oct * 97);
      final v11 = _hash2D(x0 + 1, y0 + 1, period, seed + oct * 97);

      final ix0 = v00 + (v10 - v00) * sx;
      final ix1 = v01 + (v11 - v01) * sx;
      total += (ix0 + (ix1 - ix0) * sy) * amp;
      norm += amp;
      amp *= 0.5;
      period *= 2;
    }
    return total / norm;
  }

  static double _hash2D(int x, int y, int period, int seed) {
    final px = ((x % period) + period) % period;
    final py = ((y % period) + period) % period;
    var h = (px * 374761393 + py * 668265263 + seed * 1442695041) & 0xFFFFFFFF;
    h = _mul32(h ^ (h >>> 13), 1274126177);
    h = (h ^ (h >>> 16)) & 0xFFFFFFFF;
    return h / 4294967295.0;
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

  static double _smoothstep(double edge0, double edge1, double x) {
    final t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  static int _byte(double v) => v.round().clamp(0, 255);
}