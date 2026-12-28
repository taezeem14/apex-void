import 'package:apex_void/core/core.dart';
import 'package:apex_void/meta/meta.dart';
import 'package:apex_void/ui/controllers/game_controller.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/ui/widgets/animated_backdrop.dart';
import 'package:apex_void/ui/widgets/apex_button.dart';
import 'package:apex_void/vehicle/vehicle.dart' show ControlScheme;
import 'package:flutter/material.dart';

/// Settings screen covering quality tiers, controls, assists, audio bus sliders,
/// accessibility (color-blind safe HUD, reduced motion, text scaling, haptics),
/// and save data reset.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({required this.controller, super.key});

  final GameController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, _) {
        final acc = controller.snapshot.accessibility;
        final audio = acc.audioVolumes;

        void updateAudio(AudioVolumes next) {
          controller.updateAccessibility(acc.copyWith(audioVolumes: next));
        }

        return Scaffold(
          backgroundColor: ApexColors.voidBg,
          body: AnimatedApexBackdrop(
            reducedMotion: acc.reducedMotion,
            intensity: 0.60,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        const Text(
                          'SETTINGS',
                          style: ApexTextStyles.displayTitle,
                        ),
                        ApexButton(
                          label: 'BACK',
                          compact: true,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          // Left: Graphics, Controls, Assists.
                          Expanded(
                            child: Container(
                              decoration: ApexMetrics.panelDecoration(
                                color: ApexColors.surface,
                              ),
                              padding: const EdgeInsets.all(14),
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    const Text(
                                      'GRAPHICS QUALITY',
                                      style: ApexTextStyles.sectionTag,
                                    ),
                                    const SizedBox(height: 6),
                                    ApexSegmentStrip<QualityPreference>(
                                      caption: 'Tier',
                                      options:
                                          const <
                                            ApexSegmentOption<QualityPreference>
                                          >[
                                            ApexSegmentOption(
                                              value: QualityPreference.auto,
                                              label: 'AUTO',
                                            ),
                                            ApexSegmentOption(
                                              value: QualityPreference.low,
                                              label: 'LOW',
                                            ),
                                            ApexSegmentOption(
                                              value: QualityPreference.medium,
                                              label: 'MED',
                                            ),
                                            ApexSegmentOption(
                                              value: QualityPreference.high,
                                              label: 'HIGH',
                                            ),
                                          ],
                                      selected: controller.qualityPreference,
                                      onSelected:
                                          controller.setQualityPreference,
                                    ),
                                    const SizedBox(height: 14),
                                    const Text(
                                      'CONTROLS',
                                      style: ApexTextStyles.sectionTag,
                                    ),
                                    const SizedBox(height: 6),
                                    ApexSegmentStrip<ControlScheme>(
                                      caption: 'Input',
                                      options:
                                          const <
                                            ApexSegmentOption<ControlScheme>
                                          >[
                                            ApexSegmentOption(
                                              value: ControlScheme.touch,
                                              label: 'TOUCH',
                                            ),
                                            ApexSegmentOption(
                                              value: ControlScheme.tilt,
                                              label: 'TILT',
                                            ),
                                            ApexSegmentOption(
                                              value: ControlScheme.gamepad,
                                              label: 'PAD',
                                            ),
                                          ],
                                      selected: acc.controlScheme,
                                      onSelected: (ControlScheme s) =>
                                          controller.updateAccessibility(
                                            acc.copyWith(controlScheme: s),
                                          ),
                                    ),
                                    const SizedBox(height: 8),
                                    _SliderRow(
                                      'STEER SENS',
                                      acc.steeringSensitivity,
                                      min: 0.5,
                                      max: 1.5,
                                      onChanged: (double v) =>
                                          controller.updateAccessibility(
                                            acc.copyWith(
                                              steeringSensitivity: v,
                                            ),
                                          ),
                                    ),
                                    _SliderRow(
                                      'DEADZONE',
                                      acc.gamepadDeadzone,
                                      max: 0.35,
                                      onChanged: (double v) =>
                                          controller.updateAccessibility(
                                            acc.copyWith(gamepadDeadzone: v),
                                          ),
                                    ),
                                    const SizedBox(height: 12),
                                    const Text(
                                      'GAMEPLAY',
                                      style: ApexTextStyles.sectionTag,
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: <Widget>[
                                        ApexButton(
                                          label: 'DAMAGE',
                                          active: controller.damageEnabled,
                                          compact: true,
                                          onPressed: () =>
                                              controller.setDamageEnabled(
                                                !controller.damageEnabled,
                                              ),
                                        ),
                                        ApexButton(
                                          label: 'AI CATCH-UP ±8%',
                                          active: acc.catchUpEnabled,
                                          compact: true,
                                          onPressed: () =>
                                              controller.updateAccessibility(
                                                acc.copyWith(
                                                  catchUpEnabled:
                                                      !acc.catchUpEnabled,
                                                ),
                                              ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          // Right: Audio & Accessibility.
                          Expanded(
                            child: Container(
                              decoration: ApexMetrics.panelDecoration(
                                color: ApexColors.surface,
                              ),
                              padding: const EdgeInsets.all(14),
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: <Widget>[
                                        const Text(
                                          'AUDIO MIXER',
                                          style: ApexTextStyles.sectionTag,
                                        ),
                                        ApexButton(
                                          label: controller.isMuted
                                              ? 'MUTED'
                                              : 'SOUND ON',
                                          active: !controller.isMuted,
                                          compact: true,
                                          onPressed: () => controller.setMuted(
                                            !controller.isMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    _SliderRow(
                                      'MASTER',
                                      audio.master,
                                      onChanged: (double v) => updateAudio(
                                        audio.copyWith(master: v),
                                      ),
                                    ),
                                    _SliderRow(
                                      'ENGINE',
                                      audio.engine,
                                      onChanged: (double v) => updateAudio(
                                        audio.copyWith(engine: v),
                                      ),
                                    ),
                                    _SliderRow(
                                      'SFX',
                                      audio.sfx,
                                      onChanged: (double v) =>
                                          updateAudio(audio.copyWith(sfx: v)),
                                    ),
                                    _SliderRow(
                                      'MUSIC',
                                      audio.music,
                                      onChanged: (double v) =>
                                          updateAudio(audio.copyWith(music: v)),
                                    ),
                                    _SliderRow(
                                      'CROWD',
                                      audio.crowd,
                                      onChanged: (double v) =>
                                          updateAudio(audio.copyWith(crowd: v)),
                                    ),
                                    const Divider(height: 16),
                                    const Text(
                                      'ACCESSIBILITY',
                                      style: ApexTextStyles.sectionTag,
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: <Widget>[
                                        ApexButton(
                                          label: 'COLOR-BLIND HUD',
                                          active: acc.colorBlindSafeHud,
                                          compact: true,
                                          onPressed: () =>
                                              controller.updateAccessibility(
                                                acc.copyWith(
                                                  colorBlindSafeHud:
                                                      !acc.colorBlindSafeHud,
                                                ),
                                              ),
                                        ),
                                        ApexButton(
                                          label: 'REDUCED MOTION',
                                          active: acc.reducedMotion,
                                          compact: true,
                                          onPressed: () =>
                                              controller.updateAccessibility(
                                                acc.copyWith(
                                                  reducedMotion:
                                                      !acc.reducedMotion,
                                                ),
                                              ),
                                        ),
                                        ApexButton(
                                          label: 'HAPTICS',
                                          active: acc.hapticsEnabled,
                                          compact: true,
                                          onPressed: () =>
                                              controller.updateAccessibility(
                                                acc.copyWith(
                                                  hapticsEnabled:
                                                      !acc.hapticsEnabled,
                                                ),
                                              ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    _SliderRow(
                                      'TEXT SCALE',
                                      acc.textScale,
                                      min: 0.85,
                                      max: 1.35,
                                      onChanged: (double v) =>
                                          controller.updateAccessibility(
                                            acc.copyWith(textScale: v),
                                          ),
                                    ),
                                    const Divider(height: 16),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: ApexButton(
                                        label: 'RESET SAVE DATA',
                                        variant: ApexButtonVariant.danger,
                                        compact: true,
                                        onPressed: () async {
                                          await controller.resetAllProgress();
                                        },
                                      ),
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
          ),
        );
      },
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow(
    this.label,
    this.value, {
    required this.onChanged,
    this.min = 0.0,
    this.max = 1.0,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: ApexTextStyles.monoLabel.copyWith(fontSize: 9),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: ApexColors.primary,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 38,
          child: Text(
            value.toStringAsFixed(2),
            style: ApexTextStyles.monoLabel.copyWith(
              fontSize: 9,
              color: ApexColors.textPrimary,
            ),
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
  }
}
