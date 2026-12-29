import 'dart:async';

import 'package:apex_void/core/core.dart';
import 'package:apex_void/render/render.dart';
import 'package:apex_void/ui/screens/m0_cube_screen.dart';
import 'package:apex_void/ui/screens/unsupported_device_screen.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/ui/widgets/apex_button.dart';
import 'package:apex_void/ui/widgets/speed_hud.dart';
import 'package:apex_void/ui/widgets/touch_controls.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart' show Scene, SceneView;
import 'package:vector_math/vector_math.dart' as vm;

/// Primary M1 driving screen coupling [M1TestTrackScene], [VehiclePhysics],
/// [ChaseCamera], multi-touch racing controls, and throttled telemetry HUD.
class M1DriveScreen extends StatefulWidget {
  const M1DriveScreen({super.key});

  @override
  State<M1DriveScreen> createState() => _M1DriveScreenState();
}

class _M1DriveScreenState extends State<M1DriveScreen> {
  static const Duration _hudInterval = Duration(milliseconds: 60);

  static const List<ApexSegmentOption<QualityPreference>> _qualityOptions =
      <ApexSegmentOption<QualityPreference>>[
        ApexSegmentOption<QualityPreference>(
          value: QualityPreference.auto,
          label: 'AUTO',
        ),
        ApexSegmentOption<QualityPreference>(
          value: QualityPreference.low,
          label: 'LOW',
        ),
        ApexSegmentOption<QualityPreference>(
          value: QualityPreference.medium,
          label: 'MED',
        ),
        ApexSegmentOption<QualityPreference>(
          value: QualityPreference.high,
          label: 'HIGH',
        ),
      ];

  final M1TestTrackScene _trackScene = M1TestTrackScene();
  final VehiclePhysics _physics = VehiclePhysics(spec: VehicleSpec.phantom);
  final FlatPlaneSurfaceSampler _surface = const FlatPlaneSurfaceSampler();
  final FixedTimestep _timestep = FixedTimestep();
  final VehicleInput _touchInput = VehicleInput();
  final VehicleInput _stepInput = VehicleInput();
  final VehicleAssists _assists = VehicleAssists();
  final ChaseCamera _chaseCamera = ChaseCamera();

  final vm.Vector3 _spawnPos = vm.Vector3(
    0.0,
    VehicleSpec.phantom.cgHeight,
    0.0,
  );
  final vm.Vector3 _interpPos = vm.Vector3.zero();
  final vm.Quaternion _interpRot = vm.Quaternion.identity();

  final ValueNotifier<int> _hudTick = ValueNotifier<int>(0);
  final ValueNotifier<double> _nitroFuel = ValueNotifier<double>(1.0);
  final FocusNode _focusNode = FocusNode(debugLabel: 'M1DriveKeyboard');

  // Hardware keyboard states merged non-destructively with touch input.
  bool _keyLeft = false;
  bool _keyRight = false;
  bool _keyGas = false;
  bool _keyBrake = false;
  bool _keyHandbrake = false;
  bool _keyNitro = false;
  bool _pendingShiftUp = false;
  bool _pendingShiftDown = false;
  bool _pendingReset = false;

  Timer? _hudTimer;
  Object? _initError;
  bool _sceneReady = false;
  bool _paused = false;
  bool _statsVisible = false;

  @override
  void initState() {
    super.initState();
    _physics.reset(_spawnPos, 0.0);
    _chaseCamera.snapToTarget(_physics.state);
    _nitroFuel.value = _physics.state.nitroFuel;

    _hudTimer = Timer.periodic(_hudInterval, (_) {
      if (_sceneReady && _initError == null && !_paused) {
        _nitroFuel.value = _physics.state.nitroFuel;
        _hudTick.value++;
      }
    });

    unawaited(_initializeScene());
  }

  Future<void> _initializeScene() async {
    if (_initError != null || _sceneReady) {
      if (mounted) {
        setState(() {
          _initError = null;
        });
      }
    }

    try {
      await Scene.initializeStaticResources().timeout(
        const Duration(seconds: 6),
        onTimeout: () {
          throw TimeoutException(
            'Flutter GPU (Impeller) did not respond within 6s. '
            'Android 9 (API 28) falls back to Skia without Vulkan.',
          );
        },
      );
      if (!mounted) return;
      if (!_trackScene.isBuilt) {
        _trackScene.buildScene(VehicleSpec.phantom);
      }
      _physics.reset(_spawnPos, 0.0);
      _physics.state.computeInterpolated(1.0, _interpPos, _interpRot);
      _chaseCamera.snapToTarget(_physics.state);
      _nitroFuel.value = _physics.state.nitroFuel;
      setState(() {
        _initError = null;
        _sceneReady = true;
      });
      _focusNode.requestFocus();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _initError = error;
        _sceneReady = false;
      });
    }
  }

  void _handleTick(Duration elapsed, double deltaSeconds) {
    if (!_sceneReady || _initError != null) {
      return;
    }

    if (_paused) {
      _trackScene.syncFrame(
        deltaSeconds: deltaSeconds,
        vehicleState: _physics.state,
        interpPos: _interpPos,
        interpRot: _interpRot,
        chaseCamera: _chaseCamera,
      );
      return;
    }

    if (_pendingReset || _touchInput.resetPressed) {
      _performReset();
    }

    _mergeInputs();

    final alpha = _timestep.step(deltaSeconds, (double fixedDt) {
      _physics.step(fixedDt, _stepInput, _assists, _surface);
      _stepInput.shiftUp = false;
      _stepInput.shiftDown = false;
    });

    _physics.state.computeInterpolated(alpha, _interpPos, _interpRot);
    _chaseCamera.update(deltaSeconds, _physics.state);
    _trackScene.syncFrame(
      deltaSeconds: deltaSeconds,
      vehicleState: _physics.state,
      interpPos: _interpPos,
      interpRot: _interpRot,
      chaseCamera: _chaseCamera,
    );
  }

  void _mergeInputs() {
    double steer = _touchInput.steer;
    if (_keyLeft != _keyRight) {
      steer = _keyLeft ? -1.0 : 1.0;
    }

    final throttle = _keyGas ? 1.0 : _touchInput.throttle;
    final brake = _keyBrake ? 1.0 : _touchInput.brake;

    _stepInput.steer = steer;
    _stepInput.throttle = throttle;
    _stepInput.brake = brake;
    _stepInput.handbrake = _keyHandbrake || _touchInput.handbrake;
    _stepInput.nitro = _keyNitro || _touchInput.nitro;
    _stepInput.shiftUp =
        _stepInput.shiftUp || _pendingShiftUp || _touchInput.shiftUp;
    _stepInput.shiftDown =
        _stepInput.shiftDown || _pendingShiftDown || _touchInput.shiftDown;
    _stepInput.resetPressed = false;

    _pendingShiftUp = false;
    _pendingShiftDown = false;
    _touchInput.shiftUp = false;
    _touchInput.shiftDown = false;
  }

  void _performReset() {
    _pendingReset = false;
    _touchInput.resetPressed = false;
    _touchInput.shiftUp = false;
    _touchInput.shiftDown = false;
    _stepInput.shiftUp = false;
    _stepInput.shiftDown = false;
    _pendingShiftUp = false;
    _pendingShiftDown = false;
    _timestep.reset();
    _physics.reset(_spawnPos, 0.0);
    _physics.state.computeInterpolated(1.0, _interpPos, _interpRot);
    _chaseCamera.snapToTarget(_physics.state);
    _nitroFuel.value = _physics.state.nitroFuel;
    _hudTick.value++;
  }

  void _clearKeyboardInputs() {
    _keyLeft = false;
    _keyRight = false;
    _keyGas = false;
    _keyBrake = false;
    _keyHandbrake = false;
    _keyNitro = false;
    _pendingShiftUp = false;
    _pendingShiftDown = false;
    _pendingReset = false;
  }

  void _handleKeyEvent(KeyEvent event) {
    final key = event.logicalKey;
    final isDown = event is KeyDownEvent;
    final isUp = event is KeyUpEvent;
    if (!isDown && !isUp) {
      return;
    }

    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.keyP) {
      if (isDown) {
        _togglePause();
      }
      return;
    }

    if (key == LogicalKeyboardKey.keyC && isDown) {
      _cycleCamera();
      return;
    }

    if (key == LogicalKeyboardKey.keyR && isDown) {
      _pendingReset = true;
      return;
    }

    if (key == LogicalKeyboardKey.keyE && isDown) {
      _pendingShiftUp = true;
      return;
    }

    if (key == LogicalKeyboardKey.keyQ && isDown) {
      _pendingShiftDown = true;
      return;
    }

    final pressed = isDown;
    if (key == LogicalKeyboardKey.keyA || key == LogicalKeyboardKey.arrowLeft) {
      _keyLeft = pressed;
    } else if (key == LogicalKeyboardKey.keyD ||
        key == LogicalKeyboardKey.arrowRight) {
      _keyRight = pressed;
    } else if (key == LogicalKeyboardKey.keyW ||
        key == LogicalKeyboardKey.arrowUp) {
      _keyGas = pressed;
    } else if (key == LogicalKeyboardKey.keyS ||
        key == LogicalKeyboardKey.arrowDown) {
      _keyBrake = pressed;
    } else if (key == LogicalKeyboardKey.space) {
      _keyHandbrake = pressed;
    } else if (key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight) {
      _keyNitro = pressed;
    }
  }

  void _cycleCamera() {
    setState(() {
      _chaseCamera.cycleMode();
    });
    _hudTick.value++;
  }

  void _togglePause() {
    setState(() {
      _paused = !_paused;
      if (_paused) {
        _touchInput.clear();
        _clearKeyboardInputs();
      }
    });
    if (!_paused) {
      _focusNode.requestFocus();
    }
    _hudTick.value++;
  }

  void _toggleStats() {
    setState(() {
      _statsVisible = !_statsVisible;
    });
    if (_statsVisible) {
      _hudTick.value++;
    }
  }

  void _handleQualityChanged(QualityPreference preference) {
    setState(() {
      _trackScene.applyQuality(preference);
    });
    _hudTick.value++;
  }

  void _handleResetFromUi() {
    _performReset();
    if (_paused) {
      setState(() {
        _paused = false;
      });
      _focusNode.requestFocus();
    }
  }

  void _openM0CubeScreen() {
    if (!_paused) {
      setState(() {
        _paused = true;
        _touchInput.clear();
        _clearKeyboardInputs();
      });
    }
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => const M0CubeScreen(),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _hudTimer?.cancel();
    _hudTick.dispose();
    _nitroFuel.dispose();
    _focusNode.dispose();
    _trackScene.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_initError != null) {
      return UnsupportedDeviceScreen(
        error: _initError!,
        onRetry: _initializeScene,
      );
    }

    return Scaffold(
      backgroundColor: ApexColors.voidBg,
      body: KeyboardListener(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (_sceneReady)
              SceneView(
                _trackScene.scene,
                camera: _trackScene.camera,
                onTick: _handleTick,
                loadingBuilder: (BuildContext context, double progress) =>
                    _TrackLoadingView(progress: progress),
                errorBuilder:
                    (BuildContext context, Object error, VoidCallback retry) =>
                        UnsupportedDeviceScreen(
                          error: error,
                          onRetry: () {
                            retry();
                            unawaited(_initializeScene());
                          },
                        ),
              )
            else
              const _TrackLoadingView(progress: 0),
            if (_sceneReady) ...<Widget>[
              SpeedHud(
                hudTick: _hudTick,
                vehicleState: _physics.state,
                vehicleName: VehicleSpec.phantom.name,
                cameraMode: _chaseCamera.mode,
                metrics: _trackScene.metrics,
                resolvedQuality: _trackScene.resolvedQuality,
                statsVisible: _statsVisible,
                redlineRpm: VehicleSpec.phantom.redlineRpm,
                maxRpm: VehicleSpec.phantom.maxRpm,
                onCycleCamera: _cycleCamera,
                onReset: _handleResetFromUi,
                onPause: _togglePause,
                onToggleStats: _toggleStats,
              ),
              TouchControls(
                input: _touchInput,
                autoGearbox: _assists.autoGearbox,
                nitroFuelListenable: _nitroFuel,
                enabled: !_paused,
              ),
              if (_paused)
                _PauseOverlay(
                  qualityPreference: _trackScene.qualityPreference,
                  resolvedQuality: _trackScene.resolvedQuality,
                  assists: _assists,
                  onResume: _togglePause,
                  onResetCar: _handleResetFromUi,
                  onQualityChanged: _handleQualityChanged,
                  onAssistChanged: (VoidCallback mutate) {
                    setState(mutate);
                  },
                  onOpenM0Cube: _openM0CubeScreen,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PauseOverlay extends StatelessWidget {
  const _PauseOverlay({
    required this.qualityPreference,
    required this.resolvedQuality,
    required this.assists,
    required this.onResume,
    required this.onResetCar,
    required this.onQualityChanged,
    required this.onAssistChanged,
    required this.onOpenM0Cube,
  });

  static const List<ApexSegmentOption<QualityPreference>> _qualityOptions =
      _M1DriveScreenState._qualityOptions;

  final QualityPreference qualityPreference;
  final ResolvedQuality resolvedQuality;
  final VehicleAssists assists;
  final VoidCallback onResume;
  final VoidCallback onResetCar;
  final ValueChanged<QualityPreference> onQualityChanged;
  final ValueChanged<VoidCallback> onAssistChanged;
  final VoidCallback onOpenM0Cube;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: ApexColors.voidBg.withValues(alpha: 0.72),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Container(
            width: 500,
            decoration: ApexMetrics.panelDecoration(
              color: ApexColors.surface,
              borderColor: ApexColors.borderBright,
              cut: ApexMetrics.cutLarge,
            ),
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('PAUSED', style: ApexTextStyles.displayTitle),
                        SizedBox(height: 2),
                        Text(
                          'M1 // TEST TRACK SESSION',
                          style: ApexTextStyles.sectionTag,
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      color: ApexColors.primaryDim,
                      child: Text(
                        resolvedQuality.name.toUpperCase(),
                        style: ApexTextStyles.monoLabel.copyWith(
                          color: ApexColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ApexButton(
                        label: 'Resume',
                        icon: Icons.play_arrow_sharp,
                        variant: ApexButtonVariant.primary,
                        onPressed: onResume,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ApexButton(
                        label: 'Reset Car',
                        icon: Icons.refresh_sharp,
                        onPressed: onResetCar,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 12),
                const Text('QUALITY TIER', style: ApexTextStyles.sectionTag),
                const SizedBox(height: 8),
                ApexSegmentStrip<QualityPreference>(
                  caption: 'Tier',
                  options: _qualityOptions,
                  selected: qualityPreference,
                  onSelected: onQualityChanged,
                ),
                const SizedBox(height: 14),
                const Text('DRIVING ASSISTS', style: ApexTextStyles.sectionTag),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    ApexButton(
                      label: 'ABS',
                      active: assists.abs,
                      compact: true,
                      onPressed: () =>
                          onAssistChanged(() => assists.abs = !assists.abs),
                    ),
                    ApexButton(
                      label: 'TC',
                      active: assists.tractionControl,
                      compact: true,
                      onPressed: () => onAssistChanged(
                        () =>
                            assists.tractionControl = !assists.tractionControl,
                      ),
                    ),
                    ApexButton(
                      label: 'STEER HELP',
                      active: assists.steeringHelp,
                      compact: true,
                      onPressed: () => onAssistChanged(
                        () => assists.steeringHelp = !assists.steeringHelp,
                      ),
                    ),
                    ApexButton(
                      label: 'AUTO GEARS',
                      active: assists.autoGearbox,
                      compact: true,
                      onPressed: () => onAssistChanged(
                        () => assists.autoGearbox = !assists.autoGearbox,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ApexButton(
                    label: 'View M0 PBR Cube',
                    icon: Icons.view_in_ar_sharp,
                    variant: ApexButtonVariant.ghost,
                    compact: true,
                    onPressed: onOpenM0Cube,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackLoadingView extends StatelessWidget {
  const _TrackLoadingView({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    final label = clamped > 0
        ? 'LOADING TEST TRACK // ${(clamped * 100).round()}%'
        : 'INITIALIZING GPU // SHADERS';

    return ColoredBox(
      color: ApexColors.voidBg,
      child: Center(
        child: Container(
          width: 280,
          decoration: ApexMetrics.panelDecoration(color: ApexColors.surface),
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(GameConfig.appName, style: ApexTextStyles.wordmark),
              const SizedBox(height: 10),
              Text(label, style: ApexTextStyles.monoLabel),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: clamped > 0 ? clamped : null,
                minHeight: 3,
                backgroundColor: ApexColors.voidBg,
                color: ApexColors.primary,
                borderRadius: ApexMetrics.sharpRadius,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
