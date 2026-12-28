import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

abstract final class _PadBit {
  static const int steerLeft = 1 << 0;
  static const int steerRight = 1 << 1;
  static const int gas = 1 << 2;
  static const int brake = 1 << 3;
  static const int handbrake = 1 << 4;
  static const int nitro = 1 << 5;
  static const int shiftDown = 1 << 6;
  static const int shiftUp = 1 << 7;
}

enum _ControlSlot {
  steerLeft(_PadBit.steerLeft),
  steerRight(_PadBit.steerRight),
  gas(_PadBit.gas),
  brake(_PadBit.brake),
  handbrake(_PadBit.handbrake),
  nitro(_PadBit.nitro),
  shiftDown(_PadBit.shiftDown),
  shiftUp(_PadBit.shiftUp);

  const _ControlSlot(this.bit);

  final int bit;
}

/// Multi-touch [Listener]-based neon racing pad overlay mutating [input]
/// directly with zero per-frame allocations.
class TouchControls extends StatefulWidget {
  const TouchControls({
    required this.input,
    required this.autoGearbox,
    required this.nitroFuelListenable,
    this.enabled = true,
    this.onShiftUp,
    this.onShiftDown,
    super.key,
  });

  final VehicleInput input;
  final bool autoGearbox;
  final ValueListenable<double> nitroFuelListenable;
  final bool enabled;
  final VoidCallback? onShiftUp;
  final VoidCallback? onShiftDown;

  @override
  State<TouchControls> createState() => _TouchControlsState();
}

class _TouchControlsState extends State<TouchControls> {
  final Map<int, _ControlSlot> _activePointers = <int, _ControlSlot>{};
  final ValueNotifier<int> _pressedMask = ValueNotifier<int>(0);
  double _steeringClusterWidth = 1.0;

  @override
  void didUpdateWidget(covariant TouchControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && oldWidget.enabled) {
      _clearAll();
    } else if (widget.autoGearbox && !oldWidget.autoGearbox) {
      _clearShiftPointers();
    }
  }

  @override
  void dispose() {
    _clearAll(notify: false);
    _pressedMask.dispose();
    super.dispose();
  }

  void _clearShiftPointers() {
    var removed = false;
    _activePointers.removeWhere((_, slot) {
      if (slot == _ControlSlot.shiftDown || slot == _ControlSlot.shiftUp) {
        removed = true;
        return true;
      }
      return false;
    });
    if (removed) {
      _syncInput();
    }
  }

  void _clearAll({bool notify = true}) {
    _activePointers.clear();
    final input = widget.input;
    input.throttle = 0.0;
    input.brake = 0.0;
    input.steer = 0.0;
    input.handbrake = false;
    input.nitro = false;
    if (notify) {
      _pressedMask.value = 0;
    }
  }

  void _setPointer(int pointerId, _ControlSlot slot) {
    if (!widget.enabled) {
      return;
    }
    final prev = _activePointers[pointerId];
    if (prev == slot) {
      return;
    }
    _activePointers[pointerId] = slot;

    if (prev == null) {
      if (slot == _ControlSlot.shiftUp) {
        widget.input.shiftUp = true;
        widget.onShiftUp?.call();
      } else if (slot == _ControlSlot.shiftDown) {
        widget.input.shiftDown = true;
        widget.onShiftDown?.call();
      }
    }

    _syncInput();
  }

  void _releasePointer(int pointerId) {
    if (_activePointers.remove(pointerId) != null) {
      _syncInput();
    }
  }

  void _syncInput() {
    var mask = 0;
    for (final slot in _activePointers.values) {
      mask |= slot.bit;
    }

    final steerLeft = (mask & _PadBit.steerLeft) != 0;
    final steerRight = (mask & _PadBit.steerRight) != 0;
    final double steer;
    if (steerLeft == steerRight) {
      steer = 0.0;
    } else if (steerLeft) {
      steer = -1.0;
    } else {
      steer = 1.0;
    }

    final input = widget.input;
    input.steer = steer;
    input.throttle = (mask & _PadBit.gas) != 0 ? 1.0 : 0.0;
    input.brake = (mask & _PadBit.brake) != 0 ? 1.0 : 0.0;
    input.handbrake = (mask & _PadBit.handbrake) != 0;
    input.nitro = (mask & _PadBit.nitro) != 0;

    if (_pressedMask.value != mask) {
      _pressedMask.value = mask;
    }
  }

  _ControlSlot _steeringSlotForLocalX(double dx) {
    return dx < (_steeringClusterWidth * 0.5)
        ? _ControlSlot.steerLeft
        : _ControlSlot.steerRight;
  }

  void _handleSteerDown(PointerDownEvent event) {
    _setPointer(event.pointer, _steeringSlotForLocalX(event.localPosition.dx));
  }

  void _handleSteerMove(PointerMoveEvent event) {
    if (!_activePointers.containsKey(event.pointer)) {
      return;
    }
    final existing = _activePointers[event.pointer];
    if (existing != _ControlSlot.steerLeft &&
        existing != _ControlSlot.steerRight) {
      return;
    }
    _setPointer(event.pointer, _steeringSlotForLocalX(event.localPosition.dx));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: IgnorePointer(
        ignoring: !widget.enabled,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              _buildSteeringCluster(),
              _buildRightPedalCluster(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSteeringCluster() {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints _) {
        const padWidth = 86.0;
        const padGap = 10.0;
        const totalWidth = (padWidth * 2) + padGap;
        _steeringClusterWidth = totalWidth;

        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _handleSteerDown,
          onPointerMove: _handleSteerMove,
          onPointerUp: (PointerUpEvent e) => _releasePointer(e.pointer),
          onPointerCancel: (PointerCancelEvent e) => _releasePointer(e.pointer),
          child: SizedBox(
            width: totalWidth,
            height: 92,
            child: ValueListenableBuilder<int>(
              valueListenable: _pressedMask,
              builder: (BuildContext context, int mask, _) {
                return Row(
                  children: <Widget>[
                    _SteerPad(
                      width: padWidth,
                      height: 92,
                      label: 'LEFT',
                      icon: Icons.chevron_left_sharp,
                      active: (mask & _PadBit.steerLeft) != 0,
                    ),
                    const SizedBox(width: padGap),
                    _SteerPad(
                      width: padWidth,
                      height: 92,
                      label: 'RIGHT',
                      icon: Icons.chevron_right_sharp,
                      active: (mask & _PadBit.steerRight) != 0,
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildRightPedalCluster() {
    return ValueListenableBuilder<int>(
      valueListenable: _pressedMask,
      builder: (BuildContext context, int mask, _) {
        final gasActive = (mask & _PadBit.gas) != 0;
        final brakeActive = (mask & _PadBit.brake) != 0;
        final driftActive = (mask & _PadBit.handbrake) != 0;
        final nitroActive = (mask & _PadBit.nitro) != 0;
        final shiftDownActive = (mask & _PadBit.shiftDown) != 0;
        final shiftUpActive = (mask & _PadBit.shiftUp) != 0;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            if (!widget.autoGearbox) ...<Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _TouchPad(
                    slot: _ControlSlot.shiftDown,
                    width: 56,
                    height: 36,
                    onDown: _setPointer,
                    onRelease: _releasePointer,
                    active: shiftDownActive,
                    borderColor: shiftDownActive
                        ? ApexColors.cyan
                        : ApexColors.borderBright,
                    fillColor: shiftDownActive
                        ? ApexColors.cyanDim
                        : ApexColors.voidBg.withValues(alpha: 0.72),
                    child: Text(
                      '−',
                      style: ApexTextStyles.monoHero.copyWith(
                        fontSize: 18,
                        color: shiftDownActive
                            ? ApexColors.cyan
                            : ApexColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _TouchPad(
                    slot: _ControlSlot.shiftUp,
                    width: 56,
                    height: 36,
                    onDown: _setPointer,
                    onRelease: _releasePointer,
                    active: shiftUpActive,
                    borderColor: shiftUpActive
                        ? ApexColors.cyan
                        : ApexColors.borderBright,
                    fillColor: shiftUpActive
                        ? ApexColors.cyanDim
                        : ApexColors.voidBg.withValues(alpha: 0.72),
                    child: Text(
                      '+',
                      style: ApexTextStyles.monoHero.copyWith(
                        fontSize: 18,
                        color: shiftUpActive
                            ? ApexColors.cyan
                            : ApexColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    ValueListenableBuilder<double>(
                      valueListenable: widget.nitroFuelListenable,
                      builder: (BuildContext context, double fuel, _) {
                        final clampedFuel = fuel.clamp(0.0, 1.0);
                        final charged = clampedFuel > 0.2;
                        final border = nitroActive
                            ? ApexColors.acid
                            : charged
                            ? ApexColors.cyan
                            : ApexColors.border;
                        final bg = nitroActive
                            ? ApexColors.cyan.withValues(alpha: 0.34)
                            : charged
                            ? ApexColors.cyanDim.withValues(alpha: 0.84)
                            : ApexColors.voidBg.withValues(alpha: 0.72);
                        return _TouchPad(
                          slot: _ControlSlot.nitro,
                          width: 80,
                          height: 46,
                          onDown: _setPointer,
                          onRelease: _releasePointer,
                          active: nitroActive,
                          borderColor: border,
                          fillColor: bg,
                          glowColor: charged ? ApexColors.cyan : null,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Text(
                                'NOS',
                                style: ApexTextStyles.cardTitle.copyWith(
                                  fontSize: 12,
                                  color: nitroActive
                                      ? ApexColors.acid
                                      : charged
                                      ? ApexColors.cyan
                                      : ApexColors.textMuted,
                                ),
                              ),
                              const SizedBox(height: 4),
                              SizedBox(
                                width: 58,
                                height: 4,
                                child: DecoratedBox(
                                  decoration: const BoxDecoration(
                                    color: ApexColors.voidBg,
                                  ),
                                  child: FractionallySizedBox(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: clampedFuel,
                                    child: ColoredBox(
                                      color: nitroActive
                                          ? ApexColors.acid
                                          : charged
                                          ? ApexColors.cyan
                                          : ApexColors.textMuted,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    _TouchPad(
                      slot: _ControlSlot.handbrake,
                      width: 80,
                      height: 44,
                      onDown: _setPointer,
                      onRelease: _releasePointer,
                      active: driftActive,
                      borderColor: driftActive
                          ? ApexColors.amber
                          : ApexColors.borderBright,
                      fillColor: driftActive
                          ? ApexColors.amber.withValues(alpha: 0.28)
                          : ApexColors.voidBg.withValues(alpha: 0.72),
                      glowColor: driftActive ? ApexColors.amber : null,
                      child: Text(
                        'DRIFT',
                        style: ApexTextStyles.cardTitle.copyWith(
                          fontSize: 11,
                          color: driftActive
                              ? ApexColors.amber
                              : ApexColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                _TouchPad(
                  slot: _ControlSlot.brake,
                  width: 66,
                  height: 68,
                  onDown: _setPointer,
                  onRelease: _releasePointer,
                  active: brakeActive,
                  borderColor: brakeActive
                      ? ApexColors.accent
                      : ApexColors.borderBright,
                  fillColor: brakeActive
                      ? ApexColors.accent.withValues(alpha: 0.34)
                      : ApexColors.voidBg.withValues(alpha: 0.72),
                  glowColor: brakeActive ? ApexColors.accent : null,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        Icons.keyboard_double_arrow_down_sharp,
                        size: 18,
                        color: brakeActive
                            ? ApexColors.accent
                            : ApexColors.textMuted,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'BRK',
                        style: ApexTextStyles.cardTitle.copyWith(
                          fontSize: 10,
                          color: brakeActive
                              ? ApexColors.accent
                              : ApexColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _TouchPad(
                  slot: _ControlSlot.gas,
                  width: 82,
                  height: 112,
                  onDown: _setPointer,
                  onRelease: _releasePointer,
                  active: gasActive,
                  borderColor: gasActive
                      ? ApexColors.acid
                      : ApexColors.acid.withValues(alpha: 0.65),
                  fillColor: gasActive
                      ? ApexColors.acid.withValues(alpha: 0.38)
                      : ApexColors.acidDim.withValues(alpha: 0.80),
                  glowColor: ApexColors.acid,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        Icons.keyboard_double_arrow_up_sharp,
                        size: 24,
                        color: gasActive ? ApexColors.voidBg : ApexColors.acid,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'GAS',
                        style: ApexTextStyles.cardTitle.copyWith(
                          fontSize: 14,
                          color: gasActive
                              ? ApexColors.voidBg
                              : ApexColors.acid,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _SteerPad extends StatelessWidget {
  const _SteerPad({
    required this.width,
    required this.height,
    required this.label,
    required this.icon,
    required this.active,
  });

  final double width;
  final double height;
  final String label;
  final IconData icon;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final borderColor = active ? ApexColors.cyan : ApexColors.borderBright;
    final fillColor = active
        ? ApexColors.cyan.withValues(alpha: 0.28)
        : ApexColors.voidBg.withValues(alpha: 0.72);
    final fgColor = active ? ApexColors.cyan : ApexColors.textMuted;

    return Container(
      width: width,
      height: height,
      decoration: ShapeDecoration(
        color: fillColor,
        shape: ApexMetrics.chamferBorder(
          cut: ApexMetrics.cutMedium,
          borderColor: borderColor,
          borderWidth: active ? 1.6 : 1.0,
        ),
        shadows: active
            ? <BoxShadow>[
                BoxShadow(
                  color: ApexColors.cyan.withValues(alpha: 0.30),
                  blurRadius: 12,
                ),
              ]
            : null,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: 32, color: fgColor),
          Text(
            label,
            style: ApexTextStyles.monoLabel.copyWith(
              fontSize: 8.5,
              color: fgColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _TouchPad extends StatelessWidget {
  const _TouchPad({
    required this.slot,
    required this.width,
    required this.height,
    required this.onDown,
    required this.onRelease,
    required this.active,
    required this.borderColor,
    required this.fillColor,
    required this.child,
    this.glowColor,
  });

  final _ControlSlot slot;
  final double width;
  final double height;
  final void Function(int pointerId, _ControlSlot slot) onDown;
  final void Function(int pointerId) onRelease;
  final bool active;
  final Color borderColor;
  final Color fillColor;
  final Color? glowColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (PointerDownEvent event) => onDown(event.pointer, slot),
      onPointerUp: (PointerUpEvent event) => onRelease(event.pointer),
      onPointerCancel: (PointerCancelEvent event) => onRelease(event.pointer),
      child: Container(
        width: width,
        height: height,
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: fillColor,
          shape: ApexMetrics.chamferBorder(
            borderColor: borderColor,
            borderWidth: active ? 1.6 : 1.0,
          ),
          shadows: glowColor != null
              ? <BoxShadow>[
                  BoxShadow(
                    color: glowColor!.withValues(alpha: active ? 0.36 : 0.16),
                    blurRadius: active ? 14 : 8,
                  ),
                ]
              : null,
        ),
        child: child,
      ),
    );
  }
}
