import 'package:apex_void/meta/meta.dart';
import 'package:apex_void/ui/controllers/game_controller.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/ui/widgets/apex_button.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:flutter/material.dart';

/// 8-car Garage with live upgraded spec bars, paint/metallic/matte editor,
/// 5 wheel styles, and 5 performance upgrade categories (zero ads/IAP).
class GarageScreen extends StatefulWidget {
  const GarageScreen({required this.controller, super.key});

  final GameController controller;

  @override
  State<GarageScreen> createState() => _GarageScreenState();
}

class _GarageScreenState extends State<GarageScreen> {
  late String _viewingCarId;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _viewingCarId = widget.controller.snapshot.garage.selectedCarId;
  }

  void _showStatus(String msg) {
    setState(() => _statusMessage = msg);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (BuildContext context, _) {
        final snap = widget.controller.snapshot;
        final garage = snap.garage;
        final baseSpec =
            GarageState.specById(_viewingCarId) ?? VehicleSpec.phantom;
        final owned = garage.ownsCar(baseSpec.id);
        final selected = garage.selectedCarId == baseSpec.id;
        final custom = garage.customizationFor(baseSpec.id);
        final tuned = owned ? custom.applyTo(baseSpec) : baseSpec;

        return Scaffold(
          backgroundColor: ApexColors.voidBg,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // Top bar.
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Text('GARAGE', style: ApexTextStyles.wordmark),
                          Text(
                            _statusMessage ??
                                'CREDITS: ${snap.credits} CR • ZERO ADS / IAP',
                            style: ApexTextStyles.monoLabel.copyWith(
                              color: ApexColors.primary,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            color: ApexColors.primaryDim,
                            child: Text(
                              '${snap.credits} CR',
                              style: ApexTextStyles.monoValue.copyWith(
                                color: ApexColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ApexButton(
                            label: 'BACK',
                            compact: true,
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Row(
                      children: <Widget>[
                        // Car roster list.
                        SizedBox(
                          width: 210,
                          child: ListView.builder(
                            itemCount: VehicleSpec.roster.length,
                            itemBuilder: (BuildContext context, int i) {
                              final car = VehicleSpec.roster[i];
                              final isViewing = car.id == baseSpec.id;
                              final isOwned = garage.ownsCar(car.id);
                              final isEquipped = garage.selectedCarId == car.id;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: InkWell(
                                  onTap: () => setState(() {
                                    _viewingCarId = car.id;
                                    _statusMessage = null;
                                  }),
                                  child: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: ApexMetrics.panelDecoration(
                                      color: isViewing
                                          ? ApexColors.primaryDim
                                          : ApexColors.surface,
                                      borderColor: isViewing
                                          ? ApexColors.primary
                                          : ApexColors.border,
                                      cut: ApexMetrics.cutSmall,
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        Container(
                                          width: 8,
                                          height: 26,
                                          color: Color(car.primaryHex),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: <Widget>[
                                              Text(
                                                car.name,
                                                style: ApexTextStyles.monoValue
                                                    .copyWith(fontSize: 10),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              Text(
                                                isEquipped
                                                    ? 'EQUIPPED'
                                                    : (isOwned
                                                          ? 'OWNED'
                                                          : '${car.price} CR'),
                                                style: ApexTextStyles.monoLabel
                                                    .copyWith(
                                                      fontSize: 9,
                                                      color: isEquipped
                                                          ? ApexColors.primary
                                                          : ApexColors
                                                                .textMuted,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Center: car preview + spec bars + action button.
                        Expanded(
                          child: Container(
                            decoration: ApexMetrics.panelDecoration(
                              color: ApexColors.surface,
                              borderColor: ApexColors.borderBright,
                            ),
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: Color(custom.paint.colorHex),
                                        border: Border.all(
                                          color: ApexColors.borderBright,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            baseSpec.name,
                                            style: ApexTextStyles.wordmark,
                                          ),
                                          Text(
                                            baseSpec.tagline,
                                            style: ApexTextStyles.body.copyWith(
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                _SpecBar(
                                  'POWER',
                                  (tuned.peakTorqueNm / 1150.0).clamp(0, 1),
                                  '${tuned.peakTorqueNm.round()} NM',
                                ),
                                _SpecBar(
                                  'GRIP',
                                  (tuned.tyreGripMu / 1.65).clamp(0, 1),
                                  tuned.tyreGripMu.toStringAsFixed(2),
                                ),
                                _SpecBar(
                                  'BRAKE',
                                  (tuned.maxBrakeForce / 31000.0).clamp(0, 1),
                                  '${(tuned.maxBrakeForce / 1000).toStringAsFixed(1)} kN',
                                ),
                                _SpecBar(
                                  'NITRO',
                                  (tuned.nitroBoostForce / 14500.0).clamp(0, 1),
                                  '${(tuned.nitroBoostForce / 1000).toStringAsFixed(1)} kN',
                                ),
                                _SpecBar(
                                  'WEIGHT',
                                  (1.0 - (tuned.massKg - 1050) / 600).clamp(
                                    0.1,
                                    1,
                                  ),
                                  '${tuned.massKg.round()} KG',
                                ),
                                const Spacer(),
                                if (!owned)
                                  ApexButton(
                                    label: 'BUY FOR ${baseSpec.price} CR',
                                    variant: ApexButtonVariant.primary,
                                    onPressed: () {
                                      final res = widget.controller.buyCar(
                                        baseSpec.id,
                                      );
                                      _showStatus(
                                        res.succeeded
                                            ? 'PURCHASED ${baseSpec.name}!'
                                            : 'INSUFFICIENT CREDITS (${baseSpec.price} CR NEEDED)',
                                      );
                                    },
                                  )
                                else if (!selected)
                                  ApexButton(
                                    label: 'EQUIP VEHICLE',
                                    variant: ApexButtonVariant.primary,
                                    onPressed: () {
                                      widget.controller.selectCar(baseSpec.id);
                                      _showStatus('EQUIPPED ${baseSpec.name}');
                                    },
                                  )
                                else
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    color: ApexColors.primaryDim,
                                    child: Text(
                                      'ACTIVE RACE VEHICLE',
                                      style: ApexTextStyles.monoValue.copyWith(
                                        color: ApexColors.primary,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Right: Paint, Wheels, Upgrades.
                        Expanded(
                          child: Container(
                            decoration: ApexMetrics.panelDecoration(
                              color: ApexColors.surface,
                            ),
                            padding: const EdgeInsets.all(12),
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  const Text(
                                    'PAINT',
                                    style: ApexTextStyles.sectionTag,
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: <Widget>[
                                      for (final preset in CarPaint.presets)
                                        InkWell(
                                          onTap: owned
                                              ? () => widget.controller
                                                    .updatePaint(
                                                      baseSpec.id,
                                                      custom.paint.copyWith(
                                                        colorHex:
                                                            preset.colorHex,
                                                        metallic:
                                                            preset.metallic,
                                                        matte: preset.matte,
                                                      ),
                                                    )
                                              : null,
                                          child: Container(
                                            width: 24,
                                            height: 24,
                                            decoration: BoxDecoration(
                                              color: Color(preset.colorHex),
                                              border: Border.all(
                                                color:
                                                    custom.paint.colorHex ==
                                                        preset.colorHex
                                                    ? ApexColors.textPrimary
                                                    : ApexColors.border,
                                                width:
                                                    custom.paint.colorHex ==
                                                        preset.colorHex
                                                    ? 2
                                                    : 1,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: <Widget>[
                                      Text(
                                        'METALLIC',
                                        style: ApexTextStyles.monoLabel
                                            .copyWith(fontSize: 9),
                                      ),
                                      Expanded(
                                        child: Slider(
                                          value: custom.paint.metallic,
                                          activeColor: ApexColors.primary,
                                          onChanged: owned
                                              ? (double v) => widget.controller
                                                    .updatePaint(
                                                      baseSpec.id,
                                                      custom.paint.copyWith(
                                                        metallic: v,
                                                      ),
                                                    )
                                              : null,
                                        ),
                                      ),
                                      ApexButton(
                                        label: custom.paint.matte
                                            ? 'MATTE'
                                            : 'GLOSS',
                                        active: custom.paint.matte,
                                        compact: true,
                                        onPressed: owned
                                            ? () =>
                                                  widget.controller.updatePaint(
                                                    baseSpec.id,
                                                    custom.paint.copyWith(
                                                      matte:
                                                          !custom.paint.matte,
                                                    ),
                                                  )
                                            : null,
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 12),
                                  const Text(
                                    'WHEELS',
                                    style: ApexTextStyles.sectionTag,
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: <Widget>[
                                      for (final w in WheelStyle.values)
                                        ApexButton(
                                          label:
                                              garage.ownsWheel(baseSpec.id, w)
                                              ? w.name.toUpperCase()
                                              : '${w.name.toUpperCase()} (${Economy.wheelPrice(w)})',
                                          active: custom.wheelStyle == w,
                                          compact: true,
                                          onPressed: owned
                                              ? () {
                                                  final res = widget.controller
                                                      .buyOrEquipWheel(
                                                        baseSpec.id,
                                                        w,
                                                      );
                                                  if (!res.succeeded) {
                                                    _showStatus(
                                                      'NEED ${res.cost} CR',
                                                    );
                                                  }
                                                }
                                              : null,
                                        ),
                                    ],
                                  ),
                                  const Divider(height: 14),
                                  const Text(
                                    'UPGRADES (LVL 0–5)',
                                    style: ApexTextStyles.sectionTag,
                                  ),
                                  const SizedBox(height: 6),
                                  for (final cat in UpgradeCategory.values)
                                    _UpgradeRow(
                                      category: cat,
                                      level: custom.upgrades.levelFor(cat),
                                      cost:
                                          custom.upgrades.levelFor(cat) >=
                                              maxUpgradeLevel
                                          ? 0
                                          : Economy.upgradePrice(
                                              baseSpec,
                                              cat,
                                              custom.upgrades.levelFor(cat) + 1,
                                            ),
                                      enabled: owned,
                                      onBuy: () {
                                        final res = widget.controller
                                            .buyUpgrade(baseSpec.id, cat);
                                        _showStatus(
                                          res.succeeded
                                              ? '${cat.name.toUpperCase()} UPGRADED!'
                                              : 'NEED ${res.cost} CR',
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SpecBar extends StatelessWidget {
  const _SpecBar(this.label, this.fraction, this.valueText);

  final String label;
  final double fraction;
  final String valueText;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                label,
                style: ApexTextStyles.monoLabel.copyWith(fontSize: 9),
              ),
              Text(
                valueText,
                style: ApexTextStyles.monoLabel.copyWith(
                  fontSize: 9,
                  color: ApexColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          LinearProgressIndicator(
            value: fraction,
            minHeight: 5,
            color: ApexColors.primary,
            backgroundColor: ApexColors.voidBg,
            borderRadius: ApexMetrics.sharpRadius,
          ),
        ],
      ),
    );
  }
}

class _UpgradeRow extends StatelessWidget {
  const _UpgradeRow({
    required this.category,
    required this.level,
    required this.cost,
    required this.enabled,
    required this.onBuy,
  });

  final UpgradeCategory category;
  final int level;
  final int cost;
  final bool enabled;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    final maxed = level >= maxUpgradeLevel;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 58,
            child: Text(
              category.name.toUpperCase(),
              style: ApexTextStyles.monoLabel.copyWith(fontSize: 9),
            ),
          ),
          Expanded(
            child: Row(
              children: <Widget>[
                for (var i = 0; i < maxUpgradeLevel; i++)
                  Expanded(
                    child: Container(
                      height: 6,
                      margin: const EdgeInsets.only(right: 2),
                      color: i < level ? ApexColors.primary : ApexColors.voidBg,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          ApexButton(
            label: maxed ? 'MAX' : '+$cost',
            compact: true,
            onPressed: enabled && !maxed ? onBuy : null,
          ),
        ],
      ),
    );
  }
}
