import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:apex_void/vehicle/vehicle.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// Procedural GT/hypercar 3D rig assembled from PBR primitives.
///
/// Uses right-handed coordinates (`+X` right, `+Y` up, `-Z` forward): the car
/// nose and headlights face `-Z`, while the rear wing, brake lightbar, and
/// nitro exhaust cones face `+Z`.
///
/// Assumes [root] sits at the vehicle center of gravity (`y = spec.cgHeight`
/// at rest, matching `VehicleState.position`). Each articulated wheel pivot is
/// positioned using the normalized suspension compression
/// `wheel.localOffset.y - spec.suspensionRestLength * (1.0 - wheel.compression)`.
class ProceduralCarRig {
  /// Constructs a complete car hierarchy scaled to [spec].
  ProceduralCarRig(VehicleSpec spec)
    : _wheelCount = 4,
      _suspensionRestLength = spec.suspensionRestLength,
      _basePrimary = Color(spec.primaryHex),
      root = Node(name: 'apex_car_root') {
    _buildMaterials(spec);
    _buildChassis(spec);
    _buildCanopy(spec);
    _buildRearWingAndDiffuser(spec);
    _buildLightsAndExhaust(spec);
    _buildWheels(spec);
  }

  static const Color _carbonColor = Color(0xFF120E1A);
  static const Color _glassColor = Color(0xFF140D22);
  static const Color _tyreColor = Color(0xFF181520);
  static const Color _rimColor = Color(0xFFC8C0DC);
  static const Color _spokeAccentColor = Color(0xFFC77DFF);
  static const Color _headlightColor = Color(0xFFEAF4FF);
  static const Color _brakeColor = Color(0xFFFF4D6D);
  static const Color _flameCoreColor = Color(0xFFD8F6FF);
  static const Color _flameOuterColor = Color(0xFFA855F7);

  static const double _brakeIdleEmission = 1.2;
  static const double _brakeReverseEmission = 2.8;
  static const double _brakeActiveEmission = 5.0;

  static const double _headlightRange = 28.0;
  static const double _headlightDefaultIntensity = 14.0;
  static const double _flameAnimSpeedRad = 36.0;

  /// Root transform node representing the vehicle body in world space.
  final Node root;

  final int _wheelCount;
  final double _suspensionRestLength;
  final Color _basePrimary;

  late final PhysicallyBasedMaterial _paintMaterial;
  late final PhysicallyBasedMaterial _carbonMaterial;
  late final PhysicallyBasedMaterial _glassMaterial;
  late final PhysicallyBasedMaterial _metalMaterial;
  late final PhysicallyBasedMaterial _headlightMaterial;
  late final PhysicallyBasedMaterial _brakeLightMaterial;
  late final PhysicallyBasedMaterial _flameCoreMaterial;
  late final PhysicallyBasedMaterial _flameOuterMaterial;
  late final PhysicallyBasedMaterial _tyreMaterial;
  late final PhysicallyBasedMaterial _rimMaterial;
  late final PhysicallyBasedMaterial _spokeMaterial;

  final List<Node> _wheelSteerPivots = <Node>[];
  final List<Node> _wheelSpinPivots = <Node>[];
  final List<Node> _flameRoots = <Node>[];
  final List<SpotLight> _headlights = <SpotLight>[];

  // Pre-allocated scratch math objects for zero-allocation syncFromVehicle().
  final vm.Vector3 _axisX = vm.Vector3(1.0, 0.0, 0.0);
  final vm.Vector3 _axisY = vm.Vector3(0.0, 1.0, 0.0);
  final vm.Vector3 _scratchWheelPos = vm.Vector3.zero();
  final vm.Quaternion _scratchSteerQuat = vm.Quaternion.identity();
  final vm.Quaternion _scratchSpinQuat = vm.Quaternion.identity();
  final vm.Vector3 _scratchFlameScale = vm.Vector3(1.0, 1.0, 1.0);

  double _boostBlend = 0.0;
  double _flamePhase = 0.0;
  double _brakeStrength = _brakeIdleEmission;

  /// Updates the body paint color and PBR response in place.
  void setPaintColor(
    Color color, {
    double metallic = 0.85,
    double roughness = 0.22,
  }) {
    _paintMaterial
      ..setBaseColor(color.toRgba())
      ..metallicFactor = metallic
      ..roughnessFactor = roughness;
  }

  /// Adjusts headlight spot intensity without toggling `castsShadow`.
  void setHeadlightIntensity(double intensity) {
    final double clamped = intensity.isFinite && intensity > 0.0
        ? intensity
        : 0.0;
    for (int i = 0; i < _headlights.length; i++) {
      _headlights[i].intensity = clamped;
    }
  }

  /// Synchronizes chassis pose, wheel steering/spin/compression, brake light
  /// glow, and nitro exhaust flame cones with zero heap allocations.
  void syncFromVehicle(
    VehicleState state,
    vm.Vector3 pos,
    vm.Quaternion rot, {
    double deltaSeconds = 1.0 / 60.0,
  }) {
    root
      ..position = pos
      ..rotation = rot;

    final int count = math.min(state.wheels.length, _wheelCount);
    for (int i = 0; i < count; i++) {
      final wheel = state.wheels[i];
      final double ext =
          _suspensionRestLength * (1.0 - wheel.compression.clamp(0.0, 1.0));
      _scratchWheelPos.setValues(
        wheel.localOffset.x,
        wheel.localOffset.y - ext,
        wheel.localOffset.z,
      );
      _wheelSteerPivots[i].position = _scratchWheelPos;

      _scratchSteerQuat.setAxisAngle(_axisY, wheel.steerAngleRad);
      _wheelSteerPivots[i].rotation = _scratchSteerQuat;

      // Positive wheel.spinAngleRad is forward motion (-Z); in right-handed
      // coordinates around +X, forward rolling (+Y -> -Z) is negative angle.
      _scratchSpinQuat.setAxisAngle(_axisX, -wheel.spinAngleRad);
      _wheelSpinPivots[i].rotation = _scratchSpinQuat;
    }

    final double safeDt = (deltaSeconds.isFinite && deltaSeconds > 0.0)
        ? math.min(deltaSeconds, 0.1)
        : (1.0 / 60.0);

    final double targetBrake = state.isBraking
        ? _brakeActiveEmission
        : state.isReversing
        ? _brakeReverseEmission
        : _brakeIdleEmission;
    if ((_brakeStrength - targetBrake).abs() > 0.001) {
      final double brakeAlpha = 1.0 - math.exp(-18.0 * safeDt);
      _brakeStrength += (targetBrake - _brakeStrength) * brakeAlpha;
      _brakeLightMaterial.emissiveStrength = _brakeStrength;
    }

    final double targetBoost = state.isBoosting ? 1.0 : 0.0;
    final double boostAlpha = 1.0 - math.exp(-14.0 * safeDt);
    _boostBlend += (targetBoost - _boostBlend) * boostAlpha;
    final bool showFlames = _boostBlend > 0.04;
    if (showFlames) {
      _flamePhase += _flameAnimSpeedRad * safeDt;
      final double flicker = 0.88 + 0.24 * math.sin(_flamePhase);
      final double radiusScale = (0.75 + 0.25 * _boostBlend) * flicker;
      final double lengthScale = (0.35 + 1.05 * _boostBlend) * flicker;
      _scratchFlameScale.setValues(radiusScale, radiusScale, lengthScale);
    }

    for (int i = 0; i < _flameRoots.length; i++) {
      final Node flameRoot = _flameRoots[i];
      flameRoot.visible = showFlames;
      if (showFlames) {
        flameRoot.scale = _scratchFlameScale;
      }
    }
  }

  void _buildMaterials(VehicleSpec spec) {
    _paintMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_basePrimary.toRgba())
      ..metallicFactor = 0.85
      ..roughnessFactor = 0.22;

    _carbonMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_carbonColor.toRgba())
      ..metallicFactor = 0.25
      ..roughnessFactor = 0.60;

    _glassMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_glassColor.toRgba())
      ..metallicFactor = 0.35
      ..roughnessFactor = 0.12;

    _metalMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_rimColor.toRgba())
      ..metallicFactor = 0.92
      ..roughnessFactor = 0.26;

    _headlightMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_headlightColor.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.20
      ..emissiveFactor = _headlightColor.toLinearRgba()
      ..emissiveStrength = 3.6;

    _brakeLightMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_brakeColor.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.20
      ..emissiveFactor = _brakeColor.toLinearRgba()
      ..emissiveStrength = _brakeIdleEmission;

    _flameCoreMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_flameCoreColor.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.15
      ..emissiveFactor = _flameCoreColor.toLinearRgba()
      ..emissiveStrength = 6.5;

    _flameOuterMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_flameOuterColor.toRgba())
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.25
      ..emissiveFactor = _flameOuterColor.toLinearRgba()
      ..emissiveStrength = 4.2;

    _tyreMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_tyreColor.toRgba())
      ..metallicFactor = 0.04
      ..roughnessFactor = 0.88;

    _rimMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_rimColor.toRgba())
      ..metallicFactor = 0.90
      ..roughnessFactor = 0.22;

    _spokeMaterial = PhysicallyBasedMaterial()
      ..setBaseColor(_spokeAccentColor.toRgba())
      ..metallicFactor = 0.65
      ..roughnessFactor = 0.28
      ..emissiveFactor = _spokeAccentColor.toLinearRgba()
      ..emissiveStrength = 0.65;
  }

  double _undertrayLocalY(VehicleSpec spec) {
    final double worldClearance = math.max(0.14, spec.wheelRadius * 0.46);
    return worldClearance - spec.cgHeight;
  }

  void _buildChassis(VehicleSpec spec) {
    final double l = spec.bodyLength;
    final double w = spec.bodyWidth;
    final double h = spec.bodyHeight;
    final double rw = spec.wheelRadius;
    final double wb = spec.wheelbase;

    final double undertrayY = _undertrayLocalY(spec);

    // Carbon floor pan undertray.
    root.add(
      Node(
        name: 'car_undertray',
        mesh: Mesh(
          CuboidGeometry(vm.Vector3(w * 0.94, h * 0.08, l * 0.90)),
          _carbonMaterial,
        ),
      )..position = vm.Vector3(0.0, undertrayY + h * 0.04, 0.0),
    );

    // Front carbon splitter protruding forward (-Z).
    root.add(
      Node(
        name: 'car_front_splitter',
        mesh: Mesh(
          CuboidGeometry(vm.Vector3(w * 1.02, h * 0.04, l * 0.14)),
          _carbonMaterial,
        ),
      )..position = vm.Vector3(0.0, undertrayY + h * 0.025, -l * 0.44),
    );

    // Side corner dive-plane winglets at the nose.
    final Mesh wingletMesh = Mesh(
      CuboidGeometry(vm.Vector3(0.03, h * 0.10, l * 0.08)),
      _carbonMaterial,
    );
    root
      ..add(
        Node(name: 'car_canard_left', mesh: wingletMesh)
          ..position = vm.Vector3(-w * 0.495, undertrayY + h * 0.09, -l * 0.45),
      )
      ..add(
        Node(name: 'car_canard_right', mesh: wingletMesh)
          ..position = vm.Vector3(w * 0.495, undertrayY + h * 0.09, -l * 0.45),
      );

    // Main central chassis tub (painted).
    root.add(
      Node(
        name: 'car_tub',
        mesh: Mesh(
          CuboidGeometry(vm.Vector3(w * 0.82, h * 0.29, l * 0.56)),
          _paintMaterial,
        ),
      )..position = vm.Vector3(0.0, undertrayY + h * 0.215, l * 0.02),
    );

    // Sculpted nose wedge facing -Z (WedgeGeometry rises from -Z to +Z).
    root.add(
      Node(
        name: 'car_nose_wedge',
        mesh: Mesh(
          WedgeGeometry(vm.Vector3(w * 0.82, h * 0.21, l * 0.23)),
          _paintMaterial,
        ),
      )..position = vm.Vector3(0.0, undertrayY + h * 0.095, -l * 0.375),
    );

    // Lower front bumper backing behind the nose wedge.
    root.add(
      Node(
        name: 'car_nose_base',
        mesh: Mesh(
          CuboidGeometry(vm.Vector3(w * 0.82, h * 0.09, l * 0.22)),
          _paintMaterial,
        ),
      )..position = vm.Vector3(0.0, undertrayY + h * 0.11, -l * 0.37),
    );

    // Dark front radiator intake grille on the -Z nose face.
    root.add(
      Node(
        name: 'car_front_grille',
        mesh: Mesh(
          CuboidGeometry(vm.Vector3(w * 0.56, h * 0.085, 0.04)),
          _carbonMaterial,
        ),
      )..position = vm.Vector3(0.0, undertrayY + h * 0.10, -l * 0.475),
    );

    // Rear engine bay deck (painted).
    root.add(
      Node(
        name: 'car_rear_deck',
        mesh: Mesh(
          CuboidGeometry(vm.Vector3(w * 0.86, h * 0.31, l * 0.31)),
          _paintMaterial,
        ),
      )..position = vm.Vector3(0.0, undertrayY + h * 0.255, l * 0.31),
    );

    // Side skirts and dark recessed aero intake blades.
    final Mesh skirtMesh = Mesh(
      CuboidGeometry(vm.Vector3(w * 0.12, h * 0.17, l * 0.44)),
      _paintMaterial,
    );
    final Mesh intakeMesh = Mesh(
      CuboidGeometry(vm.Vector3(w * 0.06, h * 0.15, l * 0.20)),
      _carbonMaterial,
    );
    root
      ..add(
        Node(name: 'car_skirt_left', mesh: skirtMesh)
          ..position = vm.Vector3(-w * 0.44, undertrayY + h * 0.145, 0.0),
      )
      ..add(
        Node(name: 'car_skirt_right', mesh: skirtMesh)
          ..position = vm.Vector3(w * 0.44, undertrayY + h * 0.145, 0.0),
      )
      ..add(
        Node(name: 'car_intake_left', mesh: intakeMesh)
          ..position = vm.Vector3(-w * 0.42, undertrayY + h * 0.24, l * 0.06),
      )
      ..add(
        Node(name: 'car_intake_right', mesh: intakeMesh)
          ..position = vm.Vector3(w * 0.42, undertrayY + h * 0.24, l * 0.06),
      );

    // Flared GT wheel arch fenders over front and rear axles.
    final Mesh frontFenderMesh = Mesh(
      CuboidGeometry(vm.Vector3(w * 0.18, h * 0.15, rw * 2.15)),
      _paintMaterial,
    );
    final Mesh rearFenderMesh = Mesh(
      CuboidGeometry(vm.Vector3(w * 0.20, h * 0.19, rw * 2.35)),
      _paintMaterial,
    );
    final double frontAxleZ = -wb * 0.5;
    final double rearAxleZ = wb * 0.5;

    root
      ..add(
        Node(name: 'car_fender_fl', mesh: frontFenderMesh)
          ..position = vm.Vector3(
            -w * 0.415,
            undertrayY + h * 0.275,
            frontAxleZ,
          ),
      )
      ..add(
        Node(
          name: 'car_fender_fr',
          mesh: frontFenderMesh,
        )..position = vm.Vector3(w * 0.415, undertrayY + h * 0.275, frontAxleZ),
      )
      ..add(
        Node(name: 'car_fender_rl', mesh: rearFenderMesh)
          ..position = vm.Vector3(-w * 0.43, undertrayY + h * 0.315, rearAxleZ),
      )
      ..add(
        Node(name: 'car_fender_rr', mesh: rearFenderMesh)
          ..position = vm.Vector3(w * 0.43, undertrayY + h * 0.315, rearAxleZ),
      );
  }

  void _buildCanopy(VehicleSpec spec) {
    final double l = spec.bodyLength;
    final double w = spec.bodyWidth;
    final double h = spec.bodyHeight;
    final double undertrayY = _undertrayLocalY(spec);
    final double beltY = undertrayY + h * 0.36;

    // Raked front windshield facing -Z.
    root.add(
      Node(
        name: 'car_windshield',
        mesh: Mesh(
          WedgeGeometry(vm.Vector3(w * 0.68, h * 0.34, l * 0.23)),
          _glassMaterial,
        ),
      )..position = vm.Vector3(0.0, beltY, -l * 0.145),
    );

    // Tinted side-glass cabin core.
    root.add(
      Node(
        name: 'car_cockpit_core',
        mesh: Mesh(
          CuboidGeometry(vm.Vector3(w * 0.67, h * 0.34, l * 0.22)),
          _glassMaterial,
        ),
      )..position = vm.Vector3(0.0, beltY + h * 0.17, l * 0.08),
    );

    // Fastback rear window sloping down toward +Z.
    final vm.Quaternion rearFlip = vm.Quaternion.axisAngle(
      vm.Vector3(0.0, 1.0, 0.0),
      math.pi,
    );
    root.add(
      Node(
          name: 'car_rear_glass',
          mesh: Mesh(
            WedgeGeometry(vm.Vector3(w * 0.64, h * 0.29, l * 0.24)),
            _glassMaterial,
          ),
        )
        ..position = vm.Vector3(0.0, beltY + h * 0.05, l * 0.31)
        ..rotation = rearFlip,
    );

    // Sleek painted roof cap sitting flush atop the cockpit glass.
    root.add(
      Node(
        name: 'car_roof_cap',
        mesh: Mesh(
          CuboidGeometry(vm.Vector3(w * 0.60, h * 0.045, l * 0.21)),
          _paintMaterial,
        ),
      )..position = vm.Vector3(0.0, beltY + h * 0.355, l * 0.08),
    );
  }

  void _buildRearWingAndDiffuser(VehicleSpec spec) {
    final double l = spec.bodyLength;
    final double w = spec.bodyWidth;
    final double h = spec.bodyHeight;
    final double undertrayY = _undertrayLocalY(spec);

    // Rear GT wing blade pitched for downforce (trailing edge higher at +Z).
    final vm.Quaternion wingPitch = vm.Quaternion.axisAngle(
      vm.Vector3(1.0, 0.0, 0.0),
      0.16,
    );
    root.add(
      Node(
          name: 'car_rear_wing_blade',
          mesh: Mesh(
            CuboidGeometry(vm.Vector3(w * 0.98, h * 0.04, l * 0.11)),
            _carbonMaterial,
          ),
        )
        ..position = vm.Vector3(0.0, undertrayY + h * 0.68, l * 0.44)
        ..rotation = wingPitch,
    );

    // Wing endplates painted to tie into the livery.
    final Mesh endplateMesh = Mesh(
      CuboidGeometry(vm.Vector3(0.028, h * 0.15, l * 0.15)),
      _paintMaterial,
    );
    root
      ..add(
        Node(name: 'car_wing_endplate_left', mesh: endplateMesh)
          ..position = vm.Vector3(-w * 0.495, undertrayY + h * 0.67, l * 0.44),
      )
      ..add(
        Node(name: 'car_wing_endplate_right', mesh: endplateMesh)
          ..position = vm.Vector3(w * 0.495, undertrayY + h * 0.67, l * 0.44),
      );

    // Dual upright wing pylons anchored on the rear deck.
    final Mesh pylonMesh = Mesh(
      CuboidGeometry(vm.Vector3(0.045, h * 0.29, l * 0.075)),
      _carbonMaterial,
    );
    root
      ..add(
        Node(name: 'car_wing_pylon_left', mesh: pylonMesh)
          ..position = vm.Vector3(-w * 0.22, undertrayY + h * 0.52, l * 0.40),
      )
      ..add(
        Node(name: 'car_wing_pylon_right', mesh: pylonMesh)
          ..position = vm.Vector3(w * 0.22, undertrayY + h * 0.52, l * 0.40),
      );

    // Rear lower diffuser and three vertical aero strakes.
    root.add(
      Node(
        name: 'car_rear_diffuser',
        mesh: Mesh(
          CuboidGeometry(vm.Vector3(w * 0.78, h * 0.14, l * 0.08)),
          _carbonMaterial,
        ),
      )..position = vm.Vector3(0.0, undertrayY + h * 0.085, l * 0.445),
    );

    final Mesh strakeMesh = Mesh(
      CuboidGeometry(vm.Vector3(0.025, h * 0.12, l * 0.06)),
      _carbonMaterial,
    );
    for (int i = -1; i <= 1; i++) {
      root.add(
        Node(name: 'car_diffuser_strake_$i', mesh: strakeMesh)
          ..position = vm.Vector3(
            i * w * 0.20,
            undertrayY + h * 0.07,
            l * 0.475,
          ),
      );
    }

    // Twin metallic exhaust pipes protruding along +Z.
    final vm.Quaternion exhaustRot = vm.Quaternion.axisAngle(
      vm.Vector3(1.0, 0.0, 0.0),
      math.pi * 0.5,
    );
    final Mesh exhaustMesh = Mesh(
      CylinderGeometry(
        bottomRadius: 0.056,
        topRadius: 0.056,
        height: 0.16,
        radialSegments: 16,
      ),
      _metalMaterial,
    );
    root
      ..add(
        Node(name: 'car_exhaust_left', mesh: exhaustMesh)
          ..position = vm.Vector3(-w * 0.16, undertrayY + h * 0.16, l * 0.465)
          ..rotation = exhaustRot,
      )
      ..add(
        Node(name: 'car_exhaust_right', mesh: exhaustMesh)
          ..position = vm.Vector3(w * 0.16, undertrayY + h * 0.16, l * 0.465)
          ..rotation = exhaustRot,
      );
  }

  void _buildLightsAndExhaust(VehicleSpec spec) {
    final double l = spec.bodyLength;
    final double w = spec.bodyWidth;
    final double h = spec.bodyHeight;
    final double undertrayY = _undertrayLocalY(spec);

    // Front LED headlight strips hugging the nose lip facing -Z.
    final Mesh headlightBlade = Mesh(
      CuboidGeometry(vm.Vector3(w * 0.24, h * 0.028, 0.045)),
      _headlightMaterial,
    );
    root
      ..add(
        Node(
          name: 'car_headlight_left',
          mesh: headlightBlade,
        )..position = vm.Vector3(-w * 0.28, undertrayY + h * 0.132, -l * 0.465),
      )
      ..add(
        Node(name: 'car_headlight_right', mesh: headlightBlade)
          ..position = vm.Vector3(w * 0.28, undertrayY + h * 0.132, -l * 0.465),
      )
      ..add(
        Node(
          name: 'car_headlight_drl',
          mesh: Mesh(
            CuboidGeometry(vm.Vector3(w * 0.42, h * 0.014, 0.028)),
            _headlightMaterial,
          ),
        )..position = vm.Vector3(0.0, undertrayY + h * 0.125, -l * 0.478),
      );

    // Two lightweight forward-aimed spot lights (castsShadow = false for GLES).
    final vm.Vector3 beamDir = vm.Vector3(0.0, -0.14, -1.0)..normalize();
    for (int side = -1; side <= 1; side += 2) {
      final SpotLight spot = SpotLight(
        intensity: _headlightDefaultIntensity,
        range: _headlightRange,
        direction: beamDir,
        innerConeAngle: 0.20,
        outerConeAngle: 0.50,
      )..setColor(_headlightColor.toRgba());
      _headlights.add(spot);

      final Node spotNode =
          Node(name: side < 0 ? 'car_spot_left' : 'car_spot_right')
            ..position = vm.Vector3(
              side * w * 0.29,
              undertrayY + h * 0.22,
              -l * 0.50,
            );
      spotNode.addComponent(SpotLightComponent(spot));
      root.add(spotNode);
    }

    // Rear full-width emissive brake lightbar facing +Z (proud of rear deck).
    root.add(
      Node(
        name: 'car_brake_lightbar',
        mesh: Mesh(
          CuboidGeometry(vm.Vector3(w * 0.84, h * 0.042, 0.04)),
          _brakeLightMaterial,
        ),
      )..position = vm.Vector3(0.0, undertrayY + h * 0.34, l * 0.465),
    );

    final Mesh brakeTickMesh = Mesh(
      CuboidGeometry(vm.Vector3(0.042, h * 0.095, 0.04)),
      _brakeLightMaterial,
    );
    root
      ..add(
        Node(name: 'car_brake_tick_left', mesh: brakeTickMesh)
          ..position = vm.Vector3(-w * 0.40, undertrayY + h * 0.34, l * 0.465),
      )
      ..add(
        Node(name: 'car_brake_tick_right', mesh: brakeTickMesh)
          ..position = vm.Vector3(w * 0.40, undertrayY + h * 0.34, l * 0.465),
      );

    // Twin nitro exhaust flame cones (tip points toward +Z after +pi/2 around X).
    final vm.Quaternion coneRot = vm.Quaternion.axisAngle(
      vm.Vector3(1.0, 0.0, 0.0),
      math.pi * 0.5,
    );
    const double outerLength = 0.85;
    const double coreLength = 0.52;
    final Mesh outerConeMesh = Mesh(
      CylinderGeometry(
        bottomRadius: 0.082,
        topRadius: 0.0,
        height: outerLength,
        radialSegments: 12,
        bottomCap: false,
      ),
      _flameOuterMaterial,
    );
    final Mesh coreConeMesh = Mesh(
      CylinderGeometry(
        bottomRadius: 0.048,
        topRadius: 0.0,
        height: coreLength,
        radialSegments: 10,
        bottomCap: false,
      ),
      _flameCoreMaterial,
    );

    for (int side = -1; side <= 1; side += 2) {
      final Node flameRoot =
          Node(name: side < 0 ? 'car_flame_left' : 'car_flame_right')
            ..position = vm.Vector3(
              side * w * 0.16,
              undertrayY + h * 0.16,
              l * 0.465 + 0.07,
            )
            ..visible = false;

      flameRoot
        ..add(
          Node(name: 'flame_outer', mesh: outerConeMesh)
            ..position = vm.Vector3(0.0, 0.0, outerLength * 0.5)
            ..rotation = coneRot,
        )
        ..add(
          Node(name: 'flame_core', mesh: coreConeMesh)
            ..position = vm.Vector3(0.0, 0.0, coreLength * 0.5)
            ..rotation = coneRot,
        );

      _flameRoots.add(flameRoot);
      root.add(flameRoot);
    }
  }

  void _buildWheels(VehicleSpec spec) {
    final double r = spec.wheelRadius;
    final double tyreWidth = math.max(0.22, spec.trackWidth * 0.16);
    final double halfTrack = spec.trackWidth * 0.5;
    final double halfBase = spec.wheelbase * 0.5;

    // Rotate CylinderGeometry (default Y-axis) by +pi/2 around Z so axle is X.
    final vm.Quaternion axleRot = vm.Quaternion.axisAngle(
      vm.Vector3(0.0, 0.0, 1.0),
      math.pi * 0.5,
    );

    final Mesh tyreMesh = Mesh(
      CylinderGeometry(
        bottomRadius: r,
        topRadius: r,
        height: tyreWidth,
        radialSegments: 24,
      ),
      _tyreMaterial,
    );
    final Mesh rimMesh = Mesh(
      CylinderGeometry(
        bottomRadius: r * 0.66,
        topRadius: r * 0.66,
        height: tyreWidth + 0.012,
        radialSegments: 20,
      ),
      _rimMaterial,
    );
    final Mesh hubMesh = Mesh(
      CylinderGeometry(
        bottomRadius: r * 0.21,
        topRadius: r * 0.21,
        height: tyreWidth + 0.028,
        radialSegments: 12,
      ),
      _carbonMaterial,
    );
    final Mesh spokeBarMesh = Mesh(
      CuboidGeometry(vm.Vector3(tyreWidth + 0.022, r * 1.18, r * 0.14)),
      _spokeMaterial,
    );
    final vm.Quaternion crossRot = vm.Quaternion.axisAngle(
      vm.Vector3(1.0, 0.0, 0.0),
      math.pi * 0.5,
    );

    // Resting wheel hub height in CG-local space (matches wheelRadius - cgHeight).
    final double restHubY = r - spec.cgHeight;
    final List<vm.Vector3> defaultOffsets = <vm.Vector3>[
      vm.Vector3(-halfTrack, restHubY, -halfBase), // FL
      vm.Vector3(halfTrack, restHubY, -halfBase), // FR
      vm.Vector3(-halfTrack, restHubY, halfBase), // RL
      vm.Vector3(halfTrack, restHubY, halfBase), // RR
    ];
    const List<String> names = <String>['fl', 'fr', 'rl', 'rr'];

    for (int i = 0; i < _wheelCount; i++) {
      final Node steerPivot = Node(name: 'car_wheel_steer_${names[i]}')
        ..position = defaultOffsets[i];
      final Node spinPivot = Node(name: 'car_wheel_spin_${names[i]}');

      spinPivot
        ..add(
          Node(name: 'tyre_${names[i]}', mesh: tyreMesh)..rotation = axleRot,
        )
        ..add(Node(name: 'rim_${names[i]}', mesh: rimMesh)..rotation = axleRot)
        ..add(Node(name: 'hub_${names[i]}', mesh: hubMesh)..rotation = axleRot)
        ..add(Node(name: 'spoke_a_${names[i]}', mesh: spokeBarMesh))
        ..add(
          Node(name: 'spoke_b_${names[i]}', mesh: spokeBarMesh)
            ..rotation = crossRot,
        );

      steerPivot.add(spinPivot);
      root.add(steerPivot);

      _wheelSteerPivots.add(steerPivot);
      _wheelSpinPivots.add(spinPivot);
    }
  }
}
