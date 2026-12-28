import 'package:apex_void/core/core.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/ui/widgets/telemetry_overlay.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// *HexGL* / *WipEout*-inspired skewed telemetry HUD overlay:
/// - Top-left: brand lockup, car badge, and live drift multiplier chip.
/// - Top-right: compact `RENDER` mode switcher (3D SAFE / 3D FULL / 2D),
///   `CAM`, `RESET`, `STATS`, `PAUSE`, plus collapsible [TelemetryOverlay].
/// - Bottom-center: slanted digital speed cluster (`RussoOne` km/h),
///   segmented LED shift-bar tachometer, glowing gear square, and NOS gauge.
class SpeedHud extends StatelessWidget {
  const SpeedHud({
    required this.hudTick,
    required this.vehicleState,
    required this.vehicleName,
    required this.cameraMode,
    required this.metrics,
    required this.resolvedQuality,
    required this.statsVisible,
    required this.onCycleCamera,
    required this.onReset,
    required this.onPause,
    required this.onToggleStats,
    this.renderModeLabel,
    this.onCycleRenderMode,
    this.redlineRpm = 7500.0,
    this.maxRpm = 8800.0,
    super.key,
  });

  final ValueListenable<int> hudTick;
  final VehicleState vehicleState;
  final String vehicleName;
  final CameraMode cameraMode;
  final FrameMetrics metrics;
  final ResolvedQuality resolvedQuality;
  final bool statsVisible;

  final VoidCallback onCycleCamera;
  final VoidCallback onReset;
  final VoidCallback onPause;
  final VoidCallback onToggleStats;

  /// Optional live renderer badge (e.g. `3D SAFE`, `3D FULL`, `2D`) so players
  /// can swap out of a blank GPU frame with a single tap.
  final String? renderModeLabel;
  final VoidCallback? onCycleRenderMode;

  final double redlineRpm;
  final double maxRpm;

  static String _cameraLabel(CameraMode mode) {
    return switch (mode) {
      CameraMode.chase => 'CHASE',
      CameraMode.hood => 'HOOD',
      CameraMode.cockpitLite => 'COCKPIT',
      CameraMode.replay => 'REPLAY',
    };
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Align(
              alignment: Alignment.topLeft,
              child: _TopLeftBadge(
                hudTick: hudTick,
                vehicleState: vehicleState,
                vehicleName: vehicleName,
                cameraLabel: _cameraLabel(cameraMode),
              ),
            ),
            Align(
              alignment: Alignment.topRight,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (renderModeLabel != null &&
                          onCycleRenderMode != null) ...<Widget>[
                        _HudActionButton(
                          icon: Icons.layers_sharp,
                          label: renderModeLabel!,
                          accent: ApexColors.acid,
                          active: true,
                          onPressed: onCycleRenderMode!,
                        ),
                        const SizedBox(width: 6),
                      ],
                      _HudActionButton(
                        icon: Icons.videocam_sharp,
                        label: 'CAM',
                        onPressed: onCycleCamera,
                      ),
                      const SizedBox(width: 6),
                      _HudActionButton(
                        icon: Icons.refresh_sharp,
                        label: 'RST',
                        onPressed: onReset,
                      ),
                      const SizedBox(width: 6),
                      _HudActionButton(
                        icon: Icons.bar_chart_sharp,
                        label: 'FPS',
                        active: statsVisible,
                        onPressed: onToggleStats,
                      ),
                      const SizedBox(width: 6),
                      _HudActionButton(
                        icon: Icons.pause_sharp,
                        label: 'II',
                        onPressed: onPause,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  AnimatedSwitcher(
                    duration: ApexMetrics.standard,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    child: statsVisible
                        ? ValueListenableBuilder<int>(
                            key: const ValueKey<String>('hud-stats-on'),
                            valueListenable: hudTick,
                            builder: (BuildContext context, int _, _) =>
                                TelemetryOverlay(
                                  metrics: metrics,
                                  resolvedQuality: resolvedQuality,
                                ),
                          )
                        : const SizedBox.shrink(
                            key: ValueKey<String>('hud-stats-off'),
                          ),
                  ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: IgnorePointer(
                child: ValueListenableBuilder<int>(
                  valueListenable: hudTick,
                  builder: (BuildContext context, int _, _) => _HexSpeedCluster(
                    speedKmh: vehicleState.speedKmh,
                    rpm: vehicleState.rpm,
                    gear: vehicleState.gear,
                    nitroFuel: vehicleState.nitroFuel,
                    isBoosting: vehicleState.isBoosting,
                    redlineRpm: redlineRpm,
                    maxRpm: maxRpm,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopLeftBadge extends StatelessWidget {
  const _TopLeftBadge({
    required this.hudTick,
    required this.vehicleState,
    required this.vehicleName,
    required this.cameraLabel,
  });

  final ValueListenable<int> hudTick;
  final VehicleState vehicleState;
  final String vehicleName;
  final String cameraLabel;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ApexSlant(
            angle: -0.10,
            child: Container(
              decoration: ApexMetrics.panelDecoration(
                color: ApexColors.voidBg.withValues(alpha: 0.78),
                borderColor: ApexColors.cyan.withValues(alpha: 0.65),
                cut: ApexMetrics.cutSmall,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(width: 3, height: 22, color: ApexColors.acid),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        vehicleName.toUpperCase(),
                        style: ApexTextStyles.cardTitle.copyWith(
                          fontSize: 12,
                          letterSpacing: 1.2,
                        ),
                      ),
                      Text(
                        '${GameConfig.appName} // $cameraLabel',
                        style: ApexTextStyles.monoLabel.copyWith(
                          fontSize: 8,
                          color: ApexColors.cyan,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          ValueListenableBuilder<int>(
            valueListenable: hudTick,
            builder: (BuildContext context, int _, _) {
              final drifting = vehicleState.isDrifting;
              final score = vehicleState.driftScoreBuffer.round();
              if (!drifting && score <= 0) {
                return const SizedBox.shrink();
              }
              return ApexSlant(
                child: Container(
                  decoration: ApexMetrics.panelDecoration(
                    color: ApexColors.accentDim.withValues(alpha: 0.90),
                    borderColor: ApexColors.accent,
                    cut: ApexMetrics.cutSmall,
                    glowColor: ApexColors.accent,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        drifting ? 'DRIFT' : 'BANK',
                        style: ApexTextStyles.monoLabel.copyWith(
                          fontSize: 9,
                          color: ApexColors.accent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '+$score',
                        style: ApexTextStyles.monoHero.copyWith(
                          fontSize: 16,
                          color: ApexColors.acid,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HudActionButton extends StatelessWidget {
  const _HudActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.active = false,
    this.accent = ApexColors.cyan,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool active;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final shape = ApexMetrics.chamferBorder(
      cut: 5,
      borderColor: active ? accent : ApexColors.borderBright,
      borderWidth: active ? 1.4 : 1.0,
    );
    final bgColor = active
        ? accent.withValues(alpha: 0.18)
        : ApexColors.voidBg.withValues(alpha: 0.80);
    final fgColor = active ? accent : ApexColors.textPrimary;

    return Tooltip(
      message: label,
      child: Material(
        color: bgColor,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          customBorder: shape,
          splashColor: accent.withValues(alpha: 0.25),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, size: 13, color: fgColor),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: ApexTextStyles.monoLabel.copyWith(
                    fontSize: 8.5,
                    color: fgColor,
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

/// *HexGL* × *Speed Dreams* skewed digital cluster with segmented LED shift bar.
class _HexSpeedCluster extends StatelessWidget {
  const _HexSpeedCluster({
    required this.speedKmh,
    required this.rpm,
    required this.gear,
    required this.nitroFuel,
    required this.isBoosting,
    required this.redlineRpm,
    required this.maxRpm,
  });

  final double speedKmh;
  final double rpm;
  final int gear;
  final double nitroFuel;
  final bool isBoosting;
  final double redlineRpm;
  final double maxRpm;

  static String _gearText(int gear) {
    if (gear < 0) return 'R';
    if (gear == 0) return 'N';
    return gear.toString();
  }

  @override
  Widget build(BuildContext context) {
    final safeSpeed = speedKmh.isFinite ? speedKmh.abs().round() : 0;
    final safeMaxRpm = maxRpm > 0 ? maxRpm : 8800.0;
    final rpmRatio = (rpm.isFinite ? rpm / safeMaxRpm : 0.0).clamp(0.0, 1.0);
    final redlineRatio = (redlineRpm / safeMaxRpm).clamp(0.1, 0.98);
    final nearRedline = rpmRatio >= redlineRatio;
    final clampedNitro = (nitroFuel.isFinite ? nitroFuel : 0.0).clamp(0.0, 1.0);

    final glowColor = isBoosting
        ? ApexColors.cyan
        : nearRedline
        ? ApexColors.accent
        : ApexColors.primary;

    const totalBars = 14;
    final litBars = (rpmRatio * totalBars).round();

    return ApexSlant(
      angle: -0.10,
      child: Container(
        width: 224,
        decoration: ApexMetrics.panelDecoration(
          color: ApexColors.voidBg.withValues(alpha: 0.84),
          borderColor: glowColor,
          borderWidth: 1.4,
          glowColor: glowColor,
          glowAlpha: isBoosting || nearRedline ? 0.34 : 0.16,
        ),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // Segmented LED shift bar.
            Row(
              children: <Widget>[
                for (var i = 0; i < totalBars; i++)
                  Expanded(
                    child: Container(
                      height: 6,
                      margin: const EdgeInsets.only(right: 2),
                      color: i < litBars
                          ? (i >= totalBars * redlineRatio
                                ? ApexColors.accent
                                : i >= totalBars * 0.65
                                ? ApexColors.acid
                                : ApexColors.cyan)
                          : ApexColors.surfaceElevated,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            // Big italic speed hero + glowing gear badge.
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      safeSpeed.toString().padLeft(3, '0'),
                      style: ApexTextStyles.monoHero.copyWith(
                        fontSize: 40,
                        height: 0.90,
                        color: isBoosting
                            ? ApexColors.cyan
                            : ApexColors.textPrimary,
                      ),
                    ),
                    Text(
                      isBoosting ? 'BOOST // KM/H' : 'KM/H',
                      style: ApexTextStyles.monoLabel.copyWith(
                        fontSize: 8,
                        letterSpacing: 1.8,
                        color: isBoosting
                            ? ApexColors.cyan
                            : ApexColors.textMuted,
                      ),
                    ),
                  ],
                ),
                Container(
                  width: 38,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: nearRedline
                        ? ApexColors.accent
                        : isBoosting
                        ? ApexColors.cyan
                        : ApexColors.acid,
                    shape: ApexMetrics.chamferBorder(
                      cut: 5,
                      borderColor: Colors.transparent,
                      borderWidth: 0,
                    ),
                  ),
                  child: Text(
                    _gearText(gear),
                    style: ApexTextStyles.monoHero.copyWith(
                      fontSize: 26,
                      color: ApexColors.voidBg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            // Slanted NOS fuel bar.
            Row(
              children: <Widget>[
                Text(
                  'NOS',
                  style: ApexTextStyles.monoLabel.copyWith(
                    fontSize: 8,
                    color: isBoosting ? ApexColors.cyan : ApexColors.textMuted,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 6,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: ApexColors.surfaceElevated,
                      ),
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: clampedNitro,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isBoosting
                                  ? const <Color>[
                                      ApexColors.acid,
                                      ApexColors.cyan,
                                    ]
                                  : const <Color>[
                                      ApexColors.primary,
                                      ApexColors.cyan,
                                    ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
