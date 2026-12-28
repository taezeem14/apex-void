import 'package:apex_void/ai/ai.dart';
import 'package:apex_void/race/race.dart';
import 'package:apex_void/ui/controllers/game_controller.dart';
import 'package:apex_void/ui/screens/race_screen.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/ui/widgets/animated_backdrop.dart';
import 'package:apex_void/ui/widgets/apex_button.dart';
import 'package:flutter/material.dart';

/// 4-round APEX//VOID Championship schedule and live standings table.
class ChampionshipScreen extends StatelessWidget {
  const ChampionshipScreen({required this.controller, super.key});

  final GameController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, _) {
        final series = controller.championship;
        final next = series.currentRound;
        return Scaffold(
          backgroundColor: ApexColors.voidBg,
          body: AnimatedApexBackdrop(
            reducedMotion: controller.snapshot.accessibility.reducedMotion,
            intensity: 0.65,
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
                              'CHAMPIONSHIP',
                              style: ApexTextStyles.displayTitle,
                            ),
                            Text(
                              series.isComplete
                                  ? 'SERIES COMPLETE'
                                  : 'ROUND ${series.currentRoundIndex + 1} OF '
                                        '${series.rounds.length}',
                              style: ApexTextStyles.sectionTag,
                            ),
                          ],
                        ),
                        Row(
                          children: <Widget>[
                            ApexButton(
                              label: 'NEW SERIES',
                              compact: true,
                              onPressed: () => controller.startNewChampionship(
                                AiDifficulty.pro,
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
                    const SizedBox(height: 12),
                    Expanded(
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Container(
                              decoration: ApexMetrics.panelDecoration(
                                color: ApexColors.surface,
                              ),
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  const Text(
                                    'CALENDAR',
                                    style: ApexTextStyles.sectionTag,
                                  ),
                                  const SizedBox(height: 8),
                                  for (var i = 0; i < series.rounds.length; i++)
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      padding: const EdgeInsets.all(10),
                                      decoration: ApexMetrics.panelDecoration(
                                        color: i == series.currentRoundIndex
                                            ? ApexColors.primaryDim
                                            : ApexColors.voidBg,
                                        borderColor:
                                            i == series.currentRoundIndex
                                            ? ApexColors.primary
                                            : ApexColors.border,
                                        cut: ApexMetrics.cutSmall,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: <Widget>[
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: <Widget>[
                                              Text(
                                                'R${series.rounds[i].roundNumber} '
                                                '// ${series.rounds[i].name}',
                                                style: ApexTextStyles.monoValue
                                                    .copyWith(fontSize: 11),
                                              ),
                                              Text(
                                                '${series.rounds[i].biome.name.toUpperCase()} '
                                                '• ${series.rounds[i].weather.name.toUpperCase()} '
                                                '• ${series.rounds[i].laps} LAPS',
                                                style: ApexTextStyles.monoLabel
                                                    .copyWith(fontSize: 9),
                                              ),
                                            ],
                                          ),
                                          Text(
                                            i < series.currentRoundIndex
                                                ? 'DONE'
                                                : (i == series.currentRoundIndex
                                                      ? 'NEXT'
                                                      : 'UPCOMING'),
                                            style: ApexTextStyles.monoLabel
                                                .copyWith(
                                                  color:
                                                      i ==
                                                          series
                                                              .currentRoundIndex
                                                      ? ApexColors.primary
                                                      : ApexColors.textMuted,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  const Spacer(),
                                  if (next != null)
                                    ApexButton(
                                      label: 'START ROUND ${next.roundNumber}',
                                      variant: ApexButtonVariant.primary,
                                      onPressed: () {
                                        Navigator.of(
                                          context,
                                        ).pushReplacement<void, void>(
                                          MaterialPageRoute<void>(
                                            builder: (_) => RaceScreen(
                                              controller: controller,
                                              mode: GameMode.championship,
                                              biome: next.biome,
                                              weather: next.weather,
                                              difficulty: next.difficulty,
                                              laps: next.laps,
                                              seed: next.seed,
                                              isChampionshipRound: true,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Container(
                              decoration: ApexMetrics.panelDecoration(
                                color: ApexColors.surface,
                              ),
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  const Text(
                                    'STANDINGS',
                                    style: ApexTextStyles.sectionTag,
                                  ),
                                  const SizedBox(height: 8),
                                  for (
                                    var i = 0;
                                    i < series.standings.length;
                                    i++
                                  )
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 7,
                                      ),
                                      color: series.standings[i].isPlayer
                                          ? ApexColors.primaryDim
                                          : Colors.transparent,
                                      child: Row(
                                        children: <Widget>[
                                          SizedBox(
                                            width: 30,
                                            child: Text(
                                              '${i + 1}.',
                                              style: ApexTextStyles.monoValue,
                                            ),
                                          ),
                                          Expanded(
                                            child: Text(
                                              series.standings[i].name,
                                              style: ApexTextStyles.monoValue
                                                  .copyWith(
                                                    color:
                                                        series
                                                            .standings[i]
                                                            .isPlayer
                                                        ? ApexColors.primary
                                                        : ApexColors
                                                              .textPrimary,
                                                  ),
                                            ),
                                          ),
                                          Text(
                                            '${series.standings[i].points} PTS',
                                            style: ApexTextStyles.monoValue,
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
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
