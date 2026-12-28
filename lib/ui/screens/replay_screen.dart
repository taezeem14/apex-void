import 'dart:async';

import 'package:apex_void/meta/meta.dart';
import 'package:apex_void/render/render.dart';
import 'package:apex_void/ui/controllers/game_controller.dart';
import 'package:apex_void/ui/screens/unsupported_device_screen.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/ui/widgets/apex_button.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter/material.dart';
import 'package:flutter_scene/scene.dart' show Scene, SceneView;

/// Replays a recorded [ReplayData] run inside [RaceScene] with play/pause,
/// timeline scrubber, speed toggle (0.5x/1x/2x), and camera mode switch.
class ReplayScreen extends StatefulWidget {
  const ReplayScreen({
    required this.controller,
    required this.replay,
    super.key,
  });

  final GameController controller;
  final ReplayData replay;

  @override
  State<ReplayScreen> createState() => _ReplayScreenState();
}

class _ReplayScreenState extends State<ReplayScreen> {
  late final RaceScene _raceScene;
  late final ReplayPlayer _player;
  late final VehicleSpec _spec;
  late final VehicleState _ghostState;
  final ReplayPose _pose = ReplayPose();
  final ChaseCamera _chaseCamera = ChaseCamera(mode: CameraMode.replay);

  bool _sceneReady = false;
  Object? _initError;
  bool _playing = true;
  double _timeSec = 0.0;
  double _speed = 1.0;

  @override
  void initState() {
    super.initState();
    _spec = GarageState.specById(widget.replay.carId) ?? VehicleSpec.phantom;
    _ghostState = VehicleState(spec: _spec);
    _player = ReplayPlayer(widget.replay);
    _raceScene = RaceScene(
      trackConfig: TrackGenerationConfig(
        seed: widget.replay.trackSeed,
        biome: widget.replay.biome,
        weather: widget.replay.weather,
      ),
      initialQuality: widget.controller.qualityPreference,
    );
    unawaited(_initScene());
  }

  Future<void> _initScene() async {
    try {
      await Scene.initializeStaticResources();
      if (!mounted) return;
      _raceScene.buildScene(playerSpec: _spec, aiSpecs: const <VehicleSpec>[]);
      _player.sampleAtTime(0.0, _pose);
      _applyPoseToState();
      _chaseCamera.snapToTarget(_ghostState);
      setState(() => _sceneReady = true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _initError = error);
    }
  }

  void _applyPoseToState() {
    _ghostState.position.setFrom(_pose.position);
    _ghostState.rotation.setFrom(_pose.rotation);
    _ghostState.velocity.setFrom(_pose.velocity);
    _ghostState.forward.setValues(0.0, 0.0, -1.0);
    VehicleState.rotateByQuaternion(_ghostState.rotation, _ghostState.forward);
    _ghostState.up.setValues(0.0, 1.0, 0.0);
    VehicleState.rotateByQuaternion(_ghostState.rotation, _ghostState.up);
    _ghostState.speedMs = _ghostState.velocity.length;
    _ghostState.speedKmh = _ghostState.speedMs * 3.6;
    _ghostState.rpm = _pose.rpm;
    _ghostState.gear = _pose.gear;
    _ghostState.nitroFuel = _pose.nitroFuel;
  }

  void _onTick(Duration elapsed, double dt) {
    if (!_sceneReady) return;
    final dur = _player.durationSec;
    if (_playing && dur > 0) {
      _timeSec += dt * _speed;
      if (_timeSec > dur) {
        _timeSec = 0.0;
        _player.reset();
      }
    }
    _player.sampleAtTime(_timeSec, _pose);
    _applyPoseToState();
    _chaseCamera.update(dt, _ghostState);
    _raceScene.syncFrame(
      deltaSeconds: dt,
      playerState: _ghostState,
      playerPos: _ghostState.position,
      playerRot: _ghostState.rotation,
      aiCars: const <VehiclePhysics>[],
      chaseCamera: _chaseCamera,
    );
  }

  @override
  void dispose() {
    _raceScene.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_initError != null) {
      return UnsupportedDeviceScreen(error: _initError!, onRetry: _initScene);
    }
    final dur = _player.durationSec > 0 ? _player.durationSec : 1.0;

    return Scaffold(
      backgroundColor: ApexColors.voidBg,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (_sceneReady)
            SceneView(
              _raceScene.scene,
              camera: _raceScene.camera,
              onTick: _onTick,
            )
          else
            const Center(
              child: Text('LOADING REPLAY...', style: ApexTextStyles.monoLabel),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Container(
                        decoration: ApexMetrics.panelDecoration(
                          cut: ApexMetrics.cutSmall,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Text(
                          'REPLAY // ${_spec.name}',
                          style: ApexTextStyles.monoValue,
                        ),
                      ),
                      Row(
                        children: <Widget>[
                          ApexButton(
                            label: 'CAM',
                            compact: true,
                            onPressed: () => setState(_chaseCamera.cycleMode),
                          ),
                          const SizedBox(width: 8),
                          ApexButton(
                            label: 'CLOSE',
                            compact: true,
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Container(
                    decoration: ApexMetrics.panelDecoration(
                      color: ApexColors.surfacePanel,
                      cut: ApexMetrics.cutSmall,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      children: <Widget>[
                        ApexButton(
                          label: _playing ? 'PAUSE' : 'PLAY',
                          active: _playing,
                          compact: true,
                          onPressed: () => setState(() => _playing = !_playing),
                        ),
                        const SizedBox(width: 8),
                        ApexButton(
                          label: '${_speed}X',
                          compact: true,
                          onPressed: () => setState(() {
                            _speed = _speed == 1.0
                                ? 2.0
                                : (_speed == 2.0 ? 0.5 : 1.0);
                          }),
                        ),
                        Expanded(
                          child: Slider(
                            value: _timeSec.clamp(0.0, dur),
                            max: dur,
                            activeColor: ApexColors.primary,
                            onChanged: (double v) {
                              setState(() {
                                _timeSec = v;
                                _player.reset();
                              });
                            },
                          ),
                        ),
                        Text(
                          '${_timeSec.toStringAsFixed(1)}s / '
                          '${dur.toStringAsFixed(1)}s',
                          style: ApexTextStyles.monoLabel,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}