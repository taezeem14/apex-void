import 'package:apex_void/meta/meta.dart';
import 'package:apex_void/ui/controllers/game_controller.dart';
import 'package:apex_void/ui/screens/championship_screen.dart';
import 'package:apex_void/ui/screens/garage_screen.dart';
import 'package:apex_void/ui/screens/race_screen.dart';
import 'package:apex_void/ui/screens/replay_screen.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/ui/widgets/animated_backdrop.dart';
import 'package:apex_void/ui/widgets/apex_button.dart';
import 'package:flutter/material.dart';

/// Post-race standings, credits/XP reward breakdown, unlocks, and actions.
class ResultsScreen extends StatelessWidget {
  const ResultsScreen({
    required this.controller,
    required this.outcome,
    super.key,
  });

  final GameController controller;
  final RaceOutcome outcome;

  static String _fmt(double s) {
    final safe = s.isFinite && s > 0 ? s : 0.0;
    return '${safe ~/ 60}:${(safe % 60).toStringAsFixed(2).padLeft(5, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final r = outcome.reward;
    final leveledUp = outcome.newLevel > outcome.previousLevel;

    return Scaffold(
      backgroundColor: ApexColors.voidBg,
      body: AnimatedApexBackdrop(
        reducedMotion: controller.snapshot.accessibility.reducedMotion,
        accentColor: outcome.playerPosition == 1
            ? ApexColors.acid
            : ApexColors.cyan,
        intensity: 0.72,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: <Widget>[
                // Left: Standings table.
                Expanded(
                  flex: 3,
                  child: Container(
                    decoration: ApexMetrics.panelDecoration(
                      color: ApexColors.surface,
                      borderColor: ApexColors.borderBright,
                    ),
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
                                Text(
                                  'FINISH // P${outcome.playerPosition}',
                                  style: ApexTextStyles.displayTitle.copyWith(
                                    color: outcome.playerPosition == 1
                                        ? ApexColors.primary
                                        : ApexColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  '${outcome.biome.name.toUpperCase()} • '
                                  '${outcome.weather.name.toUpperCase()} • '
                                  '${outcome.mode.name.toUpperCase()}',
                                  style: ApexTextStyles.sectionTag,
                                ),
                              ],
                            ),
                            Text(
                              _fmt(outcome.raceTimeSec),
                              style: ApexTextStyles.monoHero,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Divider(),
                        Expanded(
                          child: ListView.builder(
                            itemCount: outcome.standings.length,
                            itemBuilder: (BuildContext context, int i) {
                              final s = outcome.standings[i];
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                color: s.isPlayer
                                    ? ApexColors.primaryDim.withValues(
                                        alpha: 0.7,
                                      )
                                    : (i.isEven
                                          ? Colors.transparent
                                          : ApexColors.voidBg.withValues(
                                              alpha: 0.3,
                                            )),
                                child: Row(
                                  children: <Widget>[
                                    SizedBox(
                                      width: 34,
                                      child: Text(
                                        'P${s.position}',
                                        style: ApexTextStyles.monoValue
                                            .copyWith(
                                              color: s.isPlayer
                                                  ? ApexColors.primary
                                                  : ApexColors.textMuted,
                                            ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        s.name,
                                        style: ApexTextStyles.monoValue
                                            .copyWith(
                                              color: s.isPlayer
                                                  ? ApexColors.textPrimary
                                                  : ApexColors.textMuted,
                                            ),
                                      ),
                                    ),
                                    Text(
                                      s.eliminated ? 'KO' : 'LAP ${s.lap}',
                                      style: ApexTextStyles.monoLabel.copyWith(
                                        color: s.eliminated
                                            ? ApexColors.accent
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
                const SizedBox(width: 14),
                // Right: Reward breakdown & action buttons.
                Expanded(
                  flex: 2,
                  child: Container(
                    decoration: ApexMetrics.panelDecoration(
                      color: ApexColors.surface,
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const Text('REWARDS', style: ApexTextStyles.sectionTag),
                        const SizedBox(height: 8),
                        _RewardRow('POSITION', '+${r.positionCredits} CR'),
                        _RewardRow('DRIFT', '+${r.driftCredits} CR'),
                        _RewardRow('CLEAN LAPS', '+${r.cleanLapCredits} CR'),
                        if (outcome.dailyChallengeCompleted)
                          _RewardRow(
                            'DAILY BONUS',
                            '+${r.dailyBonusCredits} CR',
                            highlight: true,
                          ),
                        const Divider(height: 16),
                        _RewardRow(
                          'TOTAL CREDITS',
                          '+${r.totalCredits} CR',
                          highlight: true,
                        ),
                        _RewardRow('TOTAL XP', '+${r.totalXp} XP'),
                        if (outcome.bestLapSec != null)
                          _RewardRow('BEST LAP', _fmt(outcome.bestLapSec!)),
                        if (leveledUp) ...<Widget>[
                          const SizedBox(height: 8),
                          Container(
                            color: ApexColors.primaryDim,
                            padding: const EdgeInsets.all(8),
                            child: Text(
                              'LEVEL UP // LVL ${outcome.newLevel}',
                              style: ApexTextStyles.monoValue.copyWith(
                                color: ApexColors.primary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                        if (outcome
                            .newlyUnlockedAchievements
                            .isNotEmpty) ...<Widget>[
                          const SizedBox(height: 8),
                          const Text(
                            'UNLOCKED ACHIEVEMENTS',
                            style: ApexTextStyles.sectionTag,
                          ),
                          const SizedBox(height: 4),
                          for (final a in outcome.newlyUnlockedAchievements)
                            Text(
                              '• ${achievementDefFor(a.id).title}',
                              style: ApexTextStyles.monoLabel.copyWith(
                                color: ApexColors.primary,
                              ),
                            ),
                        ],
                        const Spacer(),
                        if (outcome.isChampionshipRound)
                          ApexButton(
                            label: 'CHAMPIONSHIP',
                            variant: ApexButtonVariant.primary,
                            onPressed: () {
                              Navigator.of(context).pushReplacement<void, void>(
                                MaterialPageRoute<void>(
                                  builder: (_) => ChampionshipScreen(
                                    controller: controller,
                                  ),
                                ),
                              );
                            },
                          )
                        else
                          ApexButton(
                            label: 'RACE AGAIN',
                            variant: ApexButtonVariant.primary,
                            onPressed: () {
                              Navigator.of(context).pushReplacement<void, void>(
                                MaterialPageRoute<void>(
                                  builder: (_) => RaceScreen(
                                    controller: controller,
                                    mode: outcome.mode,
                                    biome: outcome.biome,
                                    weather: outcome.weather,
                                    difficulty: outcome.difficulty,
                                    laps: outcome.laps,
                                    seed: outcome.trackSeed,
                                  ),
                                ),
                              );
                            },
                          ),
                        const SizedBox(height: 8),
                        Row(
                          children: <Widget>[
                            if (outcome.replay != null) ...<Widget>[
                              Expanded(
                                child: ApexButton(
                                  label: 'REPLAY',
                                  compact: true,
                                  onPressed: () {
                                    Navigator.of(context).push<void>(
                                      MaterialPageRoute<void>(
                                        builder: (_) => ReplayScreen(
                                          controller: controller,
                                          replay: outcome.replay!,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: ApexButton(
                                label: 'GARAGE',
                                compact: true,
                                onPressed: () {
                                  Navigator.of(context).push<void>(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          GarageScreen(controller: controller),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ApexButton(
                                label: 'HOME',
                                compact: true,
                                onPressed: () => Navigator.of(context).pop(),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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

class _RewardRow extends StatelessWidget {
  const _RewardRow(this.label, this.value, {this.highlight = false});

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label, style: ApexTextStyles.monoLabel),
          Text(
            value,
            style: ApexTextStyles.monoValue.copyWith(
              color: highlight ? ApexColors.primary : ApexColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
