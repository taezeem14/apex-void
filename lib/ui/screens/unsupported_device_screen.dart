import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/ui/widgets/apex_button.dart';
import 'package:flutter/material.dart';

/// Fallback screen displayed whenever Flutter GPU, Impeller Vulkan, or
/// `Scene.initializeStaticResources()` cannot start on the current device.
class UnsupportedDeviceScreen extends StatefulWidget {
  const UnsupportedDeviceScreen({
    required this.error,
    required this.onRetry,
    this.onPlay2dFallback,
    super.key,
  });

  final Object error;
  final VoidCallback onRetry;
  final VoidCallback? onPlay2dFallback;

  @override
  State<UnsupportedDeviceScreen> createState() =>
      _UnsupportedDeviceScreenState();
}

class _UnsupportedDeviceScreenState extends State<UnsupportedDeviceScreen> {
  bool _showDetails = false;

  @override
  Widget build(BuildContext context) {
    final diagnosticText = widget.error.toString().trim().isEmpty
        ? 'No diagnostic detail was returned by the renderer.'
        : widget.error.toString().trim();

    return Scaffold(
      backgroundColor: ApexColors.voidBg,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const RepaintBoundary(
            child: CustomPaint(painter: _TelemetryGridPainter()),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 20,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Container(
                    decoration: ApexMetrics.panelDecoration(
                      color: ApexColors.surface,
                      cut: ApexMetrics.cutLarge,
                    ),
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Container(
                              decoration: ApexMetrics.panelDecoration(
                                color: ApexColors.accentDim,
                                borderColor: ApexColors.accent,
                                cut: 4,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  const Icon(
                                    Icons.warning_amber_sharp,
                                    size: 13,
                                    color: ApexColors.accent,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '3D UNAVAILABLE',
                                    style: ApexTextStyles.monoLabel.copyWith(
                                      color: ApexColors.accent,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.8,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              'APEX//VOID  M0//FALLBACK',
                              style: ApexTextStyles.sectionTag.copyWith(
                                color: ApexColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'DEVICE NOT SUPPORTED',
                          style: ApexTextStyles.displayTitle,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'The 3D rendering engine could not initialize on this device. '
                          'APEX//VOID requires a 64-bit arm64 Android device with '
                          'Vulkan hardware support and Flutter GPU / Impeller enabled.',
                          style: ApexTextStyles.body.copyWith(
                            color: ApexColors.textPrimary.withValues(
                              alpha: 0.82,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Divider(),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 12,
                          runSpacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            if (widget.onPlay2dFallback != null)
                              ApexButton(
                                label: 'Play 2D Arcade',
                                icon: Icons.play_arrow_sharp,
                                variant: ApexButtonVariant.acid,
                                onPressed: widget.onPlay2dFallback,
                              ),
                            ApexButton(
                              label: 'Retry',
                              icon: Icons.refresh_sharp,
                              variant: widget.onPlay2dFallback != null
                                  ? ApexButtonVariant.secondary
                                  : ApexButtonVariant.primary,
                              onPressed: widget.onRetry,
                            ),
                            ApexButton(
                              label: _showDetails
                                  ? 'Hide Diagnostics'
                                  : 'Technical Diagnostics',
                              icon: _showDetails
                                  ? Icons.expand_less_sharp
                                  : Icons.terminal_sharp,
                              variant: ApexButtonVariant.ghost,
                              active: _showDetails,
                              onPressed: () {
                                setState(() => _showDetails = !_showDetails);
                              },
                            ),
                          ],
                        ),
                        AnimatedSize(
                          duration: ApexMetrics.standard,
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: _showDetails
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 14),
                                  child: Container(
                                    width: double.infinity,
                                    decoration: ApexMetrics.panelDecoration(
                                      color: ApexColors.voidBg,
                                      borderColor: ApexColors.accent.withValues(
                                        alpha: 0.55,
                                      ),
                                      cut: 4,
                                    ),
                                    padding: const EdgeInsets.all(12),
                                    child: SelectableText(
                                      diagnosticText,
                                      style: ApexTextStyles.monoDiagnostic,
                                    ),
                                  ),
                                )
                              : const SizedBox(width: double.infinity),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TelemetryGridPainter extends CustomPainter {
  const _TelemetryGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = ApexColors.border.withValues(alpha: 0.16)
      ..strokeWidth = 1;

    const spacing = 48.0;
    for (double x = 0; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final stripePaint = Paint()
      ..color = ApexColors.accent.withValues(alpha: 0.05)
      ..strokeWidth = 18;
    canvas.drawLine(
      Offset(size.width * 0.72, -40),
      Offset(size.width + 40, size.height * 0.42),
      stripePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
