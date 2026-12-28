import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:apex_void/ai/ai_field.dart';
import 'package:apex_void/core/core.dart';
import 'package:apex_void/render/color_luts.dart';
import 'package:apex_void/render/procedural_car_mesh.dart';
import 'package:apex_void/render/procedural_pbr_textures.dart';
import 'package:apex_void/render/track_mesh_builder.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// Primary M2–M5 3D race rendering stack hosting a procedural banked circuit,
/// chunk visibility streaming, biome scenery, procedural PBR textures, color
/// grading LUTs, dynamic fog/SSR/god-rays/bloom, pooled rain streaks, and an
/// 8-car grid (player + 7 uniquely colored AI rigs).
class RaceScene {
  /// Creates an unbuilt [RaceScene] configured for [trackConfig].
  RaceScene({
    required this.trackConfig,
    QualityPreference initialQuality = QualityPreference.auto,
    bool preferLowQuality = false,
    bool safeMode = true,
    int chunkCount = 12,
    this.experimentalPlanarReflection = false,
  }) : _preferLowQuality = preferLowQuality || safeMode,
       _safeMode = safeMode,
       _qualityPreference = initialQuality,
       _resolvedQuality = resolveQualityTier(
         initialQuality,
         preferLow: preferLowQuality || safeMode,
       ),
       _chunkCount = chunkCount,
       _weather = trackConfig.weather,
       scene = Scene(),
       camera = PerspectiveCamera(
         position: vm.Vector3(0.0, 2.8, 7.5),
         target: vm.Vector3(0.0, 0.9, -4.0),
         fovRadiansY: 60.0 * (math.pi / 180.0),
         fovNear: 0.25,
         fovFar: 680.0,
       ),
       metrics = FrameMetrics();

  static const int _rainCount = 180;
  static const double _rainBoxHalfXZ = 18.0;
  static const double _rainBoxHeight = 16.0;

  /// Configuration used to generate the circuit geometry and biome theme.
  final TrackGenerationConfig trackConfig;

  /// Active 3D scene graph submitted to `SceneView`.
  final Scene scene;

  /// Active perspective camera driven by [syncFrame].
  final PerspectiveCamera camera;

  /// Smoothed frame timing and geometry counter tracker.
  final FrameMetrics metrics;

  /// Experimental planar road reflection toggle.
  ///
  /// Disabled by default on mobile/Android: rendering an extra full-scene
  /// mirror pass conflicts with single-attachment GLES and exceeds mobile
  /// bandwidth budgets. SSR + environment probes remain the primary stable
  /// path (documented in `docs/LIMITS.md`).
  final bool experimentalPlanarReflection;

  final bool _preferLowQuality;
  final bool _safeMode;
  final int _chunkCount;
  QualityPreference _qualityPreference;
  ResolvedQuality _resolvedQuality;
  WeatherType _weather;

  bool _built = false;
  bool _disposed = false;
  String _lastBuildStage = 'idle';

  late final SplineTrack _track;
  late final TrackSurfaceSampler _surfaceSampler;
  late final TrackChunkManager _chunkManager;
  ProceduralPbrTextures? _textures;
  late final TrackMeshBundle _trackMesh;
  double _minElevation = 0.0;
  final ColorLutCache _lutCache = ColorLutCache();

  DirectionalLight? _sun;
  ProceduralCarRig? _playerCarRig;
  final List<ProceduralCarRig> _aiCarRigs = <ProceduralCarRig>[];

  // Pooled rain particle state (zero allocations during syncFrame).
  Node? _rainNode;
  InstancedMesh? _rainMesh;
  final Float32List _rainX = Float32List(_rainCount);
  final Float32List _rainY = Float32List(_rainCount);
  final Float32List _rainZ = Float32List(_rainCount);
  final Float32List _rainSpeed = Float32List(_rainCount);
  final vm.Quaternion _rainTilt = vm.Quaternion.axisAngle(
    vm.Vector3(1.0, 0.0, 0.0),
    0.16,
  );
  final vm.Vector3 _rainScale = vm.Vector3(1.0, 1.0, 1.0);
  final vm.Vector3 _rainPosScratch = vm.Vector3.zero();

  // Pre-allocated camera scratch vectors for zero-allocation syncFrame().
  final vm.Vector3 _camPos = vm.Vector3.zero();
  final vm.Vector3 _camTarget = vm.Vector3.zero();

  /// Active color-grading LUT preset.
  ColorGradingPreset _activeLutPreset = ColorGradingPreset.day;

  /// Generated closed spline track backing rendering, physics, and AI.
  SplineTrack get track => _track;

  /// Surface sampler synced to [track] for wheel raycasts & wall collisions.
  TrackSurfaceSampler get surfaceSampler => _surfaceSampler;

  /// Spatial chunk manager driving `trackMesh.chunkNodes` visibility.
  TrackChunkManager get chunkManager => _chunkManager;

  /// Generated chunked road/scenery mesh bundle.
  TrackMeshBundle get trackMesh => _trackMesh;

  /// Player's procedural 3D vehicle rig, if built.
  ProceduralCarRig? get playerCarRig => _playerCarRig;

  /// The 7 AI opponents' procedural 3D vehicle rigs.
  List<ProceduralCarRig> get aiCarRigs => _aiCarRigs;

  /// Current active weather condition.
  WeatherType get weather => _weather;

  /// Current active color-grading LUT preset.
  ColorGradingPreset get activeLutPreset => _activeLutPreset;

  /// User-selected rendering quality preference.
  QualityPreference get qualityPreference => _qualityPreference;

  /// Active concrete quality tier after resolving [QualityPreference.auto].
  ResolvedQuality get resolvedQuality => _resolvedQuality;

  /// Whether experimental planar reflection pass is active.
  ///
  /// Always `false` on mobile until multi-attachment mirror rendering passes
  /// fit the Android GLES budget; see [experimentalPlanarReflection].
  bool get planarReflectionActive => false;

  /// Whether the GLES-safe rendering profile is active (skips 3D LUT, bloom,
  /// SSR, god rays, fog, and procedural pixel uploads).
  bool get safeMode => _safeMode;

  /// Human-readable label of the most recent scene build stage for diagnostics.
  String get lastBuildStage => _lastBuildStage;

  /// Whether [buildScene] has completed successfully.
  bool get isBuilt => _built;

  /// Whether the scene is ready to render inside `SceneView`.
  bool get isReady => Scene.isReadyToRender && _built && !_disposed;

  /// Builds track geometry, procedural PBR textures, lighting, sky, post-FX,
  /// rain particle pool, player car rig, and 7 AI car rigs.
  ///
  /// Must be called only after `await Scene.initializeStaticResources()`.
  /// Safe to call more than once; subsequent calls are no-ops.
  void buildScene({
    VehicleSpec playerSpec = VehicleSpec.phantom,
    List<VehicleSpec>? aiSpecs,
    int textureSize = 64,
  }) {
    if (_disposed) {
      throw StateError('Cannot build RaceScene after dispose().');
    }
    if (_built) {
      return;
    }
    if (!Scene.isReadyToRender) {
      throw StateError(
        'Scene.initializeStaticResources() must complete before buildScene().',
      );
    }

    _lastBuildStage = 'track_spline';
    final profile = profileForQuality(
      _qualityPreference,
      preferLow: _preferLowQuality,
    );

    _track = SplineTrack.generate(trackConfig);
    _minElevation = _computeMinElevation(_track);
    _surfaceSampler = TrackSurfaceSampler(track: _track);
    _chunkManager = TrackChunkManager(_track, chunkCount: _chunkCount);

    _lastBuildStage = 'pbr_textures';
    if (!_safeMode) {
      try {
        _textures = ProceduralPbrTextures.generate(
          size: textureSize,
          seed: trackConfig.seed,
        );
      } catch (_) {
        _textures = null;
      }
    } else {
      _textures = null;
    }

    _lastBuildStage = 'lighting_sky';
    final palette = paletteForBiome(trackConfig.biome).withWeather(_weather);
    _configureEnvironmentAndLighting(profile, palette);

    _lastBuildStage = 'track_mesh';
    _trackMesh = TrackMeshBuilder.build(
      track: _track,
      chunkManager: _chunkManager,
      textures: _textures,
      palette: palette,
      emissiveScale: _safeMode ? 0.55 : 1.0,
    );
    scene.root.add(_trackMesh.root);

    _lastBuildStage = 'player_car';
    final playerRig = ProceduralCarRig(playerSpec);
    _playerCarRig = playerRig;
    scene.root.add(playerRig.root);

    _lastBuildStage = 'ai_cars';
    final effectiveAiSpecs =
        aiSpecs ?? AiField.roster.map((p) => p.spec).toList(growable: false);
    final aiCount = math.min(AiField.opponentCount, effectiveAiSpecs.length);
    for (var i = 0; i < aiCount; i++) {
      final spec = effectiveAiSpecs[i];
      final aiRig = ProceduralCarRig(spec)
        ..setPaintColor(Color(spec.primaryHex));
      _aiCarRigs.add(aiRig);
      scene.root.add(aiRig.root);
    }

    _lastBuildStage = 'rain_pool';
    _buildRainPool();

    _lastBuildStage = 'color_lut';
    _activeLutPreset = ColorLutPresets.forBiomeAndWeather(
      trackConfig.biome,
      _weather,
    );
    if (!_safeMode) {
      try {
        _applyColorGrading(_activeLutPreset);
      } catch (_) {
        scene.postProcess.colorGrading.lutBlend = 0.0;
      }
    } else {
      scene.postProcess.colorGrading.lutBlend = 0.0;
    }

    _lastBuildStage = 'quality_profile';
    _applyQualityToScene(profile);

    _lastBuildStage = 'ready';
    _built = true;
  }

  /// Switches the active weather at runtime, updating road textures, fog,
  /// lighting, SSR, rain visibility, and the 3D color-grading LUT.
  void applyWeather(WeatherType weather) {
    if (_disposed || !_built || _weather == weather) {
      return;
    }
    _weather = weather;
    final profile = profileForQuality(
      _qualityPreference,
      preferLow: _preferLowQuality,
    );
    final palette = paletteForBiome(trackConfig.biome).withWeather(weather);

    TrackMeshBuilder.applyRoadWeather(
      _trackMesh.roadMaterial,
      _textures,
      weather,
    );
    _applyAtmosphere(palette);
    _activeLutPreset = ColorLutPresets.forBiomeAndWeather(
      trackConfig.biome,
      weather,
    );
    if (!_safeMode) {
      _applyColorGrading(_activeLutPreset);
    }
    _applyQualityToScene(profile);
    _rainNode?.visible = weather == WeatherType.rain;
  }

  /// Applies a specific procedural 3D `.cube` [ColorGradingPreset].
  void setColorGradingPreset(ColorGradingPreset preset) {
    if (_disposed || !_built) {
      return;
    }
    _activeLutPreset = preset;
    if (!_safeMode) {
      _applyColorGrading(preset);
    }
  }

  /// Applies a quality preference without toggling `castsShadow`.
  void applyQuality(QualityPreference pref) {
    if (_disposed) {
      return;
    }
    _qualityPreference = pref;
    final profile = profileForQuality(pref, preferLow: _preferLowQuality);
    _resolvedQuality = profile.tier;
    if (_built) {
      _applyQualityToScene(profile);
    }
  }

  /// Synchronizes player car, 7 AI cars, chunk visibility, chase camera,
  /// pooled rain streaks, and telemetry counters with zero heap allocations.
  void syncFrame({
    required double deltaSeconds,
    required VehicleState playerState,
    required vm.Vector3 playerPos,
    required vm.Quaternion playerRot,
    required List<VehiclePhysics> aiCars,
    required ChaseCamera chaseCamera,
  }) {
    if (_disposed || !_built) {
      return;
    }

    final safeDt = (deltaSeconds.isFinite && deltaSeconds > 0.0)
        ? math.min(deltaSeconds, GameConfig.maxFrameDeltaSeconds)
        : 0.0;

    _playerCarRig?.syncFromVehicle(
      playerState,
      playerPos,
      playerRot,
      deltaSeconds: safeDt,
    );

    final aiCount = math.min(_aiCarRigs.length, aiCars.length);
    for (var i = 0; i < aiCount; i++) {
      final aiState = aiCars[i].state;
      _aiCarRigs[i].syncFromVehicle(
        aiState,
        aiState.position,
        aiState.rotation,
        deltaSeconds: safeDt,
      );
    }

    final chunkWindow = _resolvedQuality == ResolvedQuality.low ? 3 : 5;
    _chunkManager.updateActiveChunks(
      playerPos.x,
      playerPos.z,
      windowRadius: chunkWindow,
    );
    _trackMesh.applyChunkVisibility(_chunkManager);

    _camPos.setFrom(chaseCamera.position);
    _camTarget.setFrom(chaseCamera.target);
    camera
      ..position = _camPos
      ..target = _camTarget
      ..fovRadiansY = chaseCamera.fovRadiansY;

    if (_weather == WeatherType.rain) {
      _updateRain(safeDt);
    }

    final stats = scene.renderStats.latest;
    metrics.recordFrame(
      deltaSeconds: safeDt,
      cpuMs: stats != null ? stats.cpuMicros / 1000.0 : 0.0,
      draws: stats?.counters.draws ?? 0,
      instances: stats?.counters.instances ?? 0,
      vertices: stats?.counters.vertices ?? 0,
      batches: stats?.counters.batches ?? 0,
    );
  }

  /// Releases GPU resources retained by the underlying [Scene].
  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _lutCache.clear();
    _aiCarRigs.clear();
    _playerCarRig = null;
    _rainMesh = null;
    _rainNode = null;
    _sun = null;
    scene.dispose();
  }

  void _configureEnvironmentAndLighting(
    QualityProfile initialProfile,
    BiomePalette palette,
  ) {
    final sunSkyDir = switch (trackConfig.biome) {
      BiomeType.coastal => vm.Vector3(0.46, 0.56, -0.68),
      BiomeType.mountain => vm.Vector3(0.66, 0.24, -0.71),
      BiomeType.neonCity => vm.Vector3(-0.35, 0.62, -0.70),
    }..normalize();
    final sunTravelDir = -sunSkyDir;

    final sun = DirectionalLight(
      direction: sunTravelDir,
      intensity: _safeMode
          ? palette.sunIntensity * 1.35
          : palette.sunIntensity * 2.1,
      castsShadow: true,
      shadowStrength: _safeMode ? 0.45 : initialProfile.shadowStrength,
      shadowCascadeCount: _safeMode ? 1 : initialProfile.shadowCascadeCount,
      shadowMapResolution: _safeMode ? 512 : initialProfile.shadowMapResolution,
      shadowMaxDistance: _safeMode ? 56.0 : 85.0,
      shadowDepthBias: 0.015,
    )..setColor(Color(palette.sunHex).toRgba());

    _sun = sun;
    scene.directionalLight = sun;
    scene.environment = EnvironmentMap.studio();
    scene.environmentIntensity = _safeMode
        ? 0.65
        : (trackConfig.biome == BiomeType.neonCity ? 0.62 : 0.90);
    scene.toneMapping = ToneMappingMode.pbrNeutral;
    scene.exposure = _safeMode
        ? 0.90
        : (trackConfig.biome == BiomeType.neonCity ? 1.12 : 1.0);

    _applyAtmosphere(palette);
  }

  void _applyAtmosphere(BiomePalette palette) {
    final sunSkyDir = switch (trackConfig.biome) {
      BiomeType.coastal => vm.Vector3(0.46, 0.56, -0.68),
      BiomeType.mountain => vm.Vector3(0.66, 0.24, -0.71),
      BiomeType.neonCity => vm.Vector3(-0.35, 0.62, -0.70),
    }..normalize();

    scene.skybox = Skybox(
      GradientSkySource(
        zenithColor: Color(palette.skyZenithHex).toLinearRgb(),
        horizonColor: Color(palette.skyHorizonHex).toLinearRgb(),
        groundColor: Color(palette.skyGroundHex).toLinearRgb(),
        sunDirection: sunSkyDir,
        sunColor: Color(palette.sunHex).toLinearRgb(),
      ),
    );

    final sun = _sun;
    if (sun != null) {
      sun
        ..setColor(Color(palette.sunHex).toRgba())
        ..intensity = _safeMode
            ? palette.sunIntensity * 1.35
            : palette.sunIntensity * 2.1;
    }

    if (_safeMode) {
      scene.fog.enabled = false;
      return;
    }

    final isDenseFog = _weather == WeatherType.fog;
    scene.fog
      ..enabled = true
      ..mode = isDenseFog ? FogMode.exponentialSquared : FogMode.exponential
      ..color = Color(palette.fogHex).toLinearRgb()
      ..density = palette.fogDensity
      ..start = _weather == WeatherType.clear ? 28.0 : 8.0
      ..height = _minElevation
      ..heightFalloff = isDenseFog ? 0.04 : 0.015
      ..skyColorInfluence = _weather == WeatherType.clear ? 0.35 : 0.14
      ..maxOpacity = _weather == WeatherType.clear ? 0.85 : 0.96
      ..sunInScatter = trackConfig.biome == BiomeType.mountain ? 0.34 : 0.16;
  }

  void _applyColorGrading(ColorGradingPreset preset) {
    scene.postProcess.colorGrading
      ..lut = _lutCache.getOrLoad(preset)
      ..lutBlend = 0.85;
  }

  void _applyQualityToScene(QualityProfile profile) {
    final renderTier = switch (profile.tier) {
      ResolvedQuality.low => RenderQualityTier.low,
      ResolvedQuality.medium => RenderQualityTier.medium,
      ResolvedQuality.high => RenderQualityTier.high,
    };

    scene.renderQuality.tier = renderTier;
    scene.renderScale = profile.renderScale;
    scene.antiAliasingMode = profile.tier == ResolvedQuality.low
        ? AntiAliasingMode.fxaa
        : AntiAliasingMode.auto;

    // Never toggle castsShadow at runtime; scale shadowStrength instead to
    // keep the static shader cache warm.
    final sun = _sun;
    if (sun != null) {
      sun.shadowStrength = _safeMode ? 0.45 : profile.shadowStrength;
    }

    if (_safeMode) {
      scene.screenSpaceReflections.enabled = false;
      scene.godRays.enabled = false;
      scene.postProcess.bloom.enabled = false;
      scene.postProcess.colorGrading.lutBlend = 0.0;
      scene.fog.enabled = false;
      _playerCarRig?.setHeadlightIntensity(0.0);
      for (var i = 0; i < _aiCarRigs.length; i++) {
        _aiCarRigs[i].setHeadlightIntensity(0.0);
      }
      return;
    }

    // Screen-space reflections: enabled on High or wet roads on Medium/High;
    // disabled on Low for Android GLES frame-time headroom.
    final enableSsr =
        profile.tier == ResolvedQuality.high ||
        (profile.tier == ResolvedQuality.medium &&
            _weather == WeatherType.rain);
    scene.screenSpaceReflections
      ..enabled = enableSsr
      ..intensity = _weather == WeatherType.rain ? 0.95 : 0.65
      ..maxDistance = 30.0
      ..thickness = 0.5
      ..stride = 10.0
      ..maxSteps = profile.tier == ResolvedQuality.high ? 48 : 32
      ..blur = 0.28
      ..resolutionScale = profile.tier == ResolvedQuality.high ? 0.65 : 0.5;

    // Volumetric god rays: High tier only.
    final palette = paletteForBiome(trackConfig.biome).withWeather(_weather);
    scene.godRays
      ..enabled = profile.godRaysEnabled && _weather != WeatherType.rain
      ..intensity = trackConfig.biome == BiomeType.mountain ? 0.82 : 0.52
      ..density = 0.36
      ..anisotropy = 0.72
      ..stepCount = 16
      ..maxDistance = 140.0
      ..color = Color(palette.sunHex).toLinearRgb();

    // Bloom: Medium and High tiers only (4 levels for tighter mobile cost).
    final isNeon = trackConfig.biome == BiomeType.neonCity;
    scene.postProcess.bloom
      ..enabled = profile.bloomEnabled
      ..threshold = isNeon ? 0.85 : 1.05
      ..intensity = isNeon ? 0.32 : 0.16
      ..scatter = 0.68
      ..levels = 4;

    final isLow = profile.tier == ResolvedQuality.low;
    _playerCarRig?.setHeadlightIntensity(isLow ? 0.0 : 14.0);
    for (var i = 0; i < _aiCarRigs.length; i++) {
      // Keep AI headlights light on mobile; enable on High or neon night.
      final aiIntensity = (!isLow && (isNeon || _weather == WeatherType.rain))
          ? 7.0
          : 0.0;
      _aiCarRigs[i].setHeadlightIntensity(aiIntensity);
    }
  }

  void _buildRainPool() {
    final rainMat = PhysicallyBasedMaterial()
      ..setBaseColor(const Color(0xFFB8DCFF).toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.15
      ..emissiveFactor = const Color(0xFF9AC8FF).toLinearRgba()
      ..emissiveStrength = 1.4;

    final mesh = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3(0.022, 1.45, 0.022)),
      material: rainMat,
    );

    final rng = SeededRandom(trackConfig.seed ^ 0x7A91B2C3);
    final scratch = vm.Matrix4.identity();
    for (var i = 0; i < _rainCount; i++) {
      final ox = rng.nextRange(-_rainBoxHalfXZ, _rainBoxHalfXZ);
      final oy = rng.nextRange(0.0, _rainBoxHeight);
      final oz = rng.nextRange(-_rainBoxHalfXZ, _rainBoxHalfXZ);
      _rainX[i] = ox;
      _rainY[i] = oy;
      _rainZ[i] = oz;
      _rainSpeed[i] = rng.nextRange(24.0, 34.0);

      _rainPosScratch.setValues(ox, oy, oz);
      scratch.setFromTranslationRotationScale(
        _rainPosScratch,
        _rainTilt,
        _rainScale,
      );
      mesh.addInstance(scratch);
    }

    final node = Node(name: 'race_rain_streaks')
      ..addComponent(InstancedMeshComponent(mesh))
      ..visible = _weather == WeatherType.rain;

    _rainMesh = mesh;
    _rainNode = node;
    scene.root.add(node);
  }

  static double _computeMinElevation(SplineTrack track) {
    final samples = track.samples;
    if (samples.isEmpty) {
      return 0.0;
    }
    var minY = samples[0].position.y;
    for (var i = 1; i < samples.length; i++) {
      final y = samples[i].position.y;
      if (y < minY) {
        minY = y;
      }
    }
    return minY;
  }

  void _updateRain(double dt) {
    final mesh = _rainMesh;
    if (mesh == null) {
      return;
    }

    final cx = _camPos.x;
    final cy = _camPos.y - 3.5;
    final cz = _camPos.z;
    const spanXZ = _rainBoxHalfXZ * 2.0;

    mesh.updateInstanceTransforms((transforms) {
      for (var i = 0; i < _rainCount; i++) {
        var x = _rainX[i];
        var y = _rainY[i] - _rainSpeed[i] * dt;
        var z = _rainZ[i];

        if (y < cy) {
          y += _rainBoxHeight;
        } else if (y > cy + _rainBoxHeight) {
          y = cy + ((y - cy) % _rainBoxHeight);
        }

        if (x < cx - _rainBoxHalfXZ) {
          x += spanXZ * (((cx - _rainBoxHalfXZ - x) / spanXZ).floor() + 1);
        } else if (x > cx + _rainBoxHalfXZ) {
          x -= spanXZ * (((x - (cx + _rainBoxHalfXZ)) / spanXZ).floor() + 1);
        }

        if (z < cz - _rainBoxHalfXZ) {
          z += spanXZ * (((cz - _rainBoxHalfXZ - z) / spanXZ).floor() + 1);
        } else if (z > cz + _rainBoxHalfXZ) {
          z -= spanXZ * (((z - (cz + _rainBoxHalfXZ)) / spanXZ).floor() + 1);
        }

        _rainX[i] = x;
        _rainY[i] = y;
        _rainZ[i] = z;

        _rainPosScratch.setValues(x, y, z);
        transforms[i].setFromTranslationRotationScale(
          _rainPosScratch,
          _rainTilt,
          _rainScale,
        );
      }
    }, recomputeWinding: false);
  }
}
