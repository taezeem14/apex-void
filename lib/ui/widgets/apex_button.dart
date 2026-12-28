import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:flutter/material.dart';

/// Visual variant for [ApexButton].
enum ApexButtonVariant { primary, secondary, danger, ghost }

/// Sharp chamfered motorsport telemetry button with 160ms transitions.
class ApexButton extends StatefulWidget {
  const ApexButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = ApexButtonVariant.secondary,
    this.active = false,
    this.compact = false,
    this.cut = ApexMetrics.cutSmall,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final ApexButtonVariant variant;
  final bool active;
  final bool compact;
  final double cut;

  @override
  State<ApexButton> createState() => _ApexButtonState();
}

class _ApexButtonState extends State<ApexButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;

    final Color bgColor;
    final Color borderColor;
    final Color fgColor;

    switch (widget.variant) {
      case ApexButtonVariant.primary:
        bgColor = _pressed
            ? const Color(0xFF7F4FE0)
            : _hovered
            ? const Color(0xFFB187FF)
            : ApexColors.primary;
        borderColor = bgColor;
        fgColor = ApexColors.voidBg;
      case ApexButtonVariant.danger:
        bgColor = _pressed
            ? ApexColors.accent.withValues(alpha: 0.30)
            : widget.active || _hovered
            ? ApexColors.accent.withValues(alpha: 0.18)
            : ApexColors.accentDim;
        borderColor = ApexColors.accent;
        fgColor = ApexColors.accent;
      case ApexButtonVariant.ghost:
        bgColor = _pressed
            ? ApexColors.primary.withValues(alpha: 0.18)
            : widget.active
            ? ApexColors.primaryDim
            : _hovered
            ? ApexColors.surfaceElevated.withValues(alpha: 0.85)
            : Colors.transparent;
        borderColor = widget.active ? ApexColors.primary : Colors.transparent;
        fgColor = widget.active ? ApexColors.textPrimary : ApexColors.textMuted;
      case ApexButtonVariant.secondary:
        bgColor = _pressed
            ? ApexColors.primaryDim
            : widget.active
            ? ApexColors.primaryDim
            : _hovered
            ? ApexColors.surfaceElevated
            : ApexColors.surfacePanel;
        borderColor = widget.active
            ? ApexColors.primary
            : _hovered
            ? ApexColors.borderBright
            : ApexColors.border;
        fgColor = ApexColors.textPrimary;
    }

    final shape = ApexMetrics.chamferBorder(
      cut: widget.cut,
      borderColor: enabled
          ? borderColor
          : ApexColors.border.withValues(alpha: 0.4),
    );

    final padding = widget.compact
        ? const EdgeInsets.symmetric(horizontal: 11, vertical: 7)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 11);

    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: Material(
          color: Colors.transparent,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onPressed,
            onHighlightChanged: (v) {
              if (_pressed != v) setState(() => _pressed = v);
            },
            splashColor: fgColor.withValues(alpha: 0.14),
            highlightColor: Colors.transparent,
            customBorder: shape,
            child: AnimatedContainer(
              duration: ApexMetrics.standard,
              curve: Curves.easeOutCubic,
              decoration: ShapeDecoration(color: bgColor, shape: shape),
              padding: padding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (widget.icon != null) ...<Widget>[
                    Icon(
                      widget.icon,
                      size: widget.compact ? 13 : 15,
                      color: fgColor,
                    ),
                    SizedBox(width: widget.compact ? 6 : 8),
                  ],
                  Text(
                    widget.label.toUpperCase(),
                    style: ApexTextStyles.buttonLabel.copyWith(
                      color: fgColor,
                      fontSize: widget.compact ? 10 : 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Option entry for [ApexSegmentStrip].
class ApexSegmentOption<T> {
  const ApexSegmentOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// Sharp-edged segmented selector strip for quality tiers and HUD toggles.
class ApexSegmentStrip<T> extends StatelessWidget {
  const ApexSegmentStrip({
    required this.options,
    required this.selected,
    required this.onSelected,
    this.caption,
    super.key,
  });

  final List<ApexSegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final outerShape = ApexMetrics.chamferBorder();

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: ApexColors.surfacePanel,
        shape: outerShape,
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: outerShape),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (caption != null)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: const BoxDecoration(
                  color: ApexColors.surfaceElevated,
                  border: Border(right: BorderSide(color: ApexColors.border)),
                ),
                child: Text(
                  caption!.toUpperCase(),
                  style: ApexTextStyles.monoLabel.copyWith(
                    fontSize: 9,
                    letterSpacing: 1.6,
                    color: ApexColors.textMuted,
                  ),
                ),
              ),
            for (var i = 0; i < options.length; i++) ...<Widget>[
              if (i > 0)
                const SizedBox(
                  width: 1,
                  height: 22,
                  child: ColoredBox(color: ApexColors.border),
                ),
              _SegmentCell(
                label: options[i].label,
                selected: options[i].value == selected,
                onTap: () => onSelected(options[i].value),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SegmentCell extends StatelessWidget {
  const _SegmentCell({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: ApexMetrics.standard,
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        color: selected ? ApexColors.primary : Colors.transparent,
        child: Text(
          label.toUpperCase(),
          style: ApexTextStyles.monoLabel.copyWith(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
            color: selected ? ApexColors.voidBg : ApexColors.textMuted,
          ),
        ),
      ),
    );
  }
}
