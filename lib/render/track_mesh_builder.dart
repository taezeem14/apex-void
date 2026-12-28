import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:apex_void/render/procedural_pbr_textures.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// Assembled chunked 3D track geometry, start gantry, terrain skirt, and
/// instanced biome scenery produced by [TrackMeshBuilder].
final class TrackMeshBundle {
  /// Creates a built track mesh bundle.
  const TrackMeshBundle({
    required this.root,
    required this.chunkNodes,
    required this.gantryNode,
    required this.terrainNode,
    required this.sceneryNodes,
    required this.roadMaterial,
    required this.minElevation,
  });

  /// Root transform node containing chunks, gantry, terrain, and scenery.
  final Node root;

  /// One node per [TrackChunk] matching [TrackChunkManager.chunkCount].
  final List<Node> chunkNodes;

  /// Overhead start/finish checkered gantry arch anchored at sample `0`.
  final Node gantryNode;

  /// Wide matte terrain base skirt placed safely below the lowest road point.
  final Node terrainNode;

  /// Instanced biome props (`InstancedMeshComponent` with `cullInstances`).
  final List<Node> sceneryNodes;

  /// Shared road asphalt material exposed for live dry/wet weather swaps.
  final PhysicallyBasedMaterial roadMaterial;

  /// Lowest centerline elevation across the closed circuit in meters.
  final double minElevation;

  /// Synchronizes per-chunk node visibility with [chunkManager.activeFlags].
  ///
  /// Performs zero heap allocations.
  void applyChunkVisibility(TrackChunkManager chunkManager) {
    final flags = chunkManager.activeFlags;
    final count = math.min(chunkNodes.length, flags.length);
    for (var i = 0; i < count; i++) {
      chunkNodes[i].visible = flags[i];
    }
  }
}

/// Builds a complete chunked 3D banked Catmull-Rom circuit from a [SplineTrack]
/// using `GeometryBuilder` and deterministic `InstancedMesh` biome scenery.
abstract final class TrackMeshBuilder {
  static const double _roadUvWidthMeters = 6.0;
  static const double _roadUvLengthMeters = 8.0;
  static const double _kerbInnerInset = 0.30;
  static const double _kerbOuterOffset = 1.00;
  static const double _kerbPride = 0.028;
  static const double _runoffOffsetY = -0.015;
  static const double _wallBottomY = -0.45;
  static const double _wallHeight = 1.38;
  static const double _wallThickness = 0.62;
  static const double _railHeight = 0.14;
  static const double _railCenterY = 0.88;
  static const double _railPride = 0.035;

  /// Generates all chunked road ribbons, kerbs, runoff aprons, barriers,
  /// start/finish gantry arch, terrain skirt, and instanced biome scenery.
  ///
  /// When [textures] is `null`, falls back cleanly to untextured PBR materials
  /// (used in GLES-safe mode on Android 9 devices where `Texture2D.fromPixels`
  /// may trigger driver white-screens or slow startup).
  static TrackMeshBundle build({
    required SplineTrack track,
    required TrackChunkManager chunkManager,
    required ProceduralPbrTextures? textures,
    required BiomePalette palette,
    double emissiveScale = 1.0,
  }) {
    final samples = track.samples;
    final n = samples.length;
    final root = Node(name: 'track_root');

    var minX = samples[0].position.x;
    var maxX = minX;
    var minY = samples[0].position.y;
    var minZ = samples[0].position.z;
    var maxZ = minZ;
    for (var i = 1; i < n; i++) {
      final p = samples[i].position;
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.z < minZ) minZ = p.z;
      if (p.z > maxZ) maxZ = p.z;
    }

    final isWet = track.config.weather == WeatherType.rain;
    final roadSet = textures == null
        ? null
        : (isWet ? textures.wetAsphalt : textures.asphalt);
    final roadMaterial = textures == null || roadSet == null
        ? (PhysicallyBasedMaterial()
            ..setBaseColor(
              Color(isWet ? 0xFF1A1E2E : palette.asphaltHex).toRgba(),
            )
            ..metallicFactor = isWet ? 0.12 : 0.0
            ..roughnessFactor = isWet ? 0.34 : 0.88)
        : (PhysicallyBasedMaterial(
              baseColorTexture: roadSet.albedo,
              normalTexture: roadSet.normal,
              metallicRoughnessTexture: roadSet.orm,
              occlusionTexture: roadSet.orm,
            )
            ..setBaseColor(const Color(0xFFFFFFFF).toRgba())
            ..metallicFactor = 1.0
            ..roughnessFactor = 1.0
            ..normalScale = isWet ? 0.9 : 1.15);

    final kerbMaterial = textures == null
        ? (PhysicallyBasedMaterial()
            ..setBaseColor(const Color(0xFFFFFFFF).toRgba())
            ..vertexColorWeight = 1.0
            ..metallicFactor = 0.0
            ..roughnessFactor = 0.80)
        : (PhysicallyBasedMaterial(
              baseColorTexture: textures.concrete.albedo,
              normalTexture: textures.concrete.normal,
              metallicRoughnessTexture: textures.concrete.orm,
              occlusionTexture: textures.concrete.orm,
            )
            ..setBaseColor(const Color(0xFFFFFFFF).toRgba())
            ..vertexColorWeight = 1.0
            ..metallicFactor = 0.0
            ..roughnessFactor = 0.85);

    final runoffMaterial = textures == null
        ? (PhysicallyBasedMaterial()
            ..setBaseColor(
              Color(_tintHex(palette.terrainHex, 0xFF707882, 0.55)).toRgba(),
            )
            ..metallicFactor = 0.0
            ..roughnessFactor = 0.92)
        : (PhysicallyBasedMaterial(
              baseColorTexture: textures.concrete.albedo,
              normalTexture: textures.concrete.normal,
              metallicRoughnessTexture: textures.concrete.orm,
              occlusionTexture: textures.concrete.orm,
            )
            ..setBaseColor(
              Color(_tintHex(palette.terrainHex, 0xFF707882, 0.55)).toRgba(),
            )
            ..metallicFactor = 0.0
            ..roughnessFactor = 0.92);

    final barrierMaterial = textures == null
        ? (PhysicallyBasedMaterial()
            ..setBaseColor(Color(palette.barrierHex).toRgba())
            ..metallicFactor = 0.08
            ..roughnessFactor = 0.80)
        : (PhysicallyBasedMaterial(
              baseColorTexture: textures.concrete.albedo,
              normalTexture: textures.concrete.normal,
              metallicRoughnessTexture: textures.concrete.orm,
              occlusionTexture: textures.concrete.orm,
            )
            ..setBaseColor(Color(palette.barrierHex).toRgba())
            ..metallicFactor = 0.08
            ..roughnessFactor = 0.80);

    final accentColor = Color(palette.accentHex);
    final railMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(accentColor.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.28
      ..emissiveFactor = accentColor.toLinearRgba()
      ..emissiveStrength =
          (track.config.biome == BiomeType.neonCity ? 2.6 : 1.1) *
          emissiveScale;

    final kerbAColor = Color(palette.kerbAHex).toLinearRgba();
    final kerbBColor = Color(palette.kerbBHex).toLinearRgba();

    final chunkNodes = <Node>[];
    for (final chunk in chunkManager.chunks) {
      final chunkNode = _buildChunkNode(
        chunk: chunk,
        track: track,
        roadMaterial: roadMaterial,
        kerbMaterial: kerbMaterial,
        runoffMaterial: runoffMaterial,
        barrierMaterial: barrierMaterial,
        railMaterial: railMaterial,
        kerbAColor: kerbAColor,
        kerbBColor: kerbBColor,
      );
      chunkNodes.add(chunkNode);
      root.add(chunkNode);
    }

    final terrainNode = _buildTerrainSkirt(
      minX: minX,
      maxX: maxX,
      minY: minY,
      minZ: minZ,
      maxZ: maxZ,
      palette: palette,
      textures: textures,
    );
    root.add(terrainNode);

    final gantryNode = _buildStartGantry(
      sample: samples[0],
      palette: palette,
      textures: textures,
      emissiveScale: emissiveScale,
    );
    root.add(gantryNode);

    final sceneryNodes = _buildBiomeScenery(
      track: track,
      palette: palette,
      textures: textures,
      emissiveScale: emissiveScale,
    );
    for (final node in sceneryNodes) {
      root.add(node);
    }

    return TrackMeshBundle(
      root: root,
      chunkNodes: chunkNodes,
      gantryNode: gantryNode,
      terrainNode: terrainNode,
      sceneryNodes: sceneryNodes,
      roadMaterial: roadMaterial,
      minElevation: minY,
    );
  }

  /// Swaps [roadMaterial] textures between dry [ProceduralPbrTextures.asphalt]
  /// and puddle-rich [ProceduralPbrTextures.wetAsphalt] at runtime.
  static void applyRoadWeather(
    PhysicallyBasedMaterial roadMaterial,
    ProceduralPbrTextures? textures,
    WeatherType weather,
  ) {
    final isWet = weather == WeatherType.rain;
    if (textures == null) {
      roadMaterial
        ..setBaseColor(Color(isWet ? 0xFF1A1E2E : 0xFF282C38).toRgba())
        ..metallicFactor = isWet ? 0.12 : 0.0
        ..roughnessFactor = isWet ? 0.34 : 0.88;
      return;
    }
    final set = isWet ? textures.wetAsphalt : textures.asphalt;
    roadMaterial
      ..baseColorTexture = set.albedo
      ..normalTexture = set.normal
      ..metallicRoughnessTexture = set.orm
      ..occlusionTexture = set.orm
      ..normalScale = isWet ? 0.9 : 1.15;
  }

  static Node _buildChunkNode({
    required TrackChunk chunk,
    required SplineTrack track,
    required PhysicallyBasedMaterial roadMaterial,
    required PhysicallyBasedMaterial kerbMaterial,
    required PhysicallyBasedMaterial runoffMaterial,
    required PhysicallyBasedMaterial barrierMaterial,
    required PhysicallyBasedMaterial railMaterial,
    required vm.Vector4 kerbAColor,
    required vm.Vector4 kerbBColor,
  }) {
    final samples = track.samples;
    final n = samples.length;
    final roadBuilder = GeometryBuilder(deduplicate: false);
    final kerbBuilder = GeometryBuilder(deduplicate: false);
    final runoffBuilder = GeometryBuilder(deduplicate: false);
    final barrierBuilder = GeometryBuilder(deduplicate: false);
    final railBuilder = GeometryBuilder(deduplicate: false);

    for (var i = chunk.startSample; i < chunk.endSample; i++) {
      final a = samples[i];
      final b = samples[(i + 1) % n];
      final sB = b.arcLength < a.arcLength
          ? b.arcLength + track.totalLength
          : b.arcLength;

      final vA = a.arcLength / _roadUvLengthMeters;
      final vB = sB / _roadUvLengthMeters;

      // 1. Main banked road asphalt ribbon.
      final roadHalfA = a.halfWidth;
      final roadHalfB = b.halfWidth;
      final uRoadA = roadHalfA / _roadUvWidthMeters;
      final uRoadB = roadHalfB / _roadUvWidthMeters;
      _emitQuad(
        roadBuilder,
        p0: _offsetSample(a, -roadHalfA, 0.0),
        p1: _offsetSample(a, roadHalfA, 0.0),
        p2: _offsetSample(b, roadHalfB, 0.0),
        p3: _offsetSample(b, -roadHalfB, 0.0),
        normal: a.normal,
        uv0: vm.Vector2(-uRoadA, vA),
        uv1: vm.Vector2(uRoadA, vA),
        uv2: vm.Vector2(uRoadB, vB),
        uv3: vm.Vector2(-uRoadB, vB),
      );

      // 2. Alternating proud red/white/accent kerbs on both edges.
      final kerbColor = ((i ~/ 2).isEven) ? kerbAColor : kerbBColor;
      for (final side in const <double>[-1.0, 1.0]) {
        final innerA = side * (a.halfWidth - _kerbInnerInset);
        final outerA = side * (a.halfWidth + _kerbOuterOffset);
        final innerB = side * (b.halfWidth - _kerbInnerInset);
        final outerB = side * (b.halfWidth + _kerbOuterOffset);

        final pInA = _offsetSample(a, innerA, _kerbPride);
        final pOutA = _offsetSample(a, outerA, _kerbPride);
        final pOutB = _offsetSample(b, outerB, _kerbPride);
        final pInB = _offsetSample(b, innerB, _kerbPride);

        kerbBuilder.color(kerbColor);
        _emitQuad(
          kerbBuilder,
          p0: side < 0 ? pOutA : pInA,
          p1: side < 0 ? pInA : pOutA,
          p2: side < 0 ? pInB : pOutB,
          p3: side < 0 ? pOutB : pInB,
          normal: a.normal,
          uv0: vm.Vector2(0.0, vA),
          uv1: vm.Vector2(1.0, vA),
          uv2: vm.Vector2(1.0, vB),
          uv3: vm.Vector2(0.0, vB),
        );

        // Inner bevel skirt dropping to road surface so kerb reads solidly.
        final baseInA = _offsetSample(a, innerA, 0.0);
        final baseInB = _offsetSample(b, innerB, 0.0);
        final bevelN = vm.Vector3.copy(a.right)..scale(-side);
        _emitQuad(
          kerbBuilder,
          p0: side < 0 ? pInA : baseInA,
          p1: side < 0 ? baseInA : pInA,
          p2: side < 0 ? baseInB : pInB,
          p3: side < 0 ? pInB : baseInB,
          normal: bevelN,
          uv0: vm.Vector2(0.0, vA),
          uv1: vm.Vector2(0.2, vA),
          uv2: vm.Vector2(0.2, vB),
          uv3: vm.Vector2(0.0, vB),
        );
      }

      // 3. Runoff aprons beyond kerbs out to the containment barrier.
      for (final side in const <double>[-1.0, 1.0]) {
        final inA = side * (a.halfWidth + _kerbOuterOffset - 0.15);
        final outA = side * (a.halfWidth + a.runoffWidth + _wallThickness);
        final inB = side * (b.halfWidth + _kerbOuterOffset - 0.15);
        final outB = side * (b.halfWidth + b.runoffWidth + _wallThickness);

        _emitQuad(
          runoffBuilder,
          p0: _offsetSample(a, side < 0 ? outA : inA, _runoffOffsetY),
          p1: _offsetSample(a, side < 0 ? inA : outA, _runoffOffsetY),
          p2: _offsetSample(b, side < 0 ? inB : outB, _runoffOffsetY),
          p3: _offsetSample(b, side < 0 ? outB : inB, _runoffOffsetY),
          normal: a.normal,
          uv0: vm.Vector2(0.0, vA),
          uv1: vm.Vector2(1.0, vA),
          uv2: vm.Vector2(1.0, vB),
          uv3: vm.Vector2(0.0, vB),
        );
      }

      // 4. Outer concrete/energy barrier walls + emissive guide rail strips.
      for (final side in const <double>[-1.0, 1.0]) {
        final inLatA = side * (a.halfWidth + a.runoffWidth);
        final outLatA = side * (a.halfWidth + a.runoffWidth + _wallThickness);
        final inLatB = side * (b.halfWidth + b.runoffWidth);
        final outLatB = side * (b.halfWidth + b.runoffWidth + _wallThickness);

        final inBotA = _offsetSample(a, inLatA, _wallBottomY);
        final inTopA = _offsetSample(a, inLatA, _wallHeight);
        final inTopB = _offsetSample(b, inLatB, _wallHeight);
        final inBotB = _offsetSample(b, inLatB, _wallBottomY);

        final outBotA = _offsetSample(a, outLatA, _wallBottomY);
        final outTopA = _offsetSample(a, outLatA, _wallHeight);
        final outTopB = _offsetSample(b, outLatB, _wallHeight);
        final outBotB = _offsetSample(b, outLatB, _wallBottomY);

        final innerNormal = vm.Vector3.copy(a.right)..scale(-side);
        final outerNormal = vm.Vector3.copy(a.right)..scale(side);

        // Inner barrier face facing track centerline.
        _emitQuad(
          barrierBuilder,
          p0: side < 0 ? inBotA : inTopA,
          p1: side < 0 ? inTopA : inBotA,
          p2: side < 0 ? inTopB : inBotB,
          p3: side < 0 ? inBotB : inTopB,
          normal: innerNormal,
          uv0: vm.Vector2(0.0, vA),
          uv1: vm.Vector2(0.6, vA),
          uv2: vm.Vector2(0.6, vB),
          uv3: vm.Vector2(0.0, vB),
        );

        // Barrier top cap.
        _emitQuad(
          barrierBuilder,
          p0: side < 0 ? outTopA : inTopA,
          p1: side < 0 ? inTopA : outTopA,
          p2: side < 0 ? inTopB : outTopB,
          p3: side < 0 ? outTopB : inTopB,
          normal: a.normal,
          uv0: vm.Vector2(0.0, vA),
          uv1: vm.Vector2(0.3, vA),
          uv2: vm.Vector2(0.3, vB),
          uv3: vm.Vector2(0.0, vB),
        );

        // Outer barrier face.
        _emitQuad(
          barrierBuilder,
          p0: side < 0 ? outTopA : outBotA,
          p1: side < 0 ? outBotA : outTopA,
          p2: side < 0 ? outBotB : outTopB,
          p3: side < 0 ? outTopB : outBotB,
          normal: outerNormal,
          uv0: vm.Vector2(0.0, vA),
          uv1: vm.Vector2(0.6, vA),
          uv2: vm.Vector2(0.6, vB),
          uv3: vm.Vector2(0.0, vB),
        );

        // Proud inner emissive energy strip for corner readability.
        final railLatA = inLatA - side * _railPride;
        final railLatB = inLatB - side * _railPride;
        const halfH = _railHeight * 0.5;
        final rBotA = _offsetSample(a, railLatA, _railCenterY - halfH);
        final rTopA = _offsetSample(a, railLatA, _railCenterY + halfH);
        final rTopB = _offsetSample(b, railLatB, _railCenterY + halfH);
        final rBotB = _offsetSample(b, railLatB, _railCenterY - halfH);
        _emitQuad(
          railBuilder,
          p0: side < 0 ? rBotA : rTopA,
          p1: side < 0 ? rTopA : rBotA,
          p2: side < 0 ? rTopB : rBotB,
          p3: side < 0 ? rBotB : rTopB,
          normal: innerNormal,
          uv0: vm.Vector2(0.0, vA),
          uv1: vm.Vector2(1.0, vA),
          uv2: vm.Vector2(1.0, vB),
          uv3: vm.Vector2(0.0, vB),
        );
      }
    }

    final chunkNode = Node(name: 'track_chunk_${chunk.chunkIndex}')
      ..add(
        Node(
          name: 'chunk_${chunk.chunkIndex}_road',
          mesh: Mesh(roadBuilder.build(), roadMaterial),
        ),
      )
      ..add(
        Node(
          name: 'chunk_${chunk.chunkIndex}_kerb',
          mesh: Mesh(kerbBuilder.build(), kerbMaterial),
        ),
      )
      ..add(
        Node(
          name: 'chunk_${chunk.chunkIndex}_runoff',
          mesh: Mesh(runoffBuilder.build(), runoffMaterial),
        ),
      )
      ..add(
        Node(
          name: 'chunk_${chunk.chunkIndex}_barrier',
          mesh: Mesh(barrierBuilder.build(), barrierMaterial),
        ),
      )
      ..add(
        Node(
          name: 'chunk_${chunk.chunkIndex}_rail',
          mesh: Mesh(railBuilder.build(), railMaterial),
        ),
      );
    return chunkNode;
  }

  static Node _buildTerrainSkirt({
    required double minX,
    required double maxX,
    required double minY,
    required double minZ,
    required double maxZ,
    required BiomePalette palette,
    required ProceduralPbrTextures? textures,
  }) {
    final cx = (minX + maxX) * 0.5;
    final cz = (minZ + maxZ) * 0.5;
    final spanX = math.max(900.0, (maxX - minX) + 520.0);
    final spanZ = math.max(900.0, (maxZ - minZ) + 520.0);
    final terrainMat = textures == null
        ? (PhysicallyBasedMaterial()
            ..setBaseColor(Color(palette.terrainHex).toRgba())
            ..metallicFactor = 0.0
            ..roughnessFactor = 0.96)
        : (PhysicallyBasedMaterial(
              baseColorTexture: textures.concrete.albedo,
              normalTexture: textures.concrete.normal,
              metallicRoughnessTexture: textures.concrete.orm,
            )
            ..setBaseColor(Color(palette.terrainHex).toRgba())
            ..metallicFactor = 0.0
            ..roughnessFactor = 0.96);

    return Node(
      name: 'track_terrain_skirt',
      mesh: Mesh(PlaneGeometry(width: spanX, depth: spanZ), terrainMat),
    )..position = vm.Vector3(cx, minY - 6.5, cz);
  }

  static Node _buildStartGantry({
    required TrackSample sample,
    required BiomePalette palette,
    required ProceduralPbrTextures? textures,
    required double emissiveScale,
  }) {
    final gantryRoot = Node(name: 'track_start_gantry')
      ..position = sample.position.clone()
      ..rotation = _basisToQuaternion(
        sample.right,
        sample.normal,
        -sample.tangent,
      );

    final spanHalf = sample.halfWidth + sample.runoffWidth + 0.6;
    const pillarHeight = 8.4;

    final metalMat = textures == null
        ? (PhysicallyBasedMaterial()
            ..setBaseColor(const Color(0xFF282E3A).toRgba())
            ..metallicFactor = 0.65
            ..roughnessFactor = 0.42)
        : (PhysicallyBasedMaterial(
              baseColorTexture: textures.metal.albedo,
              normalTexture: textures.metal.normal,
              metallicRoughnessTexture: textures.metal.orm,
            )
            ..setBaseColor(const Color(0xFF282E3A).toRgba())
            ..metallicFactor = 0.78
            ..roughnessFactor = 0.36);

    final accentColor = Color(palette.accentHex);
    final glowMat = PhysicallyBasedMaterial()
      ..setBaseColor(accentColor.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.22
      ..emissiveFactor = accentColor.toLinearRgba()
      ..emissiveStrength = 3.0 * emissiveScale;

    final pillarMesh = Mesh(
      CuboidGeometry(vm.Vector3(0.95, pillarHeight, 1.15)),
      metalMat,
    );
    gantryRoot
      ..add(
        Node(name: 'gantry_pillar_left', mesh: pillarMesh)
          ..position = vm.Vector3(-spanHalf, pillarHeight * 0.5 - 0.4, 0.0),
      )
      ..add(
        Node(name: 'gantry_pillar_right', mesh: pillarMesh)
          ..position = vm.Vector3(spanHalf, pillarHeight * 0.5 - 0.4, 0.0),
      )
      ..add(
        Node(
          name: 'gantry_beam',
          mesh: Mesh(
            CuboidGeometry(vm.Vector3(spanHalf * 2.0 + 1.2, 1.35, 1.4)),
            metalMat,
          ),
        )..position = vm.Vector3(0.0, pillarHeight - 0.7, 0.0),
      )
      ..add(
        Node(
          name: 'gantry_glow_lower',
          mesh: Mesh(
            CuboidGeometry(vm.Vector3(spanHalf * 1.9, 0.16, 1.46)),
            glowMat,
          ),
        )..position = vm.Vector3(0.0, pillarHeight - 1.3, 0.0),
      )
      ..add(
        Node(
          name: 'gantry_glow_upper',
          mesh: Mesh(
            CuboidGeometry(vm.Vector3(spanHalf * 1.9, 0.16, 1.46)),
            glowMat,
          ),
        )..position = vm.Vector3(0.0, pillarHeight - 0.08, 0.0),
      );

    // Checkered start/finish line proud on the road surface + overhead banner.
    final checkerMat = PhysicallyBasedMaterial()
      ..setBaseColor(const Color(0xFFFFFFFF).toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.65;
    final checkers = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3(1.0, 0.02, 1.0)),
      material: checkerMat,
      cullInstances: true,
    );
    final whiteLin = const Color(0xFFF4F6FA).toLinearRgba();
    final darkLin = const Color(0xFF101319).toLinearRgba();
    final qId = vm.Quaternion.identity();
    final mat = vm.Matrix4.identity();
    final cols = (sample.halfWidth * 2.0).floor().clamp(8, 24);
    final tileW = (sample.halfWidth * 2.0) / cols;

    for (var row = 0; row < 2; row++) {
      for (var col = 0; col < cols; col++) {
        final x = (-cols * 0.5 + col + 0.5) * tileW;
        final z = (row - 0.5) * tileW;
        final isWhite = (row + col).isEven;
        mat.setFromTranslationRotationScale(
          vm.Vector3(x, 0.015, z),
          qId,
          vm.Vector3(tileW, 1.0, tileW),
        );
        checkers.addInstance(mat, color: isWhite ? whiteLin : darkLin);

        // Overhead checkered strip along the front/back gantry face.
        mat.setFromTranslationRotationScale(
          vm.Vector3(x, pillarHeight - 0.7 + (row - 0.5) * 0.45, 0.72),
          qId,
          vm.Vector3(tileW, 22.0, 0.08),
        );
        checkers.addInstance(mat, color: isWhite ? whiteLin : darkLin);
      }
    }

    gantryRoot.add(
      Node(name: 'gantry_checkers')
        ..addComponent(InstancedMeshComponent(checkers)),
    );

    return gantryRoot;
  }

  static List<Node> _buildBiomeScenery({
    required SplineTrack track,
    required BiomePalette palette,
    required ProceduralPbrTextures? textures,
    required double emissiveScale,
  }) {
    final rng = SeededRandom(track.config.seed ^ 0x5A3C9E17);
    return switch (track.config.biome) {
      BiomeType.coastal => _buildCoastalScenery(
        track,
        palette,
        textures,
        rng,
        emissiveScale,
      ),
      BiomeType.mountain => _buildMountainScenery(
        track,
        palette,
        textures,
        rng,
        emissiveScale,
      ),
      BiomeType.neonCity => _buildNeonCityScenery(
        track,
        palette,
        textures,
        rng,
        emissiveScale,
      ),
    };
  }

  static List<Node> _buildCoastalScenery(
    SplineTrack track,
    BiomePalette palette,
    ProceduralPbrTextures? textures,
    SeededRandom rng,
    double emissiveScale,
  ) {
    final trunkMat = PhysicallyBasedMaterial()
      ..setBaseColor(const Color(0xFF6B4F35).toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.90;
    final frondMat = PhysicallyBasedMaterial()
      ..setBaseColor(const Color(0xFF2D8A4E).toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.74;
    final rockMat = textures == null
        ? (PhysicallyBasedMaterial()
            ..setBaseColor(const Color(0xFF7D858E).toRgba())
            ..metallicFactor = 0.0
            ..roughnessFactor = 0.92)
        : (PhysicallyBasedMaterial(
              baseColorTexture: textures.concrete.albedo,
              normalTexture: textures.concrete.normal,
              metallicRoughnessTexture: textures.concrete.orm,
            )
            ..setBaseColor(const Color(0xFF7D858E).toRgba())
            ..metallicFactor = 0.0
            ..roughnessFactor = 0.92);
    final poleMat = textures == null
        ? (PhysicallyBasedMaterial()
            ..setBaseColor(const Color(0xFFCBD5E1).toRgba())
            ..metallicFactor = 0.72
            ..roughnessFactor = 0.38)
        : (PhysicallyBasedMaterial(
              baseColorTexture: textures.metal.albedo,
              metallicRoughnessTexture: textures.metal.orm,
            )
            ..setBaseColor(const Color(0xFFCBD5E1).toRgba())
            ..metallicFactor = 0.75
            ..roughnessFactor = 0.35);
    final lampMat = PhysicallyBasedMaterial()
      ..setBaseColor(const Color(0xFFFFF4D6).toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.2
      ..emissiveFactor = Color(palette.sunHex).toLinearRgba()
      ..emissiveStrength = 2.6 * emissiveScale;
    final crowdMat = PhysicallyBasedMaterial()
      ..setBaseColor(const Color(0xFFFFFFFF).toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.72;

    final trunks = InstancedMesh(
      geometry: CylinderGeometry(
        bottomRadius: 0.34,
        topRadius: 0.16,
        height: 8.5,
        radialSegments: 7,
      ),
      material: trunkMat,
      cullInstances: true,
    );
    final fronds = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3(3.4, 0.16, 0.78)),
      material: frondMat,
      cullInstances: true,
    );
    final rocks = InstancedMesh(
      geometry: SphereGeometry(radius: 1.6, segments: 8, rings: 6),
      material: rockMat,
      cullInstances: true,
    );
    final poles = InstancedMesh(
      geometry: CylinderGeometry(
        bottomRadius: 0.16,
        topRadius: 0.10,
        height: 9.2,
        radialSegments: 6,
      ),
      material: poleMat,
      cullInstances: true,
    );
    final lamps = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3(1.1, 0.24, 0.45)),
      material: lampMat,
      cullInstances: true,
    );
    final crowds = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3(5.6, 2.2, 0.5)),
      material: crowdMat,
      cullInstances: true,
    );

    final mat = vm.Matrix4.identity();
    final axisY = vm.Vector3(0.0, 1.0, 0.0);
    final axisZ = vm.Vector3(0.0, 0.0, 1.0);
    final samples = track.samples;
    final n = samples.length;
    final crowdPalette = <vm.Vector4>[
      const Color(0xFFE63946).toLinearRgba(),
      const Color(0xFF00B4D8).toLinearRgba(),
      const Color(0xFFF4F1EA).toLinearRgba(),
      const Color(0xFFFFB703).toLinearRgba(),
    ];

    for (var i = 0; i < n; i += 4) {
      final s = samples[i];
      for (final side in const <double>[-1.0, 1.0]) {
        final clearBase = s.halfWidth + s.runoffWidth + 2.5;
        final lat = side * (clearBase + rng.nextRange(2.5, 19.0));
        final px = s.position.x + s.right.x * lat;
        final pz = s.position.z + s.right.z * lat;
        if (!_isClearOfTrack(
          track,
          px,
          pz,
          s.halfWidth + s.runoffWidth + 1.8,
        )) {
          continue;
        }
        final py = s.position.y - 0.8;
        final scale = rng.nextRange(0.85, 1.45);
        final yaw = rng.nextRange(0.0, math.pi * 2.0);
        final lean = rng.nextRange(-0.14, 0.14);
        final trunkQ = _mulAxisAngleYThenZ(axisY, yaw, axisZ, lean);

        mat.setFromTranslationRotationScale(
          vm.Vector3(px, py + 4.0 * scale, pz),
          trunkQ,
          vm.Vector3.all(scale),
        );
        trunks.addInstance(mat);

        // Five radiating palm fronds per crown.
        final crownX = px - math.sin(lean) * 3.8 * scale * math.cos(yaw);
        final crownZ = pz + math.sin(lean) * 3.8 * scale * math.sin(yaw);
        final crownY = py + 8.1 * scale;
        for (var f = 0; f < 5; f++) {
          final fYaw = yaw + f * (math.pi * 2.0 / 5.0);
          final fQ = _mulAxisAngleYThenZ(axisY, fYaw, axisZ, -0.34);
          mat.setFromTranslationRotationScale(
            vm.Vector3(
              crownX + math.cos(fYaw) * 1.45 * scale,
              crownY - 0.35 * scale,
              crownZ - math.sin(fYaw) * 1.45 * scale,
            ),
            fQ,
            vm.Vector3.all(scale),
          );
          fronds.addInstance(mat);
        }

        if (rng.nextDouble() > 0.55) {
          final rockLat = side * (clearBase + rng.nextRange(1.2, 8.0));
          final rx = s.position.x + s.right.x * rockLat;
          final rz = s.position.z + s.right.z * rockLat;
          if (_isClearOfTrack(
            track,
            rx,
            rz,
            s.halfWidth + s.runoffWidth + 1.0,
          )) {
            mat.setFromTranslationRotationScale(
              vm.Vector3(rx, py + 0.3, rz),
              vm.Quaternion.axisAngle(axisY, rng.nextRange(0.0, math.pi)),
              vm.Vector3(
                rng.nextRange(0.9, 2.2),
                rng.nextRange(0.55, 1.3),
                rng.nextRange(0.9, 2.0),
              ),
            );
            rocks.addInstance(mat);
          }
        }
      }

      // Coastal lamp posts every 12 samples.
      if (i % 12 == 0) {
        final side = ((i ~/ 12).isEven) ? 1.0 : -1.0;
        final lat = side * (s.halfWidth + s.runoffWidth + 1.4);
        final px = s.position.x + s.right.x * lat;
        final pz = s.position.z + s.right.z * lat;
        final py = s.position.y - 0.2;
        final yaw = track.headingAtIndex(i);
        final q = vm.Quaternion.axisAngle(axisY, yaw);
        mat.setFromTranslationRotationScale(
          vm.Vector3(px, py + 4.5, pz),
          q,
          vm.Vector3.all(1.0),
        );
        poles.addInstance(mat);

        mat.setFromTranslationRotationScale(
          vm.Vector3(
            px - s.right.x * side * 0.65,
            py + 9.0,
            pz - s.right.z * side * 0.65,
          ),
          q,
          vm.Vector3.all(1.0),
        );
        lamps.addInstance(mat);
      }

      // Grandstand crowd cards around start/finish sector.
      if ((i < 24 || i > n - 24) && i % 4 == 0) {
        for (final side in const <double>[-1.0, 1.0]) {
          final lat = side * (s.halfWidth + s.runoffWidth + 4.2);
          final px = s.position.x + s.right.x * lat;
          final pz = s.position.z + s.right.z * lat;
          final yaw = track.headingAtIndex(i) + math.pi * 0.5;
          mat.setFromTranslationRotationScale(
            vm.Vector3(px, s.position.y + 1.1, pz),
            vm.Quaternion.axisAngle(axisY, yaw),
            vm.Vector3.all(1.0),
          );
          crowds.addInstance(
            mat,
            color: crowdPalette[rng.nextInt(crowdPalette.length)],
          );
        }
      }
    }

    return <Node>[
      Node(name: 'scenery_coastal_trunks')
        ..addComponent(InstancedMeshComponent(trunks)),
      Node(name: 'scenery_coastal_fronds')
        ..addComponent(InstancedMeshComponent(fronds)),
      Node(name: 'scenery_coastal_rocks')
        ..addComponent(InstancedMeshComponent(rocks)),
      Node(name: 'scenery_coastal_poles')
        ..addComponent(InstancedMeshComponent(poles)),
      Node(name: 'scenery_coastal_lamps')
        ..addComponent(InstancedMeshComponent(lamps)),
      Node(name: 'scenery_coastal_crowds')
        ..addComponent(InstancedMeshComponent(crowds)),
    ];
  }

  static List<Node> _buildMountainScenery(
    SplineTrack track,
    BiomePalette palette,
    ProceduralPbrTextures? textures,
    SeededRandom rng,
    double emissiveScale,
  ) {
    final trunkMat = PhysicallyBasedMaterial()
      ..setBaseColor(const Color(0xFF4E3629).toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.92;
    final pineMat = PhysicallyBasedMaterial()
      ..setBaseColor(const Color(0xFF214E3A).toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.84;
    final boulderMat = textures == null
        ? (PhysicallyBasedMaterial()
            ..setBaseColor(const Color(0xFF6B727E).toRgba())
            ..metallicFactor = 0.0
            ..roughnessFactor = 0.95)
        : (PhysicallyBasedMaterial(
              baseColorTexture: textures.concrete.albedo,
              normalTexture: textures.concrete.normal,
              metallicRoughnessTexture: textures.concrete.orm,
            )
            ..setBaseColor(const Color(0xFF6B727E).toRgba())
            ..metallicFactor = 0.0
            ..roughnessFactor = 0.95);
    final markerMat = PhysicallyBasedMaterial()
      ..setBaseColor(Color(palette.accentHex).toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.35
      ..emissiveFactor = Color(palette.accentHex).toLinearRgba()
      ..emissiveStrength = 1.4 * emissiveScale;
    final snowBarrierMat = PhysicallyBasedMaterial()
      ..setBaseColor(const Color(0xFFCBD5E1).toRgba())
      ..metallicFactor = 0.25
      ..roughnessFactor = 0.65;

    final trunks = InstancedMesh(
      geometry: CylinderGeometry(
        bottomRadius: 0.28,
        topRadius: 0.20,
        height: 2.6,
        radialSegments: 6,
      ),
      material: trunkMat,
      cullInstances: true,
    );
    final pines = InstancedMesh(
      geometry: CylinderGeometry(
        bottomRadius: 2.2,
        topRadius: 0.0,
        height: 6.2,
        radialSegments: 7,
      ),
      material: pineMat,
      cullInstances: true,
    );
    final boulders = InstancedMesh(
      geometry: SphereGeometry(radius: 1.9, segments: 8, rings: 6),
      material: boulderMat,
      cullInstances: true,
    );
    final markers = InstancedMesh(
      geometry: CylinderGeometry(
        bottomRadius: 0.08,
        topRadius: 0.08,
        height: 2.4,
        radialSegments: 6,
      ),
      material: markerMat,
      cullInstances: true,
    );
    final snowBarriers = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3(0.28, 1.15, 4.2)),
      material: snowBarrierMat,
      cullInstances: true,
    );

    final mat = vm.Matrix4.identity();
    final axisY = vm.Vector3(0.0, 1.0, 0.0);
    final qId = vm.Quaternion.identity();
    final samples = track.samples;
    final n = samples.length;

    for (var i = 0; i < n; i += 3) {
      final s = samples[i];
      for (final side in const <double>[-1.0, 1.0]) {
        final clearBase = s.halfWidth + s.runoffWidth + 2.8;
        final lat = side * (clearBase + rng.nextRange(2.0, 22.0));
        final px = s.position.x + s.right.x * lat;
        final pz = s.position.z + s.right.z * lat;
        if (!_isClearOfTrack(
          track,
          px,
          pz,
          s.halfWidth + s.runoffWidth + 1.8,
        )) {
          continue;
        }
        final py = s.position.y - 0.8;
        final scale = rng.nextRange(0.78, 1.65);

        mat.setFromTranslationRotationScale(
          vm.Vector3(px, py + 1.2 * scale, pz),
          qId,
          vm.Vector3.all(scale),
        );
        trunks.addInstance(mat);

        // Two stacked pine cones for fuller alpine silhouette.
        mat.setFromTranslationRotationScale(
          vm.Vector3(px, py + 4.4 * scale, pz),
          qId,
          vm.Vector3.all(scale),
        );
        pines.addInstance(mat);

        mat.setFromTranslationRotationScale(
          vm.Vector3(px, py + 6.9 * scale, pz),
          qId,
          vm.Vector3(scale * 0.72, scale * 0.82, scale * 0.72),
        );
        pines.addInstance(mat);

        if (rng.nextDouble() > 0.62) {
          final bx = px + rng.nextRange(-3.0, 3.0);
          final bz = pz + rng.nextRange(-3.0, 3.0);
          if (_isClearOfTrack(
            track,
            bx,
            bz,
            s.halfWidth + s.runoffWidth + 1.2,
          )) {
            mat.setFromTranslationRotationScale(
              vm.Vector3(bx, py + 0.5, bz),
              vm.Quaternion.axisAngle(axisY, rng.nextRange(0.0, math.pi)),
              vm.Vector3(
                rng.nextRange(0.8, 2.3),
                rng.nextRange(0.6, 1.6),
                rng.nextRange(0.8, 2.1),
              ),
            );
            boulders.addInstance(mat);
          }
        }
      }

      // Tall orange/amber snow markers lining both shoulders every 6 samples.
      if (i % 6 == 0) {
        for (final side in const <double>[-1.0, 1.0]) {
          final lat = side * (s.halfWidth + s.runoffWidth + 0.9);
          final px = s.position.x + s.right.x * lat;
          final pz = s.position.z + s.right.z * lat;
          mat.setFromTranslationRotationScale(
            vm.Vector3(px, s.position.y + 1.2, pz),
            qId,
            vm.Vector3.all(1.0),
          );
          markers.addInstance(mat);
        }
      }

      // Extra snow barriers outside tight mountain corners.
      if (s.curvature.abs() > 0.012 && i % 6 == 0) {
        final outside = s.curvature > 0.0 ? -1.0 : 1.0;
        final lat = outside * (s.halfWidth + s.runoffWidth + 1.6);
        final px = s.position.x + s.right.x * lat;
        final pz = s.position.z + s.right.z * lat;
        final yaw = track.headingAtIndex(i);
        mat.setFromTranslationRotationScale(
          vm.Vector3(px, s.position.y + 0.6, pz),
          vm.Quaternion.axisAngle(axisY, yaw),
          vm.Vector3.all(1.0),
        );
        snowBarriers.addInstance(mat);
      }
    }

    return <Node>[
      Node(name: 'scenery_mountain_trunks')
        ..addComponent(InstancedMeshComponent(trunks)),
      Node(name: 'scenery_mountain_pines')
        ..addComponent(InstancedMeshComponent(pines)),
      Node(name: 'scenery_mountain_boulders')
        ..addComponent(InstancedMeshComponent(boulders)),
      Node(name: 'scenery_mountain_markers')
        ..addComponent(InstancedMeshComponent(markers)),
      Node(name: 'scenery_mountain_barriers')
        ..addComponent(InstancedMeshComponent(snowBarriers)),
    ];
  }

  static List<Node> _buildNeonCityScenery(
    SplineTrack track,
    BiomePalette palette,
    ProceduralPbrTextures? textures,
    SeededRandom rng,
    double emissiveScale,
  ) {
    final towerMat = textures == null
        ? (PhysicallyBasedMaterial()
            ..setBaseColor(const Color(0xFFFFFFFF).toRgba())
            ..metallicFactor = 0.50
            ..roughnessFactor = 0.48)
        : (PhysicallyBasedMaterial(
              baseColorTexture: textures.metal.albedo,
              normalTexture: textures.metal.normal,
              metallicRoughnessTexture: textures.metal.orm,
            )
            ..setBaseColor(const Color(0xFFFFFFFF).toRgba())
            ..metallicFactor = 0.62
            ..roughnessFactor = 0.42);

    final neonCyanMat = PhysicallyBasedMaterial()
      ..setBaseColor(Color(palette.accentHex).toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.20
      ..emissiveFactor = Color(palette.accentHex).toLinearRgba()
      ..emissiveStrength = 3.2 * emissiveScale;

    final neonPinkMat = PhysicallyBasedMaterial()
      ..setBaseColor(const Color(0xFFFF2E63).toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.20
      ..emissiveFactor = const Color(0xFFFF2E63).toLinearRgba()
      ..emissiveStrength = 3.2 * emissiveScale;

    final poleMat = textures == null
        ? (PhysicallyBasedMaterial()
            ..setBaseColor(const Color(0xFF3A4256).toRgba())
            ..metallicFactor = 0.72
            ..roughnessFactor = 0.38)
        : (PhysicallyBasedMaterial(
              baseColorTexture: textures.metal.albedo,
              metallicRoughnessTexture: textures.metal.orm,
            )
            ..setBaseColor(const Color(0xFF3A4256).toRgba())
            ..metallicFactor = 0.80
            ..roughnessFactor = 0.32);

    final crowdMat = PhysicallyBasedMaterial()
      ..setBaseColor(const Color(0xFFFFFFFF).toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.65;

    final towers = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3(1.0, 1.0, 1.0)),
      material: towerMat,
      cullInstances: true,
    );
    final cyanSigns = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3(1.0, 1.0, 1.0)),
      material: neonCyanMat,
      cullInstances: true,
    );
    final pinkSigns = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3(1.0, 1.0, 1.0)),
      material: neonPinkMat,
      cullInstances: true,
    );
    final poles = InstancedMesh(
      geometry: CylinderGeometry(
        bottomRadius: 0.16,
        topRadius: 0.11,
        height: 9.8,
        radialSegments: 6,
      ),
      material: poleMat,
      cullInstances: true,
    );
    final crowds = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3(6.0, 2.0, 0.45)),
      material: crowdMat,
      cullInstances: true,
    );

    final mat = vm.Matrix4.identity();
    final axisY = vm.Vector3(0.0, 1.0, 0.0);
    final samples = track.samples;
    final n = samples.length;
    final towerTints = <vm.Vector4>[
      const Color(0xFF14192A).toLinearRgba(),
      const Color(0xFF1D2238).toLinearRgba(),
      const Color(0xFF221A3B).toLinearRgba(),
      const Color(0xFF121C2B).toLinearRgba(),
    ];
    final crowdTints = <vm.Vector4>[
      const Color(0xFF00F0FF).toLinearRgba(),
      const Color(0xFFFF2E63).toLinearRgba(),
      const Color(0xFF8B5CF6).toLinearRgba(),
    ];

    for (var i = 0; i < n; i += 6) {
      final s = samples[i];
      final yaw = track.headingAtIndex(i);
      final q = vm.Quaternion.axisAngle(axisY, yaw);

      // Skyscraper towers with emissive billboard strips on both sides.
      for (final side in const <double>[-1.0, 1.0]) {
        final clearBase = s.halfWidth + s.runoffWidth + 8.0;
        final lat = side * (clearBase + rng.nextRange(2.0, 28.0));
        final px = s.position.x + s.right.x * lat;
        final pz = s.position.z + s.right.z * lat;
        if (!_isClearOfTrack(
          track,
          px,
          pz,
          s.halfWidth + s.runoffWidth + 6.5,
        )) {
          continue;
        }
        final w = rng.nextRange(7.5, 16.0);
        final d = rng.nextRange(7.5, 16.0);
        final h = rng.nextRange(22.0, 74.0);
        final py = s.position.y - 3.5;

        mat.setFromTranslationRotationScale(
          vm.Vector3(px, py + h * 0.5, pz),
          q,
          vm.Vector3(w, h, d),
        );
        towers.addInstance(
          mat,
          color: towerTints[rng.nextInt(towerTints.length)],
        );

        // Emissive vertical neon billboard facing toward the circuit.
        final signMesh = rng.nextDouble() > 0.5 ? cyanSigns : pinkSigns;
        final faceOffset = -side * (w * 0.5 + 0.12);
        mat.setFromTranslationRotationScale(
          vm.Vector3(
            px + s.right.x * faceOffset,
            py + h * rng.nextRange(0.45, 0.78),
            pz + s.right.z * faceOffset,
          ),
          q,
          vm.Vector3(0.22, rng.nextRange(3.5, 11.0), d * 0.62),
        );
        signMesh.addInstance(mat);
      }

      // Streetlamps lining both barriers every 12 samples.
      if (i % 12 == 0) {
        for (final side in const <double>[-1.0, 1.0]) {
          final lat = side * (s.halfWidth + s.runoffWidth + 1.25);
          final px = s.position.x + s.right.x * lat;
          final pz = s.position.z + s.right.z * lat;
          final py = s.position.y - 0.2;
          mat.setFromTranslationRotationScale(
            vm.Vector3(px, py + 4.9, pz),
            q,
            vm.Vector3.all(1.0),
          );
          poles.addInstance(mat);

          final bulbMesh = side < 0 ? cyanSigns : pinkSigns;
          mat.setFromTranslationRotationScale(
            vm.Vector3(
              px - s.right.x * side * 0.55,
              py + 9.7,
              pz - s.right.z * side * 0.55,
            ),
            q,
            vm.Vector3(1.25, 0.22, 0.36),
          );
          bulbMesh.addInstance(mat);
        }
      }

      // Overhead glowing neon arch frames every 48 samples (skipping gantry 0).
      if (i > 0 && i % 48 == 0) {
        final archMesh = ((i ~/ 48).isEven) ? cyanSigns : pinkSigns;
        final archHalf = s.halfWidth + s.runoffWidth + 0.5;
        final qBasis = _basisToQuaternion(s.right, s.normal, -s.tangent);
        for (final side in const <double>[-1.0, 1.0]) {
          mat.setFromTranslationRotationScale(
            vm.Vector3(
              s.position.x + s.right.x * side * archHalf,
              s.position.y + 4.2,
              s.position.z + s.right.z * side * archHalf,
            ),
            qBasis,
            vm.Vector3(0.32, 8.6, 0.32),
          );
          archMesh.addInstance(mat);
        }
        mat.setFromTranslationRotationScale(
          vm.Vector3(s.position.x, s.position.y + 8.5, s.position.z),
          qBasis,
          vm.Vector3(archHalf * 2.0 + 0.32, 0.36, 0.38),
        );
        archMesh.addInstance(mat);
      }

      // Neon crowd cards near start/finish.
      if (i < 30 || i > n - 30) {
        final side = i.isEven ? 1.0 : -1.0;
        final lat = side * (s.halfWidth + s.runoffWidth + 3.8);
        final px = s.position.x + s.right.x * lat;
        final pz = s.position.z + s.right.z * lat;
        mat.setFromTranslationRotationScale(
          vm.Vector3(px, s.position.y + 1.0, pz),
          vm.Quaternion.axisAngle(axisY, yaw + math.pi * 0.5),
          vm.Vector3.all(1.0),
        );
        crowds.addInstance(
          mat,
          color: crowdTints[rng.nextInt(crowdTints.length)],
        );
      }
    }

    return <Node>[
      Node(name: 'scenery_neon_towers')
        ..addComponent(InstancedMeshComponent(towers)),
      Node(name: 'scenery_neon_cyan')
        ..addComponent(InstancedMeshComponent(cyanSigns)),
      Node(name: 'scenery_neon_pink')
        ..addComponent(InstancedMeshComponent(pinkSigns)),
      Node(name: 'scenery_neon_poles')
        ..addComponent(InstancedMeshComponent(poles)),
      Node(name: 'scenery_neon_crowds')
        ..addComponent(InstancedMeshComponent(crowds)),
    ];
  }

  static bool _isClearOfTrack(
    SplineTrack track,
    double x,
    double z,
    double minDist,
  ) {
    final samples = track.samples;
    final minDistSq = minDist * minDist;
    // Stride by 3 for fast generation-time clearance check.
    for (var i = 0; i < samples.length; i += 3) {
      final p = samples[i].position;
      final dx = p.x - x;
      final dz = p.z - z;
      if (dx * dx + dz * dz < minDistSq) {
        return false;
      }
    }
    return true;
  }

  static vm.Vector3 _offsetSample(TrackSample s, double lateral, double up) =>
      vm.Vector3(
        s.position.x + s.right.x * lateral + s.normal.x * up,
        s.position.y + s.right.y * lateral + s.normal.y * up,
        s.position.z + s.right.z * lateral + s.normal.z * up,
      );

  static void _emitQuad(
    GeometryBuilder builder, {
    required vm.Vector3 p0,
    required vm.Vector3 p1,
    required vm.Vector3 p2,
    required vm.Vector3 p3,
    required vm.Vector3 normal,
    required vm.Vector2 uv0,
    required vm.Vector2 uv1,
    required vm.Vector2 uv2,
    required vm.Vector2 uv3,
  }) {
    builder.normal(normal);
    builder.texCoord(uv0);
    final i0 = builder.addVertex(p0);
    builder.texCoord(uv1);
    final i1 = builder.addVertex(p1);
    builder.texCoord(uv2);
    final i2 = builder.addVertex(p2);
    builder.texCoord(uv3);
    final i3 = builder.addVertex(p3);
    builder.addTriangle(i0, i1, i2, outwardHint: normal);
    builder.addTriangle(i0, i2, i3, outwardHint: normal);
  }

  static vm.Quaternion _basisToQuaternion(
    vm.Vector3 right,
    vm.Vector3 up,
    vm.Vector3 back,
  ) {
    final rot = vm.Matrix3.columns(right, up, back);
    return vm.Quaternion.fromRotation(rot);
  }

  static vm.Quaternion _mulAxisAngleYThenZ(
    vm.Vector3 axisY,
    double yaw,
    vm.Vector3 axisZ,
    double tilt,
  ) {
    final qY = vm.Quaternion.axisAngle(axisY, yaw);
    final qZ = vm.Quaternion.axisAngle(axisZ, tilt);
    final ax = qY.x;
    final ay = qY.y;
    final az = qY.z;
    final aw = qY.w;
    final bx = qZ.x;
    final by = qZ.y;
    final bz = qZ.z;
    final bw = qZ.w;
    return vm.Quaternion(
      (aw * bx) + (ax * bw) + (ay * bz) - (az * by),
      (aw * by) - (ax * bz) + (ay * bw) + (az * bx),
      (aw * bz) + (ax * by) - (ay * bx) + (az * bw),
      (aw * bw) - (ax * bx) - (ay * by) - (az * bz),
    );
  }

  static int _tintHex(int a, int b, double t) {
    final inv = 1.0 - t;
    final r = (((a >> 16) & 0xFF) * inv + ((b >> 16) & 0xFF) * t).round();
    final g = (((a >> 8) & 0xFF) * inv + ((b >> 8) & 0xFF) * t).round();
    final bl = ((a & 0xFF) * inv + (b & 0xFF) * t).round();
    return 0xFF000000 | (r << 16) | (g << 8) | bl;
  }
}
