import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import 'spline_track.dart';

/// Spatial chunk covering a contiguous arc of [SplineTrack] samples.
final class TrackChunk {
  /// Creates a track chunk spanning `[startSample, endSample)`.
  const TrackChunk({
    required this.chunkIndex,
    required this.startSample,
    required this.endSample,
    required this.center,
    required this.boundingRadius,
  });

  /// Zero-based chunk index around the closed loop.
  final int chunkIndex;

  /// Inclusive start index into [SplineTrack.samples].
  final int startSample;

  /// Exclusive end index into [SplineTrack.samples].
  final int endSample;

  /// World-space bounding center of the chunk.
  final vm.Vector3 center;

  /// Bounding sphere radius encompassing road width, runoff, and elevation.
  final double boundingRadius;
}

/// Manages active track chunks around the player for zero-alloc streaming.
final class TrackChunkManager {
  /// Partitions [track] into [chunkCount] contiguous chunks around the loop.
  TrackChunkManager(SplineTrack track, {int chunkCount = 12})
    : _chunks = _buildChunks(track, math.max(1, chunkCount)),
      _activeFlags = List<bool>.filled(math.max(1, chunkCount), false) {
    if (_chunks.isNotEmpty) {
      _activeFlags[0] = true;
    }
  }

  final List<TrackChunk> _chunks;
  final List<bool> _activeFlags;
  int _activeChunkIndex = 0;

  /// All partitioned chunks around the closed track loop.
  List<TrackChunk> get chunks => _chunks;

  /// Pre-allocated visibility flags indexed by [TrackChunk.chunkIndex].
  List<bool> get activeFlags => _activeFlags;

  /// Total number of chunks covering the loop.
  int get chunkCount => _chunks.length;

  /// Index of the chunk closest to the player from the last update.
  int get activeChunkIndex => _activeChunkIndex;

  /// Returns whether chunk [chunkIndex] is currently inside the active window.
  bool isChunkActive(int chunkIndex) => _activeFlags[chunkIndex];

  /// Updates pre-allocated active chunk flags around `(playerX, playerZ)`.
  ///
  /// Marks chunks within [windowRadius] wrapped indices of the nearest chunk
  /// center as active using strictly zero heap allocations.
  void updateActiveChunks(
    double playerX,
    double playerZ, {
    int windowRadius = 2,
  }) {
    final count = _chunks.length;
    var bestIdx = 0;
    var bestDistSq = _distSqXZ(_chunks[0].center, playerX, playerZ);

    for (var i = 1; i < count; i++) {
      final dSq = _distSqXZ(_chunks[i].center, playerX, playerZ);
      if (dSq < bestDistSq) {
        bestDistSq = dSq;
        bestIdx = i;
      }
    }

    _activeChunkIndex = bestIdx;
    final radius = windowRadius < 0 ? 0 : windowRadius;

    for (var i = 0; i < count; i++) {
      final diff = (i - bestIdx).abs();
      final wrappedDiff = math.min(diff, count - diff);
      _activeFlags[i] = wrappedDiff <= radius;
    }
  }

  static double _distSqXZ(vm.Vector3 p, double x, double z) {
    final dx = p.x - x;
    final dz = p.z - z;
    return dx * dx + dz * dz;
  }

  static List<TrackChunk> _buildChunks(SplineTrack track, int chunkCount) {
    final samples = track.samples;
    final n = samples.length;
    final safeCount = math.min(chunkCount, n);
    final chunks = List<TrackChunk>.generate(safeCount, (chunkIndex) {
      final start = (chunkIndex * n) ~/ safeCount;
      final end = ((chunkIndex + 1) * n) ~/ safeCount;
      final span = math.max(1, end - start);

      var sumX = 0.0;
      var sumY = 0.0;
      var sumZ = 0.0;
      for (var i = start; i < end; i++) {
        final p = samples[i].position;
        sumX += p.x;
        sumY += p.y;
        sumZ += p.z;
      }

      final center = vm.Vector3(sumX / span, sumY / span, sumZ / span);
      var maxRadius = 0.0;
      for (var i = start; i < end; i++) {
        final sample = samples[i];
        final dist =
            center.distanceTo(sample.position) +
            sample.halfWidth +
            sample.runoffWidth;
        if (dist > maxRadius) {
          maxRadius = dist;
        }
      }

      return TrackChunk(
        chunkIndex: chunkIndex,
        startSample: start,
        endSample: end,
        center: center,
        boundingRadius: maxRadius,
      );
    }, growable: false);

    return chunks;
  }
}