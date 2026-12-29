import 'dart:async';

import 'package:apex_void/core/core.dart';
import 'package:apex_void/render/render.dart';
import 'package:apex_void/ui/screens/unsupported_device_screen.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/ui/widgets/apex_button.dart';
import 'package:apex_void/ui/widgets/telemetry_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_scene/scene.dart' show Scene, SceneView;

/// M0 verification screen displaying the lit PBR test cube with throttled
/// telemetry, quality tier controls, and pause/resume rotation.
class M0CubeScreen extends StatefulWidget {
  const M0CubeScreen({super.key});

  @override
  State<M0CubeScreen> createState() => _M0CubeScreenState();
}

class _M0CubeScreenState extends State<M0CubeScreen> {
  static const Duration _telemetryInterval = Duration(milliseconds: 160);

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

  final M0CubeScene _cubeScene = M0CubeScene();
  final ValueNotifier<int> _telemetryTick = ValueNotifier<int>(0);

  Timer? _telemetryTimer;
  Object? _initError;
  bool _sceneReady = false;
  bool _statsVisible = true;

  @override
  void initState() {
    super.initState();
    _telemetryTimer = Timer.periodic(_telemetryInterval, (_) {
      if (_statsVisible && _sceneReady && _initError == null) {
        _telemetryTick.value++;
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
      if (!_cubeScene.isBuilt) {
        _cubeScene.buildScene();
      }
      setState(() {
        _initError = null;
        _sceneReady = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _initError = error;
        _sceneReady = false;
      });
    }
  }

  void _handleTick(Duration elapsed, double deltaSeconds) {
    _cubeScene.stepFrame(elapsed, deltaSeconds);
  }

  void _handleQualityChanged(QualityPreference preference) {
    setState(() {
      _cubeScene.applyQuality(preference);
    });
    _telemetryTick.value++;
  }

  void _handleTogglePause() {
    setState(() {
      _cubeScene.togglePause();
    });
  }

  void _handleToggleStats() {
    setState(() {
      _statsVisible = !_statsVisible;
    });
    if (_statsVisible) {
      _telemetryTick.value++;
    }
  }

  @override
  void dispose() {
    _telemetryTimer?.cancel();
    _telemetryTick.dispose();
    _cubeScene.dispose();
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
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (_sceneReady)
            SceneView(
              _cubeScene.scene,
              camera: _cubeScene.camera,
              onTick: _handleTick,
              loadingBuilder: (BuildContext context, double progress) =>
                  _SceneLoadingView(progress: progress),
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
            const _SceneLoadingView(progress: 0),
          if (_sceneReady)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        _TitleBadge(
                          resolvedQuality: _cubeScene.resolvedQuality,
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            ApexButton(
                              label: 'Stats',
                              icon: _statsVisible
                                  ? Icons.visibility_sharp
                                  : Icons.visibility_off_sharp,
                              active: _statsVisible,
                              compact: true,
                              onPressed: _handleToggleStats,
                            ),
                            const SizedBox(height: 8),
                            AnimatedSwitcher(
                              duration: ApexMetrics.standard,
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              transitionBuilder:
                                  (Widget child, Animation<double> animation) {
                                    final offset = Tween<Offset>(
                                      begin: const Offset(0.08, 0),
                                      end: Offset.zero,
                                    ).animate(animation);
                                    return FadeTransition(
                                      opacity: animation,
                                      child: SlideTransition(
                                        position: offset,
                                        child: child,
                                      ),
                                    );
                                  },
                              child: _statsVisible
                                  ? ValueListenableBuilder<int>(
                                      key: const ValueKey<String>('stats-on'),
                                      valueListenable: _telemetryTick,
                                      builder: (context, _, _) =>
                                          TelemetryOverlay(
                                            metrics: _cubeScene.metrics,
                                            resolvedQuality:
                                                _cubeScene.resolvedQuality,
                                          ),
                                    )
                                  : const SizedBox.shrink(
                                      key: ValueKey<String>('stats-off'),
                                    ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        ApexSegmentStrip<QualityPreference>(
                          caption: 'Tier',
                          options: _qualityOptions,
                          selected: _cubeScene.qualityPreference,
                          onSelected: _handleQualityChanged,
                        ),
                        ApexButton(
                          label: _cubeScene.isPaused ? 'Resume' : 'Pause',
                          icon: _cubeScene.isPaused
                              ? Icons.play_arrow_sharp
                              : Icons.pause_sharp,
                          variant: _cubeScene.isPaused
                              ? ApexButtonVariant.primary
                              : ApexButtonVariant.secondary,
                          onPressed: _handleTogglePause,
                        ),
                      ],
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

class _TitleBadge extends StatelessWidget {
  const _TitleBadge({required this.resolvedQuality});

  final ResolvedQuality resolvedQuality;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: ApexMetrics.panelDecoration(),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Text(GameConfig.appName, style: ApexTextStyles.wordmark),
          const SizedBox(height: 5),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text('M0 // PBR TEST', style: ApexTextStyles.sectionTag),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                color: ApexColors.primaryDim,
                child: Text(
                  resolvedQuality.name.toUpperCase(),
                  style: ApexTextStyles.monoLabel.copyWith(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                    color: ApexColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SceneLoadingView extends StatelessWidget {
  const _SceneLoadingView({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    final label = clamped > 0
        ? 'INITIALIZING GPU // ${(clamped * 100).round()}%'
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
