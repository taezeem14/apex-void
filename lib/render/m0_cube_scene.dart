import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:apex_void/core/core.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// M0 validation scene rendering a lit, rotating PBR hero cube, emissive trim
/// bands, a grounded plinth pedestal with an inset glow ring, and three PBR
/// calibration spheres over a dark monochromatic purple studio stage.
///
/// Construct this object cheaply on startup, await
/// `Scene.initializeStaticResources()`, then call [buildScene] once before
/// forwarding frames from `SceneView.onTick` into [stepFrame].
class M0CubeScene {
  M0CubeScene({
    QualityPreference initialQuality = QualityPreference.auto,
    bool preferLowQuality = false,
  }) : _preferLowQuality = preferLowQuality,
       _qualityPreference = initialQuality,
       _resolvedQuality = resolveQualityTier(
         initialQuality,
         preferLow: preferLowQuality,
       ),
       scene = Scene(),
       camera = PerspectiveCamera(
         position: vm.Vector3(3.8, 2.55, 5.2),
         target: vm.Vector3(0.0, 1.12, 0.0),
         fovRadiansY: 46.0 * (math.pi / 180.0),
         fovFar: 120.0,
       ),
       metrics = FrameMetrics();

  static const double _heroBaseY = 1.48;
  static const double _heroBobAmplitude = 0.055;
  static const double _heroBobSpeedRad = 1.35;
  static const double _heroYawSpeedRad = 0.68;
  static const double _heroPitchAmplitudeRad = 0.24;
  static const double _heroPitchSpeedRad = 0.42;
  static const double _heroBaseTiltX = 0.28;

  static const double _plinthTopY = 0.16;
  static const double _surfacePride = 0.004;

  static const Color _skyZenith = Color(0xFF0D0618);
  static const Color _skyHorizon = Color(0xFF231142);
  static const Color _skyGround = Color(0xFF090412);
  static const Color _sunTint = Color(0xFFF3E8FF);

  static const Color _groundColor = Color(0xFF1E182A);
  static const Color _plinthColor = Color(0xFF161121);
  static const Color _plinthGlow = Color(0xFF7B2CBF);

  static const Color _heroAlbedo = Color(0xFF8C52FF);
  static const Color _trimViolet = Color(0xFFC77DFF);
  static const Color _trimWarning = Color(0xFFFF4D6D);

  static const Color _chromeAlbedo = Color(0xFFE6E1F5);
  static const Color _titaniumAlbedo = Color(0xFF9B8FB8);
  static const Color _rubberAlbedo = Color(0xFF231E2E);

  final Scene scene;
  final PerspectiveCamera camera;
  final FrameMetrics metrics;

  final bool _preferLowQuality;
  QualityPreference _qualityPreference;
  ResolvedQuality _resolvedQuality;

  bool _built = false;
  bool _disposed = false;
  bool _isPaused = false;

  DirectionalLight? _sun;
  Node? _heroNode;
  Node? _plinthRingNode;

  // Pre-allocated animation state & scratch math objects (zero allocations
  // inside stepFrame).
  double _animTimeSeconds = 0.0;
  final vm.Vector3 _axisX = vm.Vector3(1.0, 0.0, 0.0);
  final vm.Vector3 _axisY = vm.Vector3(0.0, 1.0, 0.0);
  final vm.Quaternion _yawQuat = vm.Quaternion.identity();
  final vm.Quaternion _pitchQuat = vm.Quaternion.identity();
  final vm.Quaternion _heroRotation = vm.Quaternion.identity();
  final vm.Quaternion _ringRotation = vm.Quaternion.identity();
  final vm.Vector3 _heroPosition = vm.Vector3(0.0, _heroBaseY, 0.0);

  QualityPreference get qualityPreference => _qualityPreference;
  ResolvedQuality get resolvedQuality => _resolvedQuality;
  bool get isPaused => _isPaused;
  bool get isBuilt => _built;
  bool get isReady => Scene.isReadyToRender && _built && !_disposed;

  /// Builds lighting, skybox, IBL environment, and all PBR geometry.
  ///
  /// Must be called only after `await Scene.initializeStaticResources()`.
  /// Safe to call more than once; subsequent calls are no-ops.
  void buildScene() {
    if (_disposed) {
      throw StateError('Cannot build M0CubeScene after dispose().');
    }
    if (_built) {
      return;
    }
    if (!Scene.isReadyToRender) {
      throw StateError(
        'Scene.initializeStaticResources() must complete before buildScene().',
      );
    }

    final QualityProfile initialProfile = profileForQuality(
      _qualityPreference,
      preferLow: _preferLowQuality,
    );

    _configureEnvironmentAndLighting(initialProfile);
    _buildStage();
    _buildHeroCube();
    _buildReferenceSpheres();

    _applyQualityToScene(initialProfile);
    _built = true;
    _updateTransforms();
  }

  /// Updates the active quality preference and applies tier settings without
  /// toggling `castsShadow` (avoiding shader recompilation or pop-in).
  void applyQuality(QualityPreference pref) {
    if (_disposed) {
      return;
    }
    _qualityPreference = pref;
    final QualityProfile profile = profileForQuality(
      pref,
      preferLow: _preferLowQuality,
    );
    _resolvedQuality = profile.tier;
    _applyQualityToScene(profile);
  }

  /// Toggles hero cube and plinth ring animation playback.
  void togglePause() {
    if (_disposed) {
      return;
    }
    _isPaused = !_isPaused;
  }

  /// Advances animation and records live frame statistics from `SceneView`.
  ///
  /// Designed to perform zero heap allocations per frame.
  void stepFrame(Duration elapsed, double deltaSeconds) {
    if (_disposed || !_built) {
      return;
    }

    final double safeDt = (deltaSeconds.isFinite && deltaSeconds > 0.0)
        ? math.min(deltaSeconds, GameConfig.maxFrameDeltaSeconds)
        : 0.0;

    if (!_isPaused) {
      _animTimeSeconds += safeDt;
      _updateTransforms();
    }

    final RenderFrameStats? stats = scene.renderStats.latest;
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
    _heroNode = null;
    _plinthRingNode = null;
    _sun = null;
    scene.dispose();
  }

  void _configureEnvironmentAndLighting(QualityProfile initialProfile) {
    // Direction pointing toward the sun in the sky (used by GradientSkySource).
    final vm.Vector3 sunSkyDirection = vm.Vector3(0.45, 0.72, 0.52)
      ..normalize();
    // DirectionalLight.direction is the travel direction (from sun to scene).
    final vm.Vector3 sunTravelDirection = -sunSkyDirection;

    final DirectionalLight sun = DirectionalLight(
      direction: sunTravelDirection,
      intensity: 3.1,
      castsShadow: true,
      shadowStrength: initialProfile.shadowStrength,
      shadowCascadeCount: initialProfile.shadowCascadeCount,
      shadowMapResolution: initialProfile.shadowMapResolution,
      shadowMaxDistance: 24.0,
      shadowDepthBias: 0.015,
    )..setColor(_sunTint.toRgba());

    _sun = sun;
    scene.directionalLight = sun;
    scene.environment = EnvironmentMap.studio();
    scene.environmentIntensity = 0.85;
    scene.skybox = Skybox(
      GradientSkySource(
        zenithColor: _skyZenith.toLinearRgb(),
        horizonColor: _skyHorizon.toLinearRgb(),
        groundColor: _skyGround.toLinearRgb(),
        sunDirection: sunSkyDirection,
        sunColor: _sunTint.toLinearRgb(),
      ),
    );
    scene.toneMapping = ToneMappingMode.pbrNeutral;
    scene.exposure = 1.0;
  }

  void _buildStage() {
    final PhysicallyBasedMaterial groundMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_groundColor.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.86;
    final Node groundNode = Node(
      name: 'm0_ground',
      mesh: Mesh(PlaneGeometry(width: 28.0, depth: 28.0), groundMaterial),
    );
    scene.root.add(groundNode);

    final PhysicallyBasedMaterial plinthMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_plinthColor.toRgba())
      ..metallicFactor = 0.35
      ..roughnessFactor = 0.58;
    final Node plinthNode = Node(
      name: 'm0_plinth',
      mesh: Mesh(
        CuboidGeometry(vm.Vector3(2.4, _plinthTopY, 2.4)),
        plinthMaterial,
      ),
    )..position = vm.Vector3(0.0, _plinthTopY * 0.5, 0.0);
    scene.root.add(plinthNode);

    final PhysicallyBasedMaterial plinthRingMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_plinthGlow.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.35
      ..emissiveFactor = _plinthGlow.toLinearRgba()
      ..emissiveStrength = 2.4;
    final Node plinthRingNode = Node(
      name: 'm0_plinth_ring',
      mesh: Mesh(
        RingGeometry(innerRadius: 0.86, outerRadius: 0.94, segments: 48),
        plinthRingMaterial,
      ),
    )..position = vm.Vector3(0.0, _plinthTopY + _surfacePride, 0.0);
    _plinthRingNode = plinthRingNode;
    scene.root.add(plinthRingNode);
  }

  void _buildHeroCube() {
    final PhysicallyBasedMaterial heroMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_heroAlbedo.toRgba())
      ..metallicFactor = 0.88
      ..roughnessFactor = 0.22;
    final Node heroNode = Node(
      name: 'm0_hero_cube',
      mesh: Mesh(CuboidGeometry(vm.Vector3(1.5, 1.5, 1.5)), heroMaterial),
    )..position = vm.Vector3(0.0, _heroBaseY, 0.0);

    // Emissive trim bands mounted flush (0.004 m proud to avoid z-fighting)
    // as children of heroNode to exercise parent-child transforms.
    final PhysicallyBasedMaterial violetTrimMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_trimViolet.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.25
      ..emissiveFactor = _trimViolet.toLinearRgba()
      ..emissiveStrength = 2.8;

    const double collarExtent = 1.5 + (_surfacePride * 2.0);
    final Node upperTrim = Node(
      name: 'm0_hero_trim_upper',
      mesh: Mesh(
        CuboidGeometry(vm.Vector3(collarExtent, 0.048, collarExtent)),
        violetTrimMaterial,
      ),
    )..position = vm.Vector3(0.0, 0.56, 0.0);
    heroNode.add(upperTrim);

    final Node lowerTrim = Node(
      name: 'm0_hero_trim_lower',
      mesh: Mesh(
        CuboidGeometry(vm.Vector3(collarExtent, 0.048, collarExtent)),
        violetTrimMaterial,
      ),
    )..position = vm.Vector3(0.0, -0.56, 0.0);
    heroNode.add(lowerTrim);

    // Single bright warning accent strip on the +Z face (outer face at +0.754).
    final PhysicallyBasedMaterial warningTrimMaterial =
        PhysicallyBasedMaterial()
          ..setBaseColor(_trimWarning.toRgba())
          ..metallicFactor = 0.0
          ..roughnessFactor = 0.22
          ..emissiveFactor = _trimWarning.toLinearRgba()
          ..emissiveStrength = 3.2;
    const double stripDepth = 0.02;
    final Node warningStrip =
        Node(
            name: 'm0_hero_trim_warning',
            mesh: Mesh(
              CuboidGeometry(vm.Vector3(1.12, 0.046, stripDepth)),
              warningTrimMaterial,
            ),
          )
          ..position = vm.Vector3(
            0.0,
            0.0,
            0.75 + _surfacePride - (stripDepth * 0.5),
          );
    heroNode.add(warningStrip);

    _heroNode = heroNode;
    scene.root.add(heroNode);
  }

  void _buildReferenceSpheres() {
    const double radius = 0.38;
    final SphereGeometry sphereGeometry = SphereGeometry(radius: radius);

    final PhysicallyBasedMaterial chromeMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_chromeAlbedo.toRgba())
      ..metallicFactor = 1.0
      ..roughnessFactor = 0.08;
    scene.root.add(
      Node(name: 'm0_sphere_chrome', mesh: Mesh(sphereGeometry, chromeMaterial))
        ..position = vm.Vector3(-2.35, radius, 1.15),
    );

    final PhysicallyBasedMaterial titaniumMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_titaniumAlbedo.toRgba())
      ..metallicFactor = 0.75
      ..roughnessFactor = 0.42;
    scene.root.add(
      Node(
        name: 'm0_sphere_titanium',
        mesh: Mesh(sphereGeometry, titaniumMaterial),
      )..position = vm.Vector3(2.15, radius, 1.35),
    );

    final PhysicallyBasedMaterial rubberMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_rubberAlbedo.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.95;
    scene.root.add(
      Node(name: 'm0_sphere_rubber', mesh: Mesh(sphereGeometry, rubberMaterial))
        ..position = vm.Vector3(2.85, radius, -0.55),
    );
  }

  void _applyQualityToScene(QualityProfile profile) {
    final RenderQualityTier renderTier = switch (profile.tier) {
      ResolvedQuality.low => RenderQualityTier.low,
      ResolvedQuality.medium => RenderQualityTier.medium,
      ResolvedQuality.high => RenderQualityTier.high,
    };

    scene.renderQuality.tier = renderTier;
    scene.renderScale = profile.renderScale;
    scene.antiAliasingMode = profile.tier == ResolvedQuality.low
        ? AntiAliasingMode.fxaa
        : AntiAliasingMode.auto;

    // Never toggle castsShadow at runtime; pausing cascades via shadowStrength
    // preserves the static cache and avoids shader recompiles.
    final DirectionalLight? sun = _sun;
    if (sun != null) {
      sun.shadowStrength = profile.shadowStrength;
    }
  }

  void _updateTransforms() {
    final Node? heroNode = _heroNode;
    if (heroNode != null) {
      final double yaw = _animTimeSeconds * _heroYawSpeedRad;
      final double pitch =
          _heroBaseTiltX +
          math.sin(_animTimeSeconds * _heroPitchSpeedRad) *
              _heroPitchAmplitudeRad;

      _yawQuat.setAxisAngle(_axisY, yaw);
      _pitchQuat.setAxisAngle(_axisX, pitch);
      // Zero-allocation Hamilton product: _heroRotation = _yawQuat * _pitchQuat.
      final double ax = _yawQuat.x;
      final double ay = _yawQuat.y;
      final double az = _yawQuat.z;
      final double aw = _yawQuat.w;
      final double bx = _pitchQuat.x;
      final double by = _pitchQuat.y;
      final double bz = _pitchQuat.z;
      final double bw = _pitchQuat.w;
      _heroRotation.setValues(
        (aw * bx) + (ax * bw) + (ay * bz) - (az * by),
        (aw * by) - (ax * bz) + (ay * bw) + (az * bx),
        (aw * bz) + (ax * by) - (ay * bx) + (az * bw),
        (aw * bw) - (ax * bx) - (ay * by) - (az * bz),
      );

      final double bobOffset =
          math.sin(_animTimeSeconds * _heroBobSpeedRad) * _heroBobAmplitude;
      _heroPosition.setValues(0.0, _heroBaseY + bobOffset, 0.0);

      heroNode
        ..position = _heroPosition
        ..rotation = _heroRotation;
    }

    final Node? plinthRingNode = _plinthRingNode;
    if (plinthRingNode != null) {
      _ringRotation.setAxisAngle(_axisY, -_animTimeSeconds * 0.35);
      plinthRingNode.rotation = _ringRotation;
    }
  }
}
