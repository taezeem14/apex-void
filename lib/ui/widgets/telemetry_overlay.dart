import 'package:apex_void/core/core.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:flutter/material.dart';

/// Compact sharp-edged telemetry console showing live rendering metrics in
/// tabular monospace numerals.
class TelemetryOverlay extends StatelessWidget {
  const TelemetryOverlay({
    required this.metrics,
    required this.resolvedQuality,
    super.key,
  });

  final FrameMetrics metrics;
  final ResolvedQuality resolvedQuality;

  @override
  Widget build(BuildContext context) {
    final hasFrames = metrics.frameCount > 0;
    final belowFloor = hasFrames && metrics.fps < GameConfig.floorFpsLow;
    final fpsText = hasFrames ? metrics.fps.toStringAsFixed(1) : '--.-';
    final frameMsText = hasFrames
        ? metrics.frameTimeMs.toStringAsFixed(2)
        : '--.--';
    final cpuMsText = hasFrames ? metrics.cpuMs.toStringAsFixed(2) : '--.--';
    final statusColor = belowFloor ? ApexColors.accent : ApexColors.primary;

    return Container(
      width: 196,
      decoration: ApexMetrics.panelDecoration(
        color: ApexColors.surfacePanel,
        borderColor: belowFloor ? ApexColors.accent : ApexColors.border,
        cut: ApexMetrics.cutMedium,
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              SizedBox(
                width: 6,
                height: 6,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: statusColor),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'TELEMETRY // LIVE',
                  style: ApexTextStyles.monoLabel.copyWith(
                    fontSize: 9,
                    letterSpacing: 1.5,
                    color: ApexColors.textMuted,
                  ),
                ),
              ),
              Text(
                resolvedQuality.name.toUpperCase(),
                style: ApexTextStyles.monoLabel.copyWith(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: statusColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            decoration: const BoxDecoration(
              color: ApexColors.voidBg,
              border: Border(
                left: BorderSide(color: ApexColors.primary, width: 2),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  'FPS',
                  style: ApexTextStyles.monoLabel.copyWith(
                    fontSize: 9,
                    color: belowFloor
                        ? ApexColors.accent
                        : ApexColors.textMuted,
                  ),
                ),
                Text(
                  fpsText,
                  style: ApexTextStyles.monoHero.copyWith(
                    color: belowFloor
                        ? ApexColors.accent
                        : ApexColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _MetricRow(
            label: 'FRAME MS',
            value: frameMsText,
            highlight: belowFloor,
          ),
          const SizedBox(height: 4),
          _MetricRow(label: 'CPU MS', value: cpuMsText),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Divider(height: 1),
          ),
          _MetricRow(label: 'DRAWS', value: metrics.draws.toString()),
          const SizedBox(height: 4),
          _MetricRow(label: 'INST', value: metrics.instances.toString()),
          const SizedBox(height: 4),
          _MetricRow(label: 'VERTS', value: metrics.vertices.toString()),
          const SizedBox(height: 4),
          _MetricRow(label: 'BATCHES', value: metrics.batches.toString()),
        ],
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Text(label, style: ApexTextStyles.monoLabel),
        Text(
          value,
          style: ApexTextStyles.monoValue.copyWith(
            fontSize: 12,
            color: highlight ? ApexColors.accent : ApexColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
