import 'dart:math' as math;

import 'package:apex_void/core/core.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/ui/widgets/telemetry_overlay.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Motorsport driving HUD overlay displaying:
/// - Top-left: brand wordmark, car name, camera mode, and live drift badge.
/// - Top-right: compact CAM, RESET, PAUSE, and STATS buttons plus optional
///   collapsible [TelemetryOverlay].
/// - Bottom-center: sharp tachometer rev arc, tabular km/h readout, bold gear
///   indicator, and horizontal nitro bar.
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
    this.redlineRpm = 7500.0,
    this.maxRpm = 8800.0,
    super.key,
  });

  /// Throttled tick notifier (~60 ms) driving live telemetry updates without
  /// calling `setState` on the parent screen every frame.
  final ValueListenable<int> hudTick;

  /// Live vehicle simulation state.
  final VehicleState vehicleState;

  /// Display name of the active vehicle (e.g. `VX-01 PHANTOM`).
  final String vehicleName;

  /// Active camera mode shown in the top-left badge.
  final CameraMode cameraMode;

  /// Live rendering frame metrics for the collapsible telemetry panel.
  final FrameMetrics metrics;

  /// Currently active rendering quality tier.
  final ResolvedQuality resolvedQuality;

  /// Whether the collapsible [TelemetryOverlay] is expanded.
  final bool statsVisible;

  final VoidCallback onCycleCamera;
  final VoidCallback onReset;
  final VoidCallback onPause;
  final VoidCallback onToggleStats;

  /// Engine RPM where the rev arc shifts to the warning accent color.
  final double redlineRpm;

  /// Full-scale RPM mapped to the end of the rev arc.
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
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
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
                      _HudActionButton(
                        icon: Icons.videocam_sharp,
                        label: 'CAM',
                        onPressed: onCycleCamera,
                      ),
                      const SizedBox(width: 6),
                      _HudActionButton(
                        icon: Icons.refresh_sharp,
                        label: 'RESET',
                        onPressed: onReset,
                      ),
                      const SizedBox(width: 6),
                      _HudActionButton(
                        icon: Icons.bar_chart_sharp,
                        label: 'STATS',
                        active: statsVisible,
                        onPressed: onToggleStats,
                      ),
                      const SizedBox(width: 6),
                      _HudActionButton(
                        icon: Icons.pause_sharp,
                        label: 'PAUSE',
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
                  builder: (BuildContext context, int _, _) =>
                      _TachometerCluster(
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
          Container(
            decoration: ApexMetrics.panelDecoration(),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text(GameConfig.appName, style: ApexTextStyles.wordmark),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      vehicleName.toUpperCase(),
                      style: ApexTextStyles.sectionTag.copyWith(
                        fontSize: 9,
                        letterSpacing: 1.6,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      color: ApexColors.primaryDim,
                      child: Text(
                        cameraLabel,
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
              return Container(
                decoration: ApexMetrics.panelDecoration(
                  color: ApexColors.accentDim,
                  borderColor: ApexColors.accent,
                  cut: ApexMetrics.cutSmall,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const SizedBox(
                      width: 6,
                      height: 6,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: ApexColors.accent),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      drifting ? 'DRIFT' : 'BANK',
                      style: ApexTextStyles.monoLabel.copyWith(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.6,
                        color: ApexColors.accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '+$score',
                      style: ApexTextStyles.monoValue.copyWith(
                        fontSize: 12,
                        color: ApexColors.textPrimary,
                      ),
                    ),
                  ],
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
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final shape = ApexMetrics.chamferBorder(
      borderColor: active ? ApexColors.primary : ApexColors.border,
    );
    final bgColor = active ? ApexColors.primaryDim : ApexColors.surfacePanel;
    final fgColor = active ? ApexColors.primary : ApexColors.textPrimary;

    return Tooltip(
      message: label,
      child: Material(
        color: bgColor,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          customBorder: shape,
          splashColor: ApexColors.primary.withValues(alpha: 0.2),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, size: 14, color: fgColor),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: ApexTextStyles.monoLabel.copyWith(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.3,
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

class _TachometerCluster extends StatelessWidget {
  const _TachometerCluster({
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

    final borderColor = isBoosting || nearRedline
        ? ApexColors.accent
        : ApexColors.borderBright;

    return Container(
      width: 212,
      decoration: ApexMetrics.panelDecoration(borderColor: borderColor),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 188,
            height: 76,
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: <Widget>[
                CustomPaint(
                  size: const Size(188, 76),
                  painter: _RevArcPainter(
                    rpmRatio: rpmRatio,
                    redlineRatio: redlineRatio,
                    isBoosting: isBoosting,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          Text(
                            safeSpeed.toString().padLeft(3, '0'),
                            style: ApexTextStyles.monoHero.copyWith(
                              fontSize: 34,
                              height: 0.95,
                              letterSpacing: 1.0,
                              color: isBoosting
                                  ? ApexColors.accent
                                  : ApexColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'KM/H',
                            style: ApexTextStyles.monoLabel.copyWith(
                              fontSize: 8,
                              letterSpacing: 1.8,
                              color: ApexColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 10),
                      Container(
                        width: 28,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: ShapeDecoration(
                          color: nearRedline
                              ? ApexColors.accentDim
                              : ApexColors.primaryDim,
                          shape: ApexMetrics.chamferBorder(
                            cut: 4,
                            borderColor: nearRedline
                                ? ApexColors.accent
                                : ApexColors.primary,
                          ),
                        ),
                        child: Text(
                          _gearText(gear),
                          style: ApexTextStyles.monoHero.copyWith(
                            fontSize: 20,
                            color: nearRedline
                                ? ApexColors.accent
                                : ApexColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Text(
                'NOS',
                style: ApexTextStyles.monoLabel.copyWith(
                  fontSize: 8,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.4,
                  color: isBoosting ? ApexColors.accent : ApexColors.textMuted,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 6,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(color: ApexColors.voidBg),
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: clampedNitro,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: isBoosting
                              ? ApexColors.accent
                              : clampedNitro > 0.2
                              ? ApexColors.primary
                              : ApexColors.textMuted,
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
    );
  }
}

class _RevArcPainter extends CustomPainter {
  const _RevArcPainter({
    required this.rpmRatio,
    required this.redlineRatio,
    required this.isBoosting,
  });

  final double rpmRatio;
  final double redlineRatio;
  final bool isBoosting;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height + 16);
    final radius = size.width * 0.45;
    const startAngle = math.pi * 1.12;
    const sweepTotal = math.pi * 0.76;
    const trackWidth = 6.0;

    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = ApexColors.voidBg
      ..style = PaintingStyle.stroke
      ..strokeWidth = trackWidth
      ..strokeCap = StrokeCap.butt;
    canvas.drawArc(rect, startAngle, sweepTotal, false, trackPaint);

    // Redline zone guide tick.
    final redlinePaint = Paint()
      ..color = ApexColors.accent.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = trackWidth
      ..strokeCap = StrokeCap.butt;
    canvas.drawArc(
      rect,
      startAngle + (sweepTotal * redlineRatio),
      sweepTotal * (1.0 - redlineRatio),
      false,
      redlinePaint,
    );

    if (rpmRatio > 0.0) {
      final normalEnd = math.min(rpmRatio, redlineRatio);
      final primaryPaint = Paint()
        ..color = isBoosting ? ApexColors.accent : ApexColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = trackWidth
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(
        rect,
        startAngle,
        sweepTotal * normalEnd,
        false,
        primaryPaint,
      );

      if (rpmRatio > redlineRatio) {
        final redPaint = Paint()
          ..color = ApexColors.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = trackWidth
          ..strokeCap = StrokeCap.butt;
        canvas.drawArc(
          rect,
          startAngle + (sweepTotal * redlineRatio),
          sweepTotal * (rpmRatio - redlineRatio),
          false,
          redPaint,
        );
      }
    }

    // Crisp motorsport tick marks along the outer edge.
    const tickCount = 12;
    final tickPaint = Paint()..strokeWidth = 1.2;
    for (var i = 0; i <= tickCount; i++) {
      final t = i / tickCount;
      final angle = startAngle + (sweepTotal * t);
      final cosA = math.cos(angle);
      final sinA = math.sin(angle);
      final inner = radius - 8.0;
      final outer = radius + 6.0;
      tickPaint.color = t >= redlineRatio
          ? ApexColors.accent.withValues(alpha: 0.85)
          : ApexColors.borderBright.withValues(alpha: 0.75);
      canvas.drawLine(
        Offset(center.dx + (cosA * inner), center.dy + (sinA * inner)),
        Offset(center.dx + (cosA * outer), center.dy + (sinA * outer)),
        tickPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RevArcPainter oldDelegate) {
    return oldDelegate.rpmRatio != rpmRatio ||
        oldDelegate.redlineRatio != redlineRatio ||
        oldDelegate.isBoosting != isBoosting;
  }
}
