import 'package:apex_void/meta/meta.dart';
import 'package:apex_void/ui/controllers/game_controller.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/ui/widgets/animated_backdrop.dart';
import 'package:apex_void/ui/widgets/apex_button.dart';
import 'package:flutter/material.dart';

/// Displays all 12 APEX//VOID achievements, progress, and credit/XP rewards.
class AchievementsScreen extends StatelessWidget {
  const AchievementsScreen({required this.controller, super.key});

  final GameController controller;

  @override
  Widget build(BuildContext context) {
    final tracker = controller.snapshot.achievements;
    const all = allAchievements;
    final unlockedCount = tracker.unlockedCount;

    return Scaffold(
      backgroundColor: ApexColors.voidBg,
      body: AnimatedApexBackdrop(
        reducedMotion: controller.snapshot.accessibility.reducedMotion,
        accentColor: ApexColors.acid,
        intensity: 0.62,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          'ACHIEVEMENTS',
                          style: ApexTextStyles.displayTitle,
                        ),
                        Text(
                          '$unlockedCount / ${all.length} UNLOCKED',
                          style: ApexTextStyles.sectionTag,
                        ),
                      ],
                    ),
                    ApexButton(
                      label: 'BACK',
                      compact: true,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: all.isEmpty ? 0 : unlockedCount / all.length,
                  minHeight: 4,
                  color: ApexColors.primary,
                  backgroundColor: ApexColors.surface,
                  borderRadius: ApexMetrics.sharpRadius,
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 2.3,
                        ),
                    itemCount: all.length,
                    itemBuilder: (BuildContext context, int i) {
                      final def = all[i];
                      final unlocked = tracker.isUnlocked(def.id);
                      return Container(
                        decoration: ApexMetrics.panelDecoration(
                          color: unlocked
                              ? ApexColors.primaryDim.withValues(alpha: 0.65)
                              : ApexColors.surface,
                          borderColor: unlocked
                              ? ApexColors.primary
                              : ApexColors.border,
                        ),
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    def.title.toUpperCase(),
                                    style: ApexTextStyles.monoValue.copyWith(
                                      fontSize: 11,
                                      color: unlocked
                                          ? ApexColors.primary
                                          : ApexColors.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Icon(
                                  unlocked
                                      ? Icons.check_circle_sharp
                                      : Icons.lock_sharp,
                                  size: 14,
                                  color: unlocked
                                      ? ApexColors.primary
                                      : ApexColors.textMuted,
                                ),
                              ],
                            ),
                            Text(
                              def.description,
                              style: ApexTextStyles.body.copyWith(fontSize: 11),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '+${def.rewardCredits} CR • +${def.rewardXp} XP',
                              style: ApexTextStyles.monoLabel.copyWith(
                                fontSize: 9,
                                color: unlocked
                                    ? ApexColors.textPrimary
                                    : ApexColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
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
