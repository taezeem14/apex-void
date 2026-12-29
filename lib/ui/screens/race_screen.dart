import 'dart:async';
import 'dart:math' as math;

import 'package:apex_void/ai/ai.dart';
import 'package:apex_void/core/core.dart';
import 'package:apex_void/meta/meta.dart';
import 'package:apex_void/race/race.dart';
import 'package:apex_void/render/render.dart';
import 'package:apex_void/ui/controllers/game_controller.dart';
import 'package:apex_void/ui/screens/results_screen.dart';
import 'package:apex_void/ui/screens/unsupported_device_screen.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/ui/widgets/apex_button.dart';
import 'package:apex_void/ui/widgets/arcade_2d_race_view.dart';
import 'package:apex_void/ui/widgets/arcade_3d_race_view.dart';
import 'package:apex_void/ui/widgets/speed_hud.dart';
import 'package:apex_void/ui/widgets/touch_controls.dart';
import 'package:apex_void/ui/widgets/track_minimap.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart' show Scene, SceneView;
import 'package:vector_math/vector_math.dart' as vm;

/// Full playable APEX//VOID race screen supporting three live-switchable modes:
/// - [RaceRenderMode.autoSafe3d] (GLES-safe default, no LUT/bloom/SSR/fog)
/// - [RaceRenderMode.full3d] (full PBR textures + LUT + bloom + SSR + god rays)
/// - [RaceRenderMode.arcade2d] (zero-GPU-risk neon-arcade 2D follow renderer)
///
/// All three drive the exact same 120 Hz [VehiclePhysics], [AiField],
/// [SplineTrack], [TrackSurfaceSampler], [RaceRulesEngine], and [ReplayRecorder].
class RaceScreen extends StatefulWidget {
  const RaceScreen({
    required this.controller,
    required this.mode,
    required this.biome,
    required this.weather,
    required this.difficulty,
    required this.laps,
    required this.seed,
    this.isDailyChallenge = false,
    this.isChampionshipRound = false,
    this.overrideCarSpec,
    super.key,
  });

  final GameController controller;
  final GameMode mode;
  final BiomeType biome;
  final WeatherType weather;
  final AiDifficulty difficulty;
  final int laps;
  final int seed;
  final bool isDailyChallenge;
  final bool isChampionshipRound;
  final VehicleSpec? overrideCarSpec;

  @override
  State<RaceScreen> createState() => _RaceScreenState();
}

class _RaceScreenState extends State<RaceScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _hudInterval = Duration(milliseconds: 60);

  late final TrackGenerationConfig _trackConfig;
  late final SplineTrack _track;
  late final TrackSurfaceSampler _surfaceSampler;
  late final VehicleSpec _playerSpec;
  late final VehiclePhysics _playerCar;
  late final RacerProgress _playerProgress;
  late final AiField _aiField;
  late final RaceRulesEngine _rules;
  late final ReplayRecorder _replayRecorder;

  RaceScene? _raceScene;
  Ticker? _ticker2d;
  Duration? _lastTickerElapsed;

  final FixedTimestep _timestep = FixedTimestep();
  final FrameMetrics _metrics2d = FrameMetrics();
  final VehicleInput _touchInput = VehicleInput();
  final VehicleInput _stepInput = VehicleInput();
  final VehicleAssists _assists = VehicleAssists();
  final ChaseCamera _chaseCamera = ChaseCamera();
  final WallHit _wallHit = WallHit();

  final List<RacerProgress> _allProgress = <RacerProgress>[];
  final List<VehiclePhysics> _allCars = <VehiclePhysics>[];
  final List<VehiclePhysics> _emptyAiCars = const <VehiclePhysics>[];

  final vm.Vector3 _playerInterpPos = vm.Vector3.zero();
  final vm.Quaternion _playerInterpRot = vm.Quaternion.identity();
  final vm.Vector3 _spawnPos = vm.Vector3.zero();

  final ValueNotifier<int> _hudTick = ValueNotifier<int>(0);
  final ValueNotifier<int> _frame2dTick = ValueNotifier<int>(0);
  final ValueNotifier<double> _nitroFuel = ValueNotifier<double>(1.0);
  final FocusNode _focusNode = FocusNode(debugLabel: 'RaceScreenKeyboard');

  // Keyboard states merged non-destructively with multi-touch controls.
  bool _keyLeft = false;
  bool _keyRight = false;
  bool _keyGas = false;
  bool _keyBrake = false;
  bool _keyHandbrake = false;
  bool _keyNitro = false;
  bool _pendingShiftUp = false;
  bool _pendingShiftDown = false;
  bool _pendingReset = false;

  // Render & session state.
  late RaceRenderMode _renderMode;
  Timer? _hudTimer;
  Object? _initError;
  String _loadStage = 'initializing';
  bool _sceneReady = false;
  bool _paused = false;
  bool _photoMode = false;
  bool _statsVisible = false;
  bool _raceHandled = false;
  bool _hasActiveAi = true;
  int _simTick = 0;
  int _cleanLaps = 0;
  int _currentLapWallHits = 0;
  double _maxSpeedKmh = 0.0;
  double _lastImpactSpeed = 0.0;
  double _photoYaw = 0.6;
  double _photoPitch = 0.25;
  double _photoDist = 7.5;
  Offset? _lastPhotoDrag;

  String get _renderModeLabel => switch (_renderMode) {
    RaceRenderMode.arcade3d => '3D',
    RaceRenderMode.autoSafe3d => 'GPU',
    RaceRenderMode.full3d => 'FULL',
    RaceRenderMode.arcade2d => '2D',
  };

  bool get _isCanvasMode =>
      _renderMode == RaceRenderMode.arcade3d ||
      _renderMode == RaceRenderMode.arcade2d;

  @override
  void initState() {
    super.initState();
    final acc = widget.controller.snapshot.accessibility;
    _chaseCamera.reducedMotion = acc.reducedMotion;
    _renderMode = widget.controller.renderMode;

    _trackConfig = TrackGenerationConfig(
      seed: widget.seed,
      biome: widget.biome,
      weather: widget.weather,
    );
    _track = SplineTrack.generate(_trackConfig);
    _surfaceSampler = TrackSurfaceSampler(track: _track);

    _playerSpec = widget.overrideCarSpec ?? widget.controller.activeCarSpec;
    _playerCar = VehiclePhysics(spec: _playerSpec);
    _playerProgress = RacerProgress(id: 'player', name: 'YOU', isPlayer: true);

    _hasActiveAi =
        widget.mode != GameMode.timeTrial &&
        widget.mode != GameMode.freeRoam &&
        widget.mode != GameMode.driftChallenge;

    _aiField = AiField(
      difficulty: widget.difficulty,
      catchUpEnabled: acc.catchUpEnabled,
      baseSeed: widget.seed,
    );

    _rules = RaceRulesEngine(mode: widget.mode, totalLaps: widget.laps);

    _replayRecorder = ReplayRecorder(
      trackSeed: widget.seed,
      biome: widget.biome,
      weather: widget.weather,
      carId: _playerSpec.id,
    );

    _allProgress.add(_playerProgress);
    _allCars.add(_playerCar);
    if (_hasActiveAi) {
      for (var i = 0; i < AiField.opponentCount; i++) {
        _allProgress.add(_aiField.progress[i]);
        _allCars.add(_aiField.cars[i]);
      }
    }

    _ticker2d = createTicker((Duration elapsed) {
      if (!_isCanvasMode || !_sceneReady) {
        _lastTickerElapsed = elapsed;
        return;
      }
      final prev = _lastTickerElapsed;
      _lastTickerElapsed = elapsed;
      final dt = prev == null
          ? 1.0 / 60.0
          : ((elapsed - prev).inMicroseconds / 1000000.0).clamp(
              0.0,
              GameConfig.maxFrameDeltaSeconds,
            );
      _handleTick(elapsed, dt);
      _metrics2d.recordFrame(
        deltaSeconds: dt,
        cpuMs: 0.0,
        draws: 0,
        instances: 0,
        vertices: 0,
        batches: 0,
      );
      _frame2dTick.value++;
    });

    _hudTimer = Timer.periodic(_hudInterval, (_) {
      if (_sceneReady && _initError == null && !_paused && !_photoMode) {
        _nitroFuel.value = _playerCar.state.nitroFuel;
        _hudTick.value++;
      }
    });

    _resetRaceState();
    if (_isCanvasMode) {
      _activateCanvasMode(_renderMode);
    } else {
      unawaited(
        _initialize3dScene(safeMode: _renderMode == RaceRenderMode.autoSafe3d),
      );
    }
  }

  void _activateCanvasMode(RaceRenderMode mode) {
    _raceScene?.dispose();
    _raceScene = null;
    _renderMode = mode;
    _initError = null;
    _sceneReady = true;
    _photoMode = false;
    _lastTickerElapsed = null;
    if (!(_ticker2d?.isActive ?? false)) {
      _ticker2d?.start();
    }
    _focusNode.requestFocus();
  }

  Future<void> _initialize3dScene({required bool safeMode}) async {
    _ticker2d?.stop();
    _lastTickerElapsed = null;

    if (mounted) {
      setState(() {
        _initError = null;
        _sceneReady = false;
        _loadStage = safeMode
            ? 'INIT FLUTTER GPU (ANDROID 10+)...'
            : 'INIT FULL GPU PBR (VULKAN)...';
      });
    }

    _raceScene?.dispose();
    final nextScene = RaceScene(
      trackConfig: _trackConfig,
      initialQuality: widget.controller.qualityPreference,
      safeMode: safeMode,
    );
    _raceScene = nextScene;

    try {
      await Scene.initializeStaticResources().timeout(
        const Duration(seconds: 6),
        onTimeout: () {
          throw TimeoutException(
            'Flutter GPU (Impeller) did not respond within 6s. '
            'Android 9 (API 28) falls back to Skia without Vulkan; '
            'tap PLAY ARCADE 3D to race in full behind-the-car 3D.',
          );
        },
      );
      if (!mounted) return;
      setState(() {
        _loadStage = safeMode
            ? 'BUILDING SAFE 3D TRACK...'
            : 'BUILDING PBR TRACK & LUT...';
      });
      // Let Flutter paint the stage label before synchronous scene build.
      await Future<void>.delayed(Duration.zero);
      if (!mounted) return;
      nextScene.buildScene(
        playerSpec: _playerSpec,
        aiSpecs: _hasActiveAi ? null : const <VehicleSpec>[],
      );
      setState(() {
        _initError = null;
        _sceneReady = true;
        _loadStage = 'ready';
      });
      _focusNode.requestFocus();
    } catch (error) {
      if (!mounted) return;
      final stage = nextScene.lastBuildStage;
      setState(() {
        _initError = '[$stage] $error';
        _sceneReady = false;
      });
    }
  }

  void _cycleRenderMode() {
    final next = switch (_renderMode) {
      RaceRenderMode.arcade3d => RaceRenderMode.arcade2d,
      RaceRenderMode.arcade2d => RaceRenderMode.autoSafe3d,
      RaceRenderMode.autoSafe3d => RaceRenderMode.full3d,
      RaceRenderMode.full3d => RaceRenderMode.arcade3d,
    };
    widget.controller.setRenderMode(next);
    _renderMode = next;
    if (next == RaceRenderMode.arcade3d || next == RaceRenderMode.arcade2d) {
      setState(() => _activateCanvasMode(next));
    } else {
      unawaited(
        _initialize3dScene(safeMode: next == RaceRenderMode.autoSafe3d),
      );
    }
  }

  void _switchToArcade3dFallback() {
    widget.controller.setRenderMode(RaceRenderMode.arcade3d);
    setState(() => _activateCanvasMode(RaceRenderMode.arcade3d));
  }

  void _resetRaceState() {
    _timestep.reset();
    _replayRecorder.reset();
    _simTick = 0;
    _cleanLaps = 0;
    _currentLapWallHits = 0;
    _maxSpeedKmh = 0.0;
    _raceHandled = false;

    final playerSlot = _hasActiveAi ? _aiField.playerGridSlot : 0;
    _track.computeGridSlot(
      playerSlot,
      _spawnPos,
      lateralSpacing: 3.6,
      rowSpacing: 7.5,
    );
    final startIdx = _track.findClosestSampleIndex(_spawnPos.x, _spawnPos.z);
    _spawnPos.y += _playerSpec.cgHeight + 0.05;
    _playerCar.reset(_spawnPos, _track.headingAtIndex(startIdx));
    _playerProgress.reset();
    _playerProgress.position = playerSlot + 1;
    if (_track.samples.isNotEmpty) {
      final s = _track.samples[startIdx].arcLength;
      _playerProgress.lastSampleIndex = startIdx;
      _playerProgress.arcLength = s;
      _playerProgress.prevArcLength = s;
    }

    if (_hasActiveAi) {
      _aiField.spawnOnGrid(_track);
    }

    _rules.startRace(
      mode: widget.mode,
      totalLaps: widget.laps,
      skipCountdown: widget.mode == GameMode.freeRoam,
      track: _track,
    );

    _playerCar.state.computeInterpolated(
      1.0,
      _playerInterpPos,
      _playerInterpRot,
    );
    _chaseCamera.snapToTarget(_playerCar.state);
    _nitroFuel.value = _playerCar.state.nitroFuel;
  }

  void _handleTick(Duration elapsed, double deltaSeconds) {
    if (!_sceneReady || _initError != null) return;

    final scene3d = _raceScene;
    if (_photoMode) {
      _updatePhotoCamera();
      scene3d?.syncFrame(
        deltaSeconds: 0.0,
        playerState: _playerCar.state,
        playerPos: _playerInterpPos,
        playerRot: _playerInterpRot,
        aiCars: _hasActiveAi ? _aiField.cars : _emptyAiCars,
        chaseCamera: _chaseCamera,
      );
      return;
    }

    if (_paused) {
      scene3d?.syncFrame(
        deltaSeconds: 0.0,
        playerState: _playerCar.state,
        playerPos: _playerInterpPos,
        playerRot: _playerInterpRot,
        aiCars: _hasActiveAi ? _aiField.cars : _emptyAiCars,
        chaseCamera: _chaseCamera,
      );
      return;
    }

    final gripScale = weatherGripMultiplier(widget.weather);

    if (_pendingReset || _touchInput.resetPressed) {
      _pendingReset = false;
      _touchInput.resetPressed = false;
      _rules.resetToTrack(_playerCar, _playerProgress, track: _track);
      _playerCar.state.computeInterpolated(
        1.0,
        _playerInterpPos,
        _playerInterpRot,
      );
      _chaseCamera.snapToTarget(_playerCar.state);
    }

    _mergeInputs();
    final allowMotion =
        !_rules.isCountdown &&
        !_playerProgress.eliminated &&
        !_rules.isFinished;

    final prevLap = _playerProgress.lap;
    _lastImpactSpeed = 0.0;
    final alpha = _timestep.step(deltaSeconds, (double fixedDt) {
      final falseStartBlocked = _playerProgress.falseStartPenaltySec > 0.0;
      _playerCar.step(
        fixedDt,
        _stepInput,
        _assists,
        _surfaceSampler,
        allowMotion: allowMotion && !falseStartBlocked,
        globalGripScale: gripScale,
      );
      final preVx = _playerCar.state.velocity.x;
      final preVz = _playerCar.state.velocity.z;
      _surfaceSampler.resolveWallCollision(
        _playerCar.state.position,
        _playerCar.state.velocity,
        _playerSpec.bodyWidth * 0.5,
        _wallHit,
      );
      if (_wallHit.hit) {
        final dvx = _playerCar.state.velocity.x - preVx;
        final dvz = _playerCar.state.velocity.z - preVz;
        final impactSpeed = math.sqrt(dvx * dvx + dvz * dvz);
        if (impactSpeed > _lastImpactSpeed) {
          _lastImpactSpeed = impactSpeed;
        }
        if (impactSpeed > 4.0) {
          _currentLapWallHits++;
          if (widget.controller.damageEnabled) {
            _playerCar.applyImpact(impactSpeed * _playerSpec.massKg, 0);
          }
          if (widget.controller.snapshot.accessibility.hapticsEnabled &&
              impactSpeed > 9.0) {
            unawaited(HapticFeedback.lightImpact());
          }
        }
      }

      if (_hasActiveAi) {
        _aiField.stepAll(
          dt: fixedDt,
          track: _track,
          surface: _surfaceSampler,
          playerCar: _playerCar,
          playerProgress: _playerProgress,
          allowMotion: allowMotion,
          globalGripScale: gripScale,
        );
        for (var i = 0; i < AiField.opponentCount; i++) {
          final aiCar = _aiField.cars[i];
          _surfaceSampler.resolveWallCollision(
            aiCar.state.position,
            aiCar.state.velocity,
            aiCar.spec.bodyWidth * 0.5,
            _wallHit,
          );
        }
      }

      _rules.update(
        fixedDt,
        _track,
        _allProgress,
        _allCars,
        playerHoldingThrottle: _stepInput.throttle > 0.35,
      );

      _simTick++;
      if (_playerCar.state.speedKmh > _maxSpeedKmh) {
        _maxSpeedKmh = _playerCar.state.speedKmh;
      }
      _replayRecorder.recordTick(
        tick: _simTick,
        input: _stepInput,
        state: _playerCar.state,
      );

      _stepInput.shiftUp = false;
      _stepInput.shiftDown = false;
    });

    if (_playerProgress.lap > prevLap) {
      if (_currentLapWallHits == 0) {
        _cleanLaps++;
      }
      _currentLapWallHits = 0;
    }

    _playerCar.state.computeInterpolated(
      alpha,
      _playerInterpPos,
      _playerInterpRot,
    );
    _chaseCamera.update(deltaSeconds, _playerCar.state);

    var maxSkid = 0.0;
    for (final w in _playerCar.state.wheels) {
      if (w.skidIntensity > maxSkid) maxSkid = w.skidIntensity;
    }
    widget.controller.audioMixer.update(
      dt: deltaSeconds,
      rpm: _playerCar.state.rpm,
      redlineRpm: _playerSpec.redlineRpm,
      throttle: _playerCar.state.throttleApplied,
      isBoosting: _playerCar.state.isBoosting,
      maxSkidIntensity: maxSkid,
      speedMs: _playerCar.state.speedMs,
      impactImpulse: _lastImpactSpeed > 0.0 ? (_lastImpactSpeed / 25.0) : 0.0,
      isDrifting: _playerCar.state.isDrifting,
      crowdProximity: _playerProgress.lap == widget.laps ? 0.65 : 0.2,
      raceIntensity: _hasActiveAi ? 0.75 : 0.45,
      raceFinished: _playerProgress.finished,
    );

    scene3d?.syncFrame(
      deltaSeconds: deltaSeconds,
      playerState: _playerCar.state,
      playerPos: _playerInterpPos,
      playerRot: _playerInterpRot,
      aiCars: _hasActiveAi ? _aiField.cars : _emptyAiCars,
      chaseCamera: _chaseCamera,
    );

    if (!_raceHandled &&
        widget.mode != GameMode.freeRoam &&
        (_playerProgress.finished || _playerProgress.eliminated)) {
      _raceHandled = true;
      unawaited(_finishRace());
    }
  }

  void _updatePhotoCamera() {
    final cx = _playerInterpPos.x;
    final cy = _playerInterpPos.y + 0.7;
    final cz = _playerInterpPos.z;
    final cosP = math.cos(_photoPitch);
    _chaseCamera.position.setValues(
      cx + math.sin(_photoYaw) * cosP * _photoDist,
      cy + math.sin(_photoPitch) * _photoDist,
      cz + math.cos(_photoYaw) * cosP * _photoDist,
    );
    _chaseCamera.target.setValues(cx, cy, cz);
    _chaseCamera.fovRadiansY = 54.0 * math.pi / 180.0;
  }

  Future<void> _finishRace() async {
    _ticker2d?.stop();
    final sorted = List<RacerProgress>.from(_allProgress)
      ..sort(
        (RacerProgress a, RacerProgress b) => a.position.compareTo(b.position),
      );
    double? bestLap;
    for (final t in _playerProgress.lapTimes) {
      if (bestLap == null || t < bestLap) bestLap = t;
    }
    final replay = _replayRecorder.finalize(
      raceTimeSec: _rules.raceElapsedSec,
      finalState: _playerCar.state,
    );
    final outcome = widget.controller.completeRace(
      mode: widget.mode,
      biome: widget.biome,
      weather: widget.weather,
      difficulty: widget.difficulty,
      trackSeed: widget.seed,
      laps: widget.laps,
      standings: sorted,
      playerPosition: _playerProgress.position,
      raceTimeSec: _rules.raceElapsedSec,
      bestLapSec: bestLap,
      driftScore: _playerProgress.driftScore,
      cleanLaps: _cleanLaps,
      maxSpeedKmh: _maxSpeedKmh,
      isDailyChallenge: widget.isDailyChallenge,
      isChampionshipRound: widget.isChampionshipRound,
      replay: replay,
    );
    if (!mounted) return;
    await Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            ResultsScreen(controller: widget.controller, outcome: outcome),
      ),
    );
  }

  void _mergeInputs() {
    var steer = _touchInput.steer;
    if (_keyLeft != _keyRight) {
      steer = _keyLeft ? -1.0 : 1.0;
    }
    final sens = widget.controller.snapshot.accessibility.steeringSensitivity;
    _stepInput.steer = (steer * sens).clamp(-1.0, 1.0);
    _stepInput.throttle = _keyGas ? 1.0 : _touchInput.throttle;
    _stepInput.brake = _keyBrake ? 1.0 : _touchInput.brake;
    _stepInput.handbrake = _keyHandbrake || _touchInput.handbrake;
    _stepInput.nitro = _keyNitro || _touchInput.nitro;
    _stepInput.shiftUp =
        _stepInput.shiftUp || _pendingShiftUp || _touchInput.shiftUp;
    _stepInput.shiftDown =
        _stepInput.shiftDown || _pendingShiftDown || _touchInput.shiftDown;
    _pendingShiftUp = false;
    _pendingShiftDown = false;
    _touchInput.shiftUp = false;
    _touchInput.shiftDown = false;
  }

  void _handleKeyEvent(KeyEvent event) {
    final key = event.logicalKey;
    final isDown = event is KeyDownEvent;
    final isUp = event is KeyUpEvent;
    if (!isDown && !isUp) return;

    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.keyP) {
      if (isDown) {
        if (_photoMode) {
          setState(() => _photoMode = false);
        } else {
          _togglePause();
        }
      }
      return;
    }
    if (key == LogicalKeyboardKey.keyC && isDown) {
      setState(() => _chaseCamera.cycleMode());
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
    if (key == LogicalKeyboardKey.keyA || key == LogicalKeyboardKey.arrowLeft) {
      _keyLeft = isDown;
    } else if (key == LogicalKeyboardKey.keyD ||
        key == LogicalKeyboardKey.arrowRight) {
      _keyRight = isDown;
    } else if (key == LogicalKeyboardKey.keyW ||
        key == LogicalKeyboardKey.arrowUp) {
      _keyGas = isDown;
    } else if (key == LogicalKeyboardKey.keyS ||
        key == LogicalKeyboardKey.arrowDown) {
      _keyBrake = isDown;
    } else if (key == LogicalKeyboardKey.space) {
      _keyHandbrake = isDown;
    } else if (key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight) {
      _keyNitro = isDown;
    }
  }

  void _togglePause() {
    setState(() {
      _paused = !_paused;
      if (_paused) {
        _touchInput.clear();
        _keyLeft = _keyRight = _keyGas = _keyBrake = _keyHandbrake = _keyNitro =
            false;
      }
    });
    if (!_paused) _focusNode.requestFocus();
  }

  static String _formatTime(double seconds) {
    final safe = seconds.isFinite && seconds > 0 ? seconds : 0.0;
    final mins = safe ~/ 60;
    final secs = safe % 60;
    return '${mins.toString().padLeft(2, '0')}:'
        '${secs.toStringAsFixed(2).padLeft(5, '0')}';
  }

  @override
  void dispose() {
    _hudTimer?.cancel();
    _ticker2d?.dispose();
    _hudTick.dispose();
    _frame2dTick.dispose();
    _nitroFuel.dispose();
    _focusNode.dispose();
    _raceScene?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_initError != null) {
      return UnsupportedDeviceScreen(
        error: _initError!,
        onRetry: () => unawaited(
          _initialize3dScene(
            safeMode: _renderMode == RaceRenderMode.autoSafe3d,
          ),
        ),
        onPlay2dFallback: _switchToArcade3dFallback,
      );
    }

    final acc = widget.controller.snapshot.accessibility;
    final colorBlind = acc.colorBlindSafeHud;
    final activeMetrics = _raceScene?.metrics ?? _metrics2d;
    final activeQuality = _raceScene?.resolvedQuality ?? ResolvedQuality.medium;
    final customPaint = Color(
      widget.controller.activeCustomization.paint.colorHex,
    );

    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(acc.textScale)),
      child: Scaffold(
        backgroundColor: ApexColors.voidBg,
        body: KeyboardListener(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: _handleKeyEvent,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (_sceneReady && _renderMode == RaceRenderMode.arcade3d)
                Arcade3dRaceView(
                  frameTick: _frame2dTick,
                  track: _track,
                  biome: widget.biome,
                  weather: widget.weather,
                  playerState: _playerCar.state,
                  playerPaintColor: customPaint,
                  aiCars: _hasActiveAi ? _aiField.cars : _emptyAiCars,
                  cameraMode: _chaseCamera.mode,
                  reducedMotion: acc.reducedMotion,
                )
              else if (_sceneReady && _renderMode == RaceRenderMode.arcade2d)
                Arcade2dRaceView(
                  frameTick: _frame2dTick,
                  track: _track,
                  biome: widget.biome,
                  weather: widget.weather,
                  playerState: _playerCar.state,
                  playerSpec: _playerSpec,
                  playerPaintColor: customPaint,
                  aiCars: _hasActiveAi ? _aiField.cars : _emptyAiCars,
                  reducedMotion: acc.reducedMotion,
                )
              else if (_sceneReady && _raceScene != null)
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onPanStart: _photoMode
                      ? (DragStartDetails d) => _lastPhotoDrag = d.localPosition
                      : null,
                  onPanUpdate: _photoMode
                      ? (DragUpdateDetails d) {
                          final prev = _lastPhotoDrag;
                          _lastPhotoDrag = d.localPosition;
                          if (prev != null) {
                            _photoYaw -= (d.localPosition.dx - prev.dx) * 0.01;
                            _photoPitch =
                                (_photoPitch +
                                        (d.localPosition.dy - prev.dy) * 0.008)
                                    .clamp(0.05, 1.15);
                          }
                        }
                      : null,
                  child: SceneView(
                    _raceScene!.scene,
                    camera: _raceScene!.camera,
                    onTick: _handleTick,
                    loadingBuilder: (_, double p) => _LoadingPanel(
                      progress: p,
                      stage: _loadStage,
                      onSwitch2d: _switchToArcade3dFallback,
                    ),
                    errorBuilder: (_, Object e, VoidCallback retry) =>
                        UnsupportedDeviceScreen(
                          error: e,
                          onRetry: () {
                            retry();
                            unawaited(_initialize3dScene(safeMode: true));
                          },
                          onPlay2dFallback: _switchToArcade3dFallback,
                        ),
                  ),
                )
              else
                _LoadingPanel(
                  progress: 0,
                  stage: _loadStage,
                  onSwitch2d: _switchToArcade3dFallback,
                ),
              if (_sceneReady && !_photoMode) ...<Widget>[
                SpeedHud(
                  hudTick: _hudTick,
                  vehicleState: _playerCar.state,
                  vehicleName: _playerSpec.name,
                  cameraMode: _chaseCamera.mode,
                  metrics: activeMetrics,
                  resolvedQuality: activeQuality,
                  statsVisible: _statsVisible,
                  renderModeLabel: _renderModeLabel,
                  onCycleRenderMode: _cycleRenderMode,
                  redlineRpm: _playerSpec.redlineRpm,
                  maxRpm: _playerSpec.maxRpm,
                  onCycleCamera: () => setState(_chaseCamera.cycleMode),
                  onReset: () => _pendingReset = true,
                  onPause: _togglePause,
                  onToggleStats: () =>
                      setState(() => _statsVisible = !_statsVisible),
                ),
                // Top-center race telemetry strip (*SuperTuxKart* hero badge).
                SafeArea(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: ValueListenableBuilder<int>(
                        valueListenable: _hudTick,
                        builder: (BuildContext context, int _, _) =>
                            _RaceTelemetryStrip(
                              mode: widget.mode,
                              position: _playerProgress.position,
                              totalRacers: _allProgress.length,
                              lap: _playerProgress.lap,
                              totalLaps: widget.laps,
                              elapsedText: _formatTime(_rules.raceElapsedSec),
                              eliminationSec:
                                  widget.mode == GameMode.elimination
                                  ? _rules.eliminationTimerSec
                                  : null,
                              driftScore: _playerProgress.driftScore.round(),
                              wrongWay: _playerProgress.wrongWay,
                              falseStart:
                                  _playerProgress.falseStartPenaltySec > 0,
                              colorBlindSafe: colorBlind,
                            ),
                      ),
                    ),
                  ),
                ),
                // Minimap on top-left under badge.
                SafeArea(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 14, top: 68),
                      child: ValueListenableBuilder<int>(
                        valueListenable: _hudTick,
                        builder: (BuildContext context, int _, _) =>
                            TrackMinimap(
                              track: _track,
                              playerState: _playerCar.state,
                              aiStates: _hasActiveAi
                                  ? <VehicleState>[
                                      for (final c in _aiField.cars) c.state,
                                    ]
                                  : const <VehicleState>[],
                              colorBlindSafe: colorBlind,
                              size: 92,
                            ),
                      ),
                    ),
                  ),
                ),
                // Punchy *Trigger Rally*-style countdown.
                ValueListenableBuilder<int>(
                  valueListenable: _hudTick,
                  builder: (BuildContext context, int _, _) {
                    if (!_rules.isCountdown) return const SizedBox.shrink();
                    final num = _rules.countdownDisplayNumber;
                    final color = num > 0
                        ? ApexColors.textPrimary
                        : (colorBlind ? ApexColors.cyan : ApexColors.acid);
                    return IgnorePointer(
                      child: Center(
                        child: ApexSlant(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 34,
                              vertical: 12,
                            ),
                            decoration: ApexMetrics.panelDecoration(
                              color: ApexColors.voidBg.withValues(alpha: 0.72),
                              borderColor: color,
                              borderWidth: 2,
                              glowColor: color,
                            ),
                            child: Text(
                              num > 0 ? '$num' : 'GO!',
                              style: ApexTextStyles.monoHero.copyWith(
                                fontSize: 78,
                                color: color,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                TouchControls(
                  input: _touchInput,
                  autoGearbox: _assists.autoGearbox,
                  nitroFuelListenable: _nitroFuel,
                  enabled: !_paused,
                ),
              ],
              if (_sceneReady && _photoMode)
                SafeArea(
                  child: Align(
                    alignment: Alignment.topRight,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          ApexButton(
                            label: 'ZOOM +',
                            compact: true,
                            onPressed: () => _photoDist = (_photoDist - 1.2)
                                .clamp(3.8, 16.0),
                          ),
                          const SizedBox(width: 8),
                          ApexButton(
                            label: 'ZOOM −',
                            compact: true,
                            onPressed: () => _photoDist = (_photoDist + 1.2)
                                .clamp(3.8, 16.0),
                          ),
                          const SizedBox(width: 8),
                          ApexButton(
                            label: 'EXIT PHOTO',
                            variant: ApexButtonVariant.cyan,
                            compact: true,
                            onPressed: () => setState(() {
                              _photoMode = false;
                              _paused = false;
                              _chaseCamera.snapToTarget(_playerCar.state);
                            }),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (_sceneReady && _paused && !_photoMode)
                _RacePauseModal(
                  renderMode: _renderMode,
                  quality: widget.controller.qualityPreference,
                  assists: _assists,
                  onResume: _togglePause,
                  onPhotoMode: () => setState(() {
                    _photoMode = true;
                    _paused = false;
                  }),
                  onRestart: () {
                    _resetRaceState();
                    setState(() => _paused = false);
                  },
                  onRenderModeChanged: (RaceRenderMode m) {
                    widget.controller.setRenderMode(m);
                    _renderMode = m;
                    _paused = false;
                    if (m == RaceRenderMode.arcade3d ||
                        m == RaceRenderMode.arcade2d) {
                      setState(() => _activateCanvasMode(m));
                    } else {
                      unawaited(
                        _initialize3dScene(
                          safeMode: m == RaceRenderMode.autoSafe3d,
                        ),
                      );
                    }
                  },
                  onQualityChanged: (QualityPreference q) {
                    widget.controller.setQualityPreference(q);
                    setState(() => _raceScene?.applyQuality(q));
                  },
                  onAssistToggle: (VoidCallback fn) => setState(fn),
                  onExit: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RaceTelemetryStrip extends StatelessWidget {
  const _RaceTelemetryStrip({
    required this.mode,
    required this.position,
    required this.totalRacers,
    required this.lap,
    required this.totalLaps,
    required this.elapsedText,
    required this.eliminationSec,
    required this.driftScore,
    required this.wrongWay,
    required this.falseStart,
    required this.colorBlindSafe,
  });

  final GameMode mode;
  final int position;
  final int totalRacers;
  final int lap;
  final int totalLaps;
  final String elapsedText;
  final double? eliminationSec;
  final int driftScore;
  final bool wrongWay;
  final bool falseStart;
  final bool colorBlindSafe;

  @override
  Widget build(BuildContext context) {
    final warnColor = colorBlindSafe ? ApexColors.amber : ApexColors.accent;
    final posColor = position == 1
        ? ApexColors.acid
        : position <= 3
        ? ApexColors.cyan
        : ApexColors.textPrimary;

    return IgnorePointer(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ApexSlant(
            angle: -0.10,
            child: Container(
              decoration: ApexMetrics.panelDecoration(
                color: ApexColors.voidBg.withValues(alpha: 0.84),
                borderColor: ApexColors.borderBright,
                cut: ApexMetrics.cutSmall,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (totalRacers > 1) ...<Widget>[
                    Text(
                      'P$position',
                      style: ApexTextStyles.monoHero.copyWith(
                        fontSize: 22,
                        color: posColor,
                      ),
                    ),
                    Text(
                      '/$totalRacers',
                      style: ApexTextStyles.monoLabel.copyWith(fontSize: 10),
                    ),
                    const SizedBox(width: 14),
                  ],
                  if (mode != GameMode.freeRoam) ...<Widget>[
                    _Cell('LAP', '${lap.clamp(1, totalLaps)}/$totalLaps'),
                    const SizedBox(width: 14),
                  ],
                  _Cell('TIME', elapsedText),
                  if (mode == GameMode.driftChallenge) ...<Widget>[
                    const SizedBox(width: 14),
                    _Cell('DRIFT', '$driftScore', valueColor: ApexColors.acid),
                  ],
                  if (eliminationSec != null) ...<Widget>[
                    const SizedBox(width: 14),
                    _Cell(
                      'KO',
                      '${eliminationSec!.ceil()}s',
                      valueColor: eliminationSec! < 8
                          ? warnColor
                          : ApexColors.amber,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (wrongWay || falseStart) ...<Widget>[
            const SizedBox(height: 6),
            ApexSlant(
              child: CustomPaint(
                painter: HazardStripePainter(
                  color: warnColor,
                  background: ApexColors.accentDim,
                  opacity: 0.30,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: warnColor, width: 1.5),
                  ),
                  child: Text(
                    wrongWay ? 'WRONG WAY' : 'FALSE START PENALTY',
                    style: ApexTextStyles.cardTitle.copyWith(
                      fontSize: 13,
                      color: warnColor,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.label, this.value, {this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(label, style: ApexTextStyles.monoLabel.copyWith(fontSize: 7.5)),
        Text(
          value,
          style: ApexTextStyles.monoValue.copyWith(
            fontSize: 12.5,
            color: valueColor ?? ApexColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _RacePauseModal extends StatelessWidget {
  const _RacePauseModal({
    required this.renderMode,
    required this.quality,
    required this.assists,
    required this.onResume,
    required this.onPhotoMode,
    required this.onRestart,
    required this.onRenderModeChanged,
    required this.onQualityChanged,
    required this.onAssistToggle,
    required this.onExit,
  });

  final RaceRenderMode renderMode;
  final QualityPreference quality;
  final VehicleAssists assists;
  final VoidCallback onResume;
  final VoidCallback onPhotoMode;
  final VoidCallback onRestart;
  final ValueChanged<RaceRenderMode> onRenderModeChanged;
  final ValueChanged<QualityPreference> onQualityChanged;
  final ValueChanged<VoidCallback> onAssistToggle;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: ApexColors.voidBg.withValues(alpha: 0.82),
      child: Center(
        child: Container(
          width: 540,
          decoration: ApexMetrics.panelDecoration(
            color: ApexColors.surface,
            borderColor: ApexColors.cyan,
            cut: ApexMetrics.cutLarge,
            glowColor: ApexColors.cyan,
            glowAlpha: 0.18,
          ),
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text('PAUSED', style: ApexTextStyles.displayTitle),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ApexButton(
                        label: 'RESUME',
                        icon: Icons.play_arrow_sharp,
                        variant: ApexButtonVariant.acid,
                        onPressed: onResume,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ApexButton(
                        label: 'PHOTO',
                        icon: Icons.camera_alt_sharp,
                        onPressed: onPhotoMode,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ApexButton(
                        label: 'RESTART',
                        icon: Icons.refresh_sharp,
                        onPressed: onRestart,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text('RENDERER', style: ApexTextStyles.sectionTag),
                const SizedBox(height: 6),
                ApexSegmentStrip<RaceRenderMode>(
                  caption: 'Mode',
                  activeColor: ApexColors.acid,
                  options: const <ApexSegmentOption<RaceRenderMode>>[
                    ApexSegmentOption(
                      value: RaceRenderMode.arcade3d,
                      label: '3D',
                    ),
                    ApexSegmentOption(
                      value: RaceRenderMode.autoSafe3d,
                      label: 'GPU',
                    ),
                    ApexSegmentOption(
                      value: RaceRenderMode.full3d,
                      label: 'FULL',
                    ),
                    ApexSegmentOption(
                      value: RaceRenderMode.arcade2d,
                      label: '2D',
                    ),
                  ],
                  selected: renderMode,
                  onSelected: onRenderModeChanged,
                ),
                const SizedBox(height: 12),
                const Text('QUALITY', style: ApexTextStyles.sectionTag),
                const SizedBox(height: 6),
                ApexSegmentStrip<QualityPreference>(
                  caption: 'Tier',
                  options: const <ApexSegmentOption<QualityPreference>>[
                    ApexSegmentOption(
                      value: QualityPreference.auto,
                      label: 'AUTO',
                    ),
                    ApexSegmentOption(
                      value: QualityPreference.low,
                      label: 'LOW',
                    ),
                    ApexSegmentOption(
                      value: QualityPreference.medium,
                      label: 'MED',
                    ),
                    ApexSegmentOption(
                      value: QualityPreference.high,
                      label: 'HIGH',
                    ),
                  ],
                  selected: quality,
                  onSelected: onQualityChanged,
                ),
                const SizedBox(height: 12),
                const Text('ASSISTS', style: ApexTextStyles.sectionTag),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    ApexButton(
                      label: 'ABS',
                      active: assists.abs,
                      compact: true,
                      onPressed: () =>
                          onAssistToggle(() => assists.abs = !assists.abs),
                    ),
                    ApexButton(
                      label: 'TC',
                      active: assists.tractionControl,
                      compact: true,
                      onPressed: () => onAssistToggle(
                        () =>
                            assists.tractionControl = !assists.tractionControl,
                      ),
                    ),
                    ApexButton(
                      label: 'STEER HELP',
                      active: assists.steeringHelp,
                      compact: true,
                      onPressed: () => onAssistToggle(
                        () => assists.steeringHelp = !assists.steeringHelp,
                      ),
                    ),
                    ApexButton(
                      label: 'AUTO GEARS',
                      active: assists.autoGearbox,
                      compact: true,
                      onPressed: () => onAssistToggle(
                        () => assists.autoGearbox = !assists.autoGearbox,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: ApexButton(
                    label: 'EXIT TO MENU',
                    icon: Icons.exit_to_app_sharp,
                    variant: ApexButtonVariant.ghost,
                    compact: true,
                    onPressed: onExit,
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

class _LoadingPanel extends StatelessWidget {
  const _LoadingPanel({
    required this.progress,
    required this.stage,
    required this.onSwitch2d,
  });

  final double progress;
  final String stage;
  final VoidCallback onSwitch2d;

  @override
  Widget build(BuildContext context) {
    final pct = (progress.clamp(0.0, 1.0) * 100).round();
    return ColoredBox(
      color: ApexColors.voidBg,
      child: Center(
        child: Container(
          width: 340,
          decoration: ApexMetrics.panelDecoration(
            color: ApexColors.surface,
            borderColor: ApexColors.cyan,
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text(GameConfig.appName, style: ApexTextStyles.wordmark),
              const SizedBox(height: 8),
              Text(
                pct > 0 ? '$stage // $pct%' : stage,
                style: ApexTextStyles.monoLabel.copyWith(
                  color: ApexColors.cyan,
                ),
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: pct > 0 ? pct / 100.0 : null,
                minHeight: 4,
                color: ApexColors.acid,
                backgroundColor: ApexColors.voidBg,
              ),
              const SizedBox(height: 12),
              ApexButton(
                label: 'PLAY ARCADE 3D NOW',
                variant: ApexButtonVariant.acid,
                compact: true,
                onPressed: onSwitch2d,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
