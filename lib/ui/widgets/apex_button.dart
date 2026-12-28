import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:flutter/material.dart';

/// Visual variant for [ApexButton].
enum ApexButtonVariant { primary, acid, cyan, secondary, danger, ghost }

/// Sharp chamfered motorsport telemetry button with 140ms hover/press glow.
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
    Color? glowColor;

    switch (widget.variant) {
      case ApexButtonVariant.acid:
        bgColor = _pressed
            ? const Color(0xFFB5DA26)
            : _hovered
            ? const Color(0xFFE7FF75)
            : ApexColors.acid;
        borderColor = bgColor;
        fgColor = ApexColors.voidBg;
        glowColor = ApexColors.acid;
      case ApexButtonVariant.cyan:
        bgColor = _pressed
            ? const Color(0xFF00B8D4)
            : _hovered
            ? const Color(0xFF56F0FF)
            : ApexColors.cyan;
        borderColor = bgColor;
        fgColor = ApexColors.voidBg;
        glowColor = ApexColors.cyan;
      case ApexButtonVariant.primary:
        bgColor = _pressed
            ? const Color(0xFF7D49E0)
            : _hovered
            ? const Color(0xFFBC92FF)
            : ApexColors.primary;
        borderColor = bgColor;
        fgColor = ApexColors.voidBg;
        glowColor = ApexColors.primary;
      case ApexButtonVariant.danger:
        bgColor = _pressed
            ? ApexColors.accent.withValues(alpha: 0.34)
            : widget.active || _hovered
            ? ApexColors.accent.withValues(alpha: 0.22)
            : ApexColors.accentDim;
        borderColor = ApexColors.accent;
        fgColor = ApexColors.accent;
        glowColor = widget.active ? ApexColors.accent : null;
      case ApexButtonVariant.ghost:
        bgColor = _pressed
            ? ApexColors.cyan.withValues(alpha: 0.16)
            : widget.active
            ? ApexColors.cyanDim
            : _hovered
            ? ApexColors.surfaceElevated.withValues(alpha: 0.85)
            : Colors.transparent;
        borderColor = widget.active ? ApexColors.cyan : Colors.transparent;
        fgColor = widget.active ? ApexColors.cyan : ApexColors.textMuted;
      case ApexButtonVariant.secondary:
        bgColor = _pressed
            ? ApexColors.primaryDim
            : widget.active
            ? ApexColors.cyanDim
            : _hovered
            ? ApexColors.surfaceElevated
            : ApexColors.surfacePanel;
        borderColor = widget.active
            ? ApexColors.cyan
            : _hovered
            ? ApexColors.borderBright
            : ApexColors.border;
        fgColor = widget.active ? ApexColors.cyan : ApexColors.textPrimary;
        glowColor = widget.active ? ApexColors.cyan : null;
    }

    final shape = ApexMetrics.chamferBorder(
      cut: widget.cut,
      borderColor: enabled
          ? borderColor
          : ApexColors.border.withValues(alpha: 0.4),
      borderWidth: widget.active ? 1.4 : 1.0,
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
              duration: ApexMetrics.fast,
              curve: Curves.easeOutCubic,
              decoration: ShapeDecoration(
                color: bgColor,
                shape: shape,
                shadows: enabled && glowColor != null
                    ? <BoxShadow>[
                        BoxShadow(
                          color: glowColor.withValues(
                            alpha: _pressed ? 0.40 : 0.22,
                          ),
                          blurRadius: _pressed ? 16 : 10,
                        ),
                      ]
                    : null,
              ),
              padding: padding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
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
                      fontSize: widget.compact ? 10 : 12,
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

/// Sharp-edged segmented selector strip for quality tiers, biomes, and toggles.
class ApexSegmentStrip<T> extends StatelessWidget {
  const ApexSegmentStrip({
    required this.options,
    required this.selected,
    required this.onSelected,
    this.caption,
    this.activeColor = ApexColors.cyan,
    super.key,
  });

  final List<ApexSegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final String? caption;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final outerShape = ApexMetrics.chamferBorder(
      borderColor: ApexColors.borderBright,
    );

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
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                decoration: const BoxDecoration(
                  color: ApexColors.surfaceElevated,
                  border: Border(right: BorderSide(color: ApexColors.border)),
                ),
                child: Text(
                  caption!.toUpperCase(),
                  style: ApexTextStyles.monoLabel.copyWith(
                    fontSize: 8.5,
                    letterSpacing: 1.3,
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
              Expanded(
                child: _SegmentCell(
                  label: options[i].label,
                  selected: options[i].value == selected,
                  activeColor: activeColor,
                  onTap: () => onSelected(options[i].value),
                ),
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
    required this.activeColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: ApexMetrics.fast,
        curve: Curves.easeOutCubic,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        color: selected ? activeColor : Colors.transparent,
        child: Text(
          label.toUpperCase(),
          style: ApexTextStyles.monoLabel.copyWith(
            fontSize: 9,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.9,
            color: selected ? ApexColors.voidBg : ApexColors.textMuted,
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
