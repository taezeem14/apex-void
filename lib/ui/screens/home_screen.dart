import 'dart:math' as math;

import 'package:apex_void/ai/ai.dart';
import 'package:apex_void/core/core.dart';
import 'package:apex_void/meta/meta.dart';
import 'package:apex_void/race/race.dart';
import 'package:apex_void/ui/controllers/game_controller.dart';
import 'package:apex_void/ui/screens/achievements_screen.dart';
import 'package:apex_void/ui/screens/championship_screen.dart';
import 'package:apex_void/ui/screens/garage_screen.dart';
import 'package:apex_void/ui/screens/m0_cube_screen.dart';
import 'package:apex_void/ui/screens/m1_drive_screen.dart';
import 'package:apex_void/ui/screens/race_screen.dart';
import 'package:apex_void/ui/screens/replay_screen.dart';
import 'package:apex_void/ui/screens/settings_screen.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:apex_void/ui/widgets/apex_button.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter/material.dart';

/// Main APEX//VOID menu hub featuring all 6 game modes, UTC daily challenge,
/// biome/weather/difficulty selectors, and links to Garage, Settings,
/// Achievements, Replay, and legacy M1/M0 diagnostic scenes.
class HomeScreen extends StatefulWidget {
  const HomeScreen({required this.controller, super.key});

  final GameController controller;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  BiomeType _biome = BiomeType.coastal;
  WeatherType _weather = WeatherType.clear;
  AiDifficulty _difficulty = AiDifficulty.pro;
  int _laps = 2;
  int _seed = 2026;

  void _shuffleSeed() {
    setState(() {
      _seed = 1000 + math.Random().nextInt(90000);
    });
  }

  void _launchMode(GameMode mode) {
    if (mode == GameMode.championship) {
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ChampionshipScreen(controller: widget.controller),
        ),
      );
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RaceScreen(
          controller: widget.controller,
          mode: mode,
          biome: _biome,
          weather: _weather,
          difficulty: _difficulty,
          laps: _laps,
          seed: _seed,
        ),
      ),
    );
  }

  void _launchDaily(DailyChallenge daily) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RaceScreen(
          controller: widget.controller,
          mode: daily.mode,
          biome: daily.biome,
          weather: daily.weather,
          difficulty: daily.difficulty,
          laps: daily.laps,
          seed: daily.seed,
          isDailyChallenge: true,
          overrideCarSpec: daily.carSpec,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (BuildContext context, _) {
        final ctrl = widget.controller;
        final snap = ctrl.snapshot;
        final daily = ctrl.todayChallenge;
        final dailyDone = ctrl.isDailyCompleted;
        final activeCar = ctrl.activeCarSpec;

        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(snap.accessibility.textScale),
          ),
          child: Scaffold(
            backgroundColor: ApexColors.voidBg,
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // Top status bar.
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Text(
                              GameConfig.appName,
                              style: ApexTextStyles.displayTitle,
                            ),
                            Text(
                              '${activeCar.name} • LVL ${ctrl.playerLevel} • '
                              '${snap.totalWins} WINS • '
                              '${snap.achievements.unlockedCount}/${AchievementCatalog.all.length} ACH',
                              style: ApexTextStyles.sectionTag,
                            ),
                          ],
                        ),
                        Row(
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: ApexMetrics.panelDecoration(
                                color: ApexColors.primaryDim,
                                borderColor: ApexColors.primary,
                                cut: ApexMetrics.cutSmall,
                              ),
                              child: Text(
                                '${snap.credits} CR',
                                style: ApexTextStyles.monoValue.copyWith(
                                  color: ApexColors.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ApexButton(
                              label: 'GARAGE',
                              icon: Icons.directions_car_sharp,
                              compact: true,
                              onPressed: () => Navigator.of(context).push<void>(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      GarageScreen(controller: ctrl),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            ApexButton(
                              label: 'SETTINGS',
                              icon: Icons.tune_sharp,
                              compact: true,
                              onPressed: () => Navigator.of(context).push<void>(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      SettingsScreen(controller: ctrl),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: Row(
                        children: <Widget>[
                          // Left: 6 race modes grid.
                          Expanded(
                            flex: 3,
                            child: GridView.count(
                              crossAxisCount: 3,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
                              childAspectRatio: 1.45,
                              children: <Widget>[
                                _ModeTile(
                                  title: 'QUICK RACE',
                                  subtitle: '8 CARS • FULL GRID',
                                  accent: true,
                                  onTap: () => _launchMode(GameMode.quickRace),
                                ),
                                _ModeTile(
                                  title: 'CHAMPIONSHIP',
                                  subtitle: '4-ROUND SERIES',
                                  onTap: () =>
                                      _launchMode(GameMode.championship),
                                ),
                                _ModeTile(
                                  title: 'TIME TRIAL',
                                  subtitle: 'SOLO + GHOST',
                                  onTap: () => _launchMode(GameMode.timeTrial),
                                ),
                                _ModeTile(
                                  title: 'DRIFT',
                                  subtitle: 'SCORE ATTACK',
                                  onTap: () =>
                                      _launchMode(GameMode.driftChallenge),
                                ),
                                _ModeTile(
                                  title: 'ELIMINATION',
                                  subtitle: '25S KNOCKOUT',
                                  onTap: () =>
                                      _launchMode(GameMode.elimination),
                                ),
                                _ModeTile(
                                  title: 'FREE ROAM',
                                  subtitle: 'OPEN CIRCUIT',
                                  onTap: () => _launchMode(GameMode.freeRoam),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Right: Daily Challenge + Track Setup.
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Container(
                                  decoration: ApexMetrics.panelDecoration(
                                    color: dailyDone
                                        ? ApexColors.surface
                                        : ApexColors.primaryDim.withValues(
                                            alpha: 0.75,
                                          ),
                                    borderColor: dailyDone
                                        ? ApexColors.border
                                        : ApexColors.primary,
                                  ),
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: <Widget>[
                                          Text(
                                            'DAILY // ${daily.dateKey}',
                                            style: ApexTextStyles.monoLabel
                                                .copyWith(
                                                  color: ApexColors.primary,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          Text(
                                            dailyDone
                                                ? 'COMPLETED'
                                                : '+${daily.bonusCredits} CR',
                                            style: ApexTextStyles.monoLabel,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        daily.description,
                                        style: ApexTextStyles.body.copyWith(
                                          fontSize: 11,
                                          color: ApexColors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      ApexButton(
                                        label: dailyDone
                                            ? 'REPLAY DAILY'
                                            : 'PLAY DAILY',
                                        variant: dailyDone
                                            ? ApexButtonVariant.secondary
                                            : ApexButtonVariant.primary,
                                        compact: true,
                                        onPressed: () => _launchDaily(daily),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Expanded(
                                  child: Container(
                                    decoration: ApexMetrics.panelDecoration(
                                      color: ApexColors.surface,
                                    ),
                                    padding: const EdgeInsets.all(10),
                                    child: SingleChildScrollView(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: <Widget>[
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: <Widget>[
                                              Text(
                                                'TRACK SEED #$_seed',
                                                style:
                                                    ApexTextStyles.sectionTag,
                                              ),
                                              ApexButton(
                                                label: 'SHUFFLE',
                                                compact: true,
                                                onPressed: _shuffleSeed,
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          ApexSegmentStrip<BiomeType>(
                                            caption: 'Biome',
                                            options:
                                                const <
                                                  ApexSegmentOption<BiomeType>
                                                >[
                                                  ApexSegmentOption(
                                                    value: BiomeType.coastal,
                                                    label: 'COAST',
                                                  ),
                                                  ApexSegmentOption(
                                                    value: BiomeType.mountain,
                                                    label: 'ALPS',
                                                  ),
                                                  ApexSegmentOption(
                                                    value: BiomeType.neonCity,
                                                    label: 'NEON',
                                                  ),
                                                ],
                                            selected: _biome,
                                            onSelected: (BiomeType b) =>
                                                setState(() => _biome = b),
                                          ),
                                          const SizedBox(height: 6),
                                          ApexSegmentStrip<WeatherType>(
                                            caption: 'Weather',
                                            options:
                                                const <
                                                  ApexSegmentOption<WeatherType>
                                                >[
                                                  ApexSegmentOption(
                                                    value: WeatherType.clear,
                                                    label: 'CLEAR',
                                                  ),
                                                  ApexSegmentOption(
                                                    value: WeatherType.rain,
                                                    label: 'RAIN',
                                                  ),
                                                  ApexSegmentOption(
                                                    value: WeatherType.fog,
                                                    label: 'FOG',
                                                  ),
                                                ],
                                            selected: _weather,
                                            onSelected: (WeatherType w) =>
                                                setState(() => _weather = w),
                                          ),
                                          const SizedBox(height: 6),
                                          ApexSegmentStrip<int>(
                                            caption: 'Laps',
                                            options:
                                                const <ApexSegmentOption<int>>[
                                                  ApexSegmentOption(
                                                    value: 1,
                                                    label: '1',
                                                  ),
                                                  ApexSegmentOption(
                                                    value: 2,
                                                    label: '2',
                                                  ),
                                                  ApexSegmentOption(
                                                    value: 3,
                                                    label: '3',
                                                  ),
                                                  ApexSegmentOption(
                                                    value: 5,
                                                    label: '5',
                                                  ),
                                                ],
                                            selected: _laps,
                                            onSelected: (int l) =>
                                                setState(() => _laps = l),
                                          ),
                                          const SizedBox(height: 6),
                                          ApexSegmentStrip<AiDifficulty>(
                                            caption: 'AI',
                                            options:
                                                const <
                                                  ApexSegmentOption<
                                                    AiDifficulty
                                                  >
                                                >[
                                                  ApexSegmentOption(
                                                    value: AiDifficulty.rookie,
                                                    label: 'ROOKIE',
                                                  ),
                                                  ApexSegmentOption(
                                                    value: AiDifficulty.pro,
                                                    label: 'PRO',
                                                  ),
                                                  ApexSegmentOption(
                                                    value: AiDifficulty.apex,
                                                    label: 'APEX',
                                                  ),
                                                  ApexSegmentOption(
                                                    value:
                                                        AiDifficulty.voidTier,
                                                    label: 'VOID',
                                                  ),
                                                ],
                                            selected: _difficulty,
                                            onSelected: (AiDifficulty d) =>
                                                setState(() => _difficulty = d),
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
                    const SizedBox(height: 8),
                    // Bottom utility dock.
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            ApexButton(
                              label: 'ACHIEVEMENTS',
                              variant: ApexButtonVariant.ghost,
                              compact: true,
                              onPressed: () => Navigator.of(context).push<void>(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      AchievementsScreen(controller: ctrl),
                                ),
                              ),
                            ),
                            if (ctrl.lastReplay != null) ...<Widget>[
                              const SizedBox(width: 8),
                              ApexButton(
                                label: 'LAST REPLAY',
                                variant: ApexButtonVariant.ghost,
                                compact: true,
                                onPressed: () =>
                                    Navigator.of(context).push<void>(
                                      MaterialPageRoute<void>(
                                        builder: (_) => ReplayScreen(
                                          controller: ctrl,
                                          replay: ctrl.lastReplay!,
                                        ),
                                      ),
                                    ),
                              ),
                            ],
                          ],
                        ),
                        Row(
                          children: <Widget>[
                            ApexButton(
                              label: 'M1 SKIDPAD',
                              variant: ApexButtonVariant.ghost,
                              compact: true,
                              onPressed: () => Navigator.of(context).push<void>(
                                MaterialPageRoute<void>(
                                  builder: (_) => const M1DriveScreen(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            ApexButton(
                              label: 'M0 CUBE',
                              variant: ApexButtonVariant.ghost,
                              compact: true,
                              onPressed: () => Navigator.of(context).push<void>(
                                MaterialPageRoute<void>(
                                  builder: (_) => const M0CubeScreen(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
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

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.accent = false,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final shape = ApexMetrics.chamferBorder(
      borderColor: accent ? ApexColors.primary : ApexColors.borderBright,
      borderWidth: accent ? 1.5 : 1.0,
    );
    return Material(
      color: accent ? ApexColors.primaryDim : ApexColors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: shape,
        splashColor: ApexColors.primary.withValues(alpha: 0.25),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Icon(
                accent ? Icons.play_arrow_sharp : Icons.flag_sharp,
                size: 18,
                color: accent ? ApexColors.primary : ApexColors.textMuted,
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: ApexTextStyles.monoValue.copyWith(
                      color: accent
                          ? ApexColors.textPrimary
                          : ApexColors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: ApexTextStyles.monoLabel.copyWith(
                      fontSize: 9,
                      color: accent ? ApexColors.primary : ApexColors.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}