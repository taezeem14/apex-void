import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:apex_void/core/core.dart';
import 'package:apex_void/render/procedural_car_mesh.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// M1 flat test-track and skidpad driving arena featuring a procedural GT car,
/// high-contrast speed markings, concentric drift rings, alternating kerbs, and
/// instanced perimeter pylons and barriers under a purple twilight sky.
///
/// Construct cheaply, await `Scene.initializeStaticResources()`, then call
/// [buildScene] once before forwarding frames into [syncFrame].
class M1TestTrackScene {
  /// Creates an unbuilt M1 test-track scene wrapper.
  M1TestTrackScene({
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
         position: vm.Vector3(0.0, 2.8, 7.5),
         target: vm.Vector3(0.0, 0.9, -4.0),
         fovRadiansY: 60.0 * (math.pi / 180.0),
         fovFar: 520.0,
       ),
       metrics = FrameMetrics();

  static const double _arenaSize = 420.0;
  static const double _markingPride = 0.006;

  static const Color _skyZenith = Color(0xFF0A0515);
  static const Color _skyHorizon = Color(0xFF39185C);
  static const Color _skyGround = Color(0xFF07030F);
  static const Color _sunTint = Color(0xFFFFE4F2);

  static const Color _asphaltColor = Color(0xFF1A1526);
  static const Color _markingWhite = Color(0xFFEAE3F7);
  static const Color _markingDark = Color(0xFF110D1B);
  static const Color _accentViolet = Color(0xFFC77DFF);
  static const Color _accentRed = Color(0xFFFF4D6D);
  static const Color _barrierDark = Color(0xFF28203A);
  static const Color _barrierAlt = Color(0xFF3C2D56);
  static const Color _poleMetal = Color(0xFF322A44);
  static const Color _gantryDark = Color(0xFF1D172B);

  static const Color _whiteTint = Color(0xFFFFFFFF);

  /// Active 3D scene graph submitted to `SceneView`.
  final Scene scene;

  /// Active perspective chase camera driven by [syncFrame].
  final PerspectiveCamera camera;

  /// Smoothed frame timing and geometry counter tracker.
  final FrameMetrics metrics;

  final bool _preferLowQuality;
  QualityPreference _qualityPreference;
  ResolvedQuality _resolvedQuality;

  bool _built = false;
  bool _disposed = false;

  DirectionalLight? _sun;
  ProceduralCarRig? _carRig;

  // Pre-allocated camera scratch vectors for zero-allocation syncFrame().
  final vm.Vector3 _camPos = vm.Vector3.zero();
  final vm.Vector3 _camTarget = vm.Vector3.zero();

  /// User-selected rendering quality preference.
  QualityPreference get qualityPreference => _qualityPreference;

  /// Active concrete quality tier after resolving [QualityPreference.auto].
  ResolvedQuality get resolvedQuality => _resolvedQuality;

  /// Whether [buildScene] has completed successfully.
  bool get isBuilt => _built;

  /// Whether the scene is ready to render inside `SceneView`.
  bool get isReady => Scene.isReadyToRender && _built && !_disposed;

  /// Direct access to the constructed procedural vehicle rig, if built.
  ProceduralCarRig? get carRig => _carRig;

  /// Builds skybox, lighting, test-track geometry, instanced props, and car rig.
  ///
  /// Must be called only after `await Scene.initializeStaticResources()`.
  /// Safe to call more than once; subsequent calls are no-ops.
  void buildScene(VehicleSpec spec) {
    if (_disposed) {
      throw StateError('Cannot build M1TestTrackScene after dispose().');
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
    _buildApronAndRings();
    _buildPaintedMarkings();
    _buildKerbs();
    _buildPerimeterProps();
    _buildStartGantry();

    final ProceduralCarRig rig = ProceduralCarRig(spec);
    _carRig = rig;
    scene.root.add(rig.root);

    _applyQualityToScene(initialProfile);
    _built = true;
  }

  /// Applies a quality tier preference without toggling `castsShadow`.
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

  /// Updates the vehicle rig, chase camera, and frame telemetry counters.
  ///
  /// Performs zero heap allocations per frame.
  void syncFrame({
    required double deltaSeconds,
    required VehicleState vehicleState,
    required vm.Vector3 interpPos,
    required vm.Quaternion interpRot,
    required ChaseCamera chaseCamera,
  }) {
    if (_disposed || !_built) {
      return;
    }

    final double safeDt = (deltaSeconds.isFinite && deltaSeconds > 0.0)
        ? math.min(deltaSeconds, GameConfig.maxFrameDeltaSeconds)
        : 0.0;

    _carRig?.syncFromVehicle(
      vehicleState,
      interpPos,
      interpRot,
      deltaSeconds: safeDt,
    );

    _camPos.setFrom(chaseCamera.position);
    _camTarget.setFrom(chaseCamera.target);
    camera
      ..position = _camPos
      ..target = _camTarget
      ..fovRadiansY = chaseCamera.fovRadiansY;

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
    _carRig = null;
    _sun = null;
    scene.dispose();
  }

  void _configureEnvironmentAndLighting(QualityProfile initialProfile) {
    final vm.Vector3 sunSkyDir = vm.Vector3(0.58, 0.36, -0.73)..normalize();
    final vm.Vector3 sunTravelDir = -sunSkyDir;

    final DirectionalLight sun = DirectionalLight(
      direction: sunTravelDir,
      intensity: 3.0,
      castsShadow: true,
      shadowStrength: initialProfile.shadowStrength,
      shadowCascadeCount: initialProfile.shadowCascadeCount,
      shadowMapResolution: initialProfile.shadowMapResolution,
      shadowMaxDistance: 64.0,
      shadowDepthBias: 0.02,
    )..setColor(_sunTint.toRgba());

    _sun = sun;
    scene.directionalLight = sun;
    scene.environment = EnvironmentMap.studio();
    scene.environmentIntensity = 0.88;
    scene.skybox = Skybox(
      GradientSkySource(
        zenithColor: _skyZenith.toLinearRgb(),
        horizonColor: _skyHorizon.toLinearRgb(),
        groundColor: _skyGround.toLinearRgb(),
        sunDirection: sunSkyDir,
        sunColor: _sunTint.toLinearRgb(),
      ),
    );
    scene.toneMapping = ToneMappingMode.pbrNeutral;
    scene.exposure = 1.05;
  }

  void _buildApronAndRings() {
    final PhysicallyBasedMaterial asphaltMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_asphaltColor.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.88;
    scene.root.add(
      Node(
        name: 'm1_asphalt_apron',
        mesh: Mesh(
          PlaneGeometry(width: _arenaSize, depth: _arenaSize),
          asphaltMaterial,
        ),
      ),
    );

    final PhysicallyBasedMaterial whiteRingMat = PhysicallyBasedMaterial()
      ..setBaseColor(_markingWhite.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.72;
    final PhysicallyBasedMaterial violetRingMat = PhysicallyBasedMaterial()
      ..setBaseColor(_accentViolet.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.45
      ..emissiveFactor = _accentViolet.toLinearRgba()
      ..emissiveStrength = 1.25;
    final PhysicallyBasedMaterial redRingMat = PhysicallyBasedMaterial()
      ..setBaseColor(_accentRed.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.45
      ..emissiveFactor = _accentRed.toLinearRgba()
      ..emissiveStrength = 1.35;

    final List<
      ({String name, double inner, double outer, PhysicallyBasedMaterial mat})
    >
    rings =
        <
          ({
            String name,
            double inner,
            double outer,
            PhysicallyBasedMaterial mat,
          })
        >[
          (name: 'm1_ring_20', inner: 19.82, outer: 20.18, mat: whiteRingMat),
          (name: 'm1_ring_38', inner: 37.72, outer: 38.28, mat: violetRingMat),
          (name: 'm1_ring_60', inner: 59.75, outer: 60.25, mat: whiteRingMat),
          (name: 'm1_ring_120', inner: 119.55, outer: 120.45, mat: redRingMat),
        ];

    for (final ring in rings) {
      scene.root.add(
        Node(
          name: ring.name,
          mesh: Mesh(
            RingGeometry(
              innerRadius: ring.inner,
              outerRadius: ring.outer,
              segments: 96,
            ),
            ring.mat,
          ),
        )..position = vm.Vector3(0.0, _markingPride, 0.0),
      );
    }
  }

  void _buildPaintedMarkings() {
    // Shared unit quad with white base material; per-instance linear RGBA tint
    // colors white stripes, dark checker squares, and red distance ticks.
    final PhysicallyBasedMaterial markingMat = PhysicallyBasedMaterial()
      ..setBaseColor(_whiteTint.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.72;
    final InstancedMesh markings = InstancedMesh(
      geometry: PlaneGeometry(),
      material: markingMat,
      cullInstances: true,
    );

    final vm.Vector4 whiteColor = _markingWhite.toLinearRgba();
    final vm.Vector4 darkColor = _markingDark.toLinearRgba();
    final vm.Vector4 redColor = _accentRed.toLinearRgba();
    final vm.Quaternion identityRot = vm.Quaternion.identity();
    final vm.Matrix4 mat = vm.Matrix4.identity();

    void addQuad(
      double x,
      double z,
      double width,
      double depth,
      vm.Vector4 color, {
      double yaw = 0.0,
    }) {
      final vm.Quaternion q = yaw == 0.0
          ? identityRot
          : vm.Quaternion.axisAngle(vm.Vector3(0.0, 1.0, 0.0), yaw);
      mat.setFromTranslationRotationScale(
        vm.Vector3(x, _markingPride, z),
        q,
        vm.Vector3(width, 1.0, depth),
      );
      markings.addInstance(mat, color: color);
    }

    // Main test straight sidelines from z = +104 to z = -152.
    const double straightCenterZ = -24.0;
    const double straightLength = 256.0;
    addQuad(-8.0, straightCenterZ, 0.28, straightLength, whiteColor);
    addQuad(8.0, straightCenterZ, 0.28, straightLength, whiteColor);

    // Subtle dashed centerline strobing for crisp speed feel.
    for (double z = 96.0; z >= -148.0; z -= 10.0) {
      addQuad(0.0, z, 0.22, 4.4, whiteColor);
    }

    // Distance tick bars across both shoulders every 25 m.
    for (double z = 100.0; z >= -150.0; z -= 25.0) {
      if (z.abs() < 1.0) continue;
      addQuad(-6.8, z, 1.8, 0.34, redColor);
      addQuad(6.8, z, 1.8, 0.34, redColor);
    }

    // Checkered start/finish line across the straight at z = -2.0.
    const double startZ = -2.0;
    const int cols = 16;
    const double tileSize = 1.0;
    for (int row = 0; row < 2; row++) {
      for (int col = 0; col < cols; col++) {
        final double x = (-cols * 0.5 + col + 0.5) * tileSize;
        final double z = startZ + (row - 0.5) * tileSize;
        final bool isWhite = (row + col).isEven;
        addQuad(x, z, tileSize, tileSize, isWhite ? whiteColor : darkColor);
      }
    }

    // Radial skidpad compass spokes for clear drift/yaw orientation.
    for (int i = 0; i < 8; i++) {
      final double angle = i * (math.pi * 0.25);
      // Skip straight-line Z spokes already covered by dashed centerline.
      if (i == 0 || i == 4) continue;
      final double sinA = math.sin(angle);
      final double cosA = math.cos(angle);
      const double midR = 49.0;
      addQuad(sinA * midR, cosA * midR, 0.22, 18.0, whiteColor, yaw: angle);
    }

    scene.root.add(
      Node(name: 'm1_painted_markings')
        ..addComponent(InstancedMeshComponent(markings)),
    );
  }

  void _buildKerbs() {
    final PhysicallyBasedMaterial kerbMat = PhysicallyBasedMaterial()
      ..setBaseColor(_whiteTint.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.68;
    final InstancedMesh kerbs = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3(1.15, 0.055, 3.6)),
      material: kerbMat,
      cullInstances: true,
    );

    final vm.Vector4 whiteColor = _markingWhite.toLinearRgba();
    final vm.Vector4 redColor = _accentRed.toLinearRgba();
    final vm.Quaternion identityRot = vm.Quaternion.identity();
    final vm.Vector3 unitScale = vm.Vector3.all(1.0);
    final vm.Matrix4 mat = vm.Matrix4.identity();

    // Alternating straight-edge kerbs along both sides of the test straight.
    int index = 0;
    for (double z = 96.0; z >= -144.0; z -= 3.7) {
      final vm.Vector4 color = index.isEven ? redColor : whiteColor;
      mat.setFromTranslationRotationScale(
        vm.Vector3(-8.85, 0.0275, z),
        identityRot,
        unitScale,
      );
      kerbs.addInstance(mat, color: color);

      mat.setFromTranslationRotationScale(
        vm.Vector3(8.85, 0.0275, z),
        identityRot,
        unitScale,
      );
      kerbs.addInstance(mat, color: color);
      index++;
    }

    // Outer skidpad kerb ring at r = 61.2 m (skipping straight intersections).
    const double kerbRadius = 61.2;
    const int segments = 72;
    for (int i = 0; i < segments; i++) {
      final double angle = (i / segments) * math.pi * 2.0;
      final double x = math.sin(angle) * kerbRadius;
      if (x.abs() < 10.6) continue;
      final double z = math.cos(angle) * kerbRadius;
      final vm.Quaternion yawQuat = vm.Quaternion.axisAngle(
        vm.Vector3(0.0, 1.0, 0.0),
        angle + math.pi * 0.5,
      );
      mat.setFromTranslationRotationScale(
        vm.Vector3(x, 0.0275, z),
        yawQuat,
        unitScale,
      );
      kerbs.addInstance(mat, color: i.isEven ? redColor : whiteColor);
    }

    scene.root.add(
      Node(name: 'm1_kerbs')..addComponent(InstancedMeshComponent(kerbs)),
    );
  }

  void _buildPerimeterProps() {
    final vm.Vector3 unitScale = vm.Vector3.all(1.0);
    final vm.Matrix4 mat = vm.Matrix4.identity();

    // Instanced outer arena barrier blocks forming a wide octagonal ring.
    final PhysicallyBasedMaterial barrierMat = PhysicallyBasedMaterial()
      ..setBaseColor(_whiteTint.toRgba())
      ..metallicFactor = 0.08
      ..roughnessFactor = 0.78;
    final InstancedMesh barriers = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3(7.4, 1.05, 0.85)),
      material: barrierMat,
      cullInstances: true,
    );

    final vm.Vector4 darkBarrier = _barrierDark.toLinearRgba();
    final vm.Vector4 altBarrier = _barrierAlt.toLinearRgba();
    final vm.Vector4 warnBarrier = _accentRed.toLinearRgba();

    const double barrierRadius = 158.0;
    const int barrierCount = 96;
    for (int i = 0; i < barrierCount; i++) {
      final double angle = (i / barrierCount) * math.pi * 2.0;
      final double x = math.sin(angle) * barrierRadius;
      final double z = math.cos(angle) * barrierRadius;
      final vm.Quaternion yawQuat = vm.Quaternion.axisAngle(
        vm.Vector3(0.0, 1.0, 0.0),
        angle,
      );
      mat.setFromTranslationRotationScale(
        vm.Vector3(x, 0.525, z),
        yawQuat,
        unitScale,
      );
      final vm.Vector4 tint = (i % 8 == 0)
          ? warnBarrier
          : i.isEven
          ? darkBarrier
          : altBarrier;
      barriers.addInstance(mat, color: tint);
    }

    scene.root.add(
      Node(name: 'm1_perimeter_barriers')
        ..addComponent(InstancedMeshComponent(barriers)),
    );

    // Instanced tall speed-reference pylons / light poles + emissive beacons.
    final PhysicallyBasedMaterial poleMat = PhysicallyBasedMaterial()
      ..setBaseColor(_poleMetal.toRgba())
      ..metallicFactor = 0.72
      ..roughnessFactor = 0.38;
    final InstancedMesh poles = InstancedMesh(
      geometry: CylinderGeometry(
        bottomRadius: 0.22,
        topRadius: 0.14,
        height: 11.0,
        radialSegments: 8,
      ),
      material: poleMat,
      cullInstances: true,
    );

    final PhysicallyBasedMaterial beaconMat = PhysicallyBasedMaterial()
      ..setBaseColor(_accentViolet.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.20
      ..emissiveFactor = _accentViolet.toLinearRgba()
      ..emissiveStrength = 2.6;
    final InstancedMesh beacons = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3(0.55, 1.25, 0.55)),
      material: beaconMat,
      cullInstances: true,
    );

    final vm.Quaternion identityRot = vm.Quaternion.identity();

    void addPylon(double x, double z) {
      mat.setFromTranslationRotationScale(
        vm.Vector3(x, 5.5, z),
        identityRot,
        unitScale,
      );
      poles.addInstance(mat);

      mat.setFromTranslationRotationScale(
        vm.Vector3(x, 11.4, z),
        identityRot,
        unitScale,
      );
      beacons.addInstance(mat);
    }

    // Sideline light pylons framing the test straight for high speed sensation.
    for (double z = 88.0; z >= -136.0; z -= 24.0) {
      addPylon(-16.0, z);
      addPylon(16.0, z);
    }

    // Outer perimeter ring pylons spaced every 15 degrees.
    const double pylonRingRadius = 126.0;
    const int ringPylons = 24;
    for (int i = 0; i < ringPylons; i++) {
      final double angle = (i / ringPylons) * math.pi * 2.0;
      addPylon(
        math.sin(angle) * pylonRingRadius,
        math.cos(angle) * pylonRingRadius,
      );
    }

    scene.root
      ..add(
        Node(name: 'm1_light_poles')
          ..addComponent(InstancedMeshComponent(poles)),
      )
      ..add(
        Node(name: 'm1_light_beacons')
          ..addComponent(InstancedMeshComponent(beacons)),
      );
  }

  void _buildStartGantry() {
    const double gantryZ = -2.0;
    final PhysicallyBasedMaterial gantryMat = PhysicallyBasedMaterial()
      ..setBaseColor(_gantryDark.toRgba())
      ..metallicFactor = 0.65
      ..roughnessFactor = 0.42;
    final PhysicallyBasedMaterial stripMat = PhysicallyBasedMaterial()
      ..setBaseColor(_accentRed.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.20
      ..emissiveFactor = _accentRed.toLinearRgba()
      ..emissiveStrength = 2.8;
    final PhysicallyBasedMaterial crownMat = PhysicallyBasedMaterial()
      ..setBaseColor(_accentViolet.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.20
      ..emissiveFactor = _accentViolet.toLinearRgba()
      ..emissiveStrength = 2.4;

    final Mesh towerMesh = Mesh(
      CuboidGeometry(vm.Vector3(0.9, 6.4, 1.1)),
      gantryMat,
    );
    scene.root
      ..add(
        Node(name: 'm1_gantry_tower_left', mesh: towerMesh)
          ..position = vm.Vector3(-11.4, 3.2, gantryZ),
      )
      ..add(
        Node(name: 'm1_gantry_tower_right', mesh: towerMesh)
          ..position = vm.Vector3(11.4, 3.2, gantryZ),
      )
      ..add(
        Node(
          name: 'm1_gantry_beam',
          mesh: Mesh(CuboidGeometry(vm.Vector3(24.0, 1.15, 1.35)), gantryMat),
        )..position = vm.Vector3(0.0, 6.75, gantryZ),
      )
      ..add(
        Node(
          name: 'm1_gantry_strip_lower',
          mesh: Mesh(CuboidGeometry(vm.Vector3(22.2, 0.16, 1.42)), stripMat),
        )..position = vm.Vector3(0.0, 6.32, gantryZ),
      )
      ..add(
        Node(
          name: 'm1_gantry_strip_upper',
          mesh: Mesh(CuboidGeometry(vm.Vector3(22.2, 0.16, 1.42)), crownMat),
        )..position = vm.Vector3(0.0, 7.18, gantryZ),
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
    // preserves the static shader cache and avoids hitches.
    final DirectionalLight? sun = _sun;
    if (sun != null) {
      sun.shadowStrength = profile.shadowStrength;
    }

    // Dim real-time headlight spot lights on Low tier to save fragment cost on
    // older Android 9 GLES GPUs.
    _carRig?.setHeadlightIntensity(
      profile.tier == ResolvedQuality.low ? 0.0 : 14.0,
    );
  }
}
