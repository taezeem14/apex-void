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
import 'package:apex_void/ui/widgets/animated_backdrop.dart';
import 'package:apex_void/ui/widgets/apex_button.dart';
import 'package:apex_void/ui/widgets/car_preview_card.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter/material.dart';

/// Main APEX//VOID landing hub over [AnimatedApexBackdrop] with *Asphalt*-style
/// hero showroom card, slanted numbered mode tiles, Daily Challenge card,
/// track config, and one-tap `3D SAFE` / `3D FULL` / `2D` render mode toggle.
class HomeScreen extends StatefulWidget {
  const HomeScreen({required this.controller, super.key});

  final GameController controller;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  BiomeType _biome = BiomeType.neonCity;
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
        final custom = ctrl.activeCustomization;
        final accent = switch (_biome) {
          BiomeType.coastal => ApexColors.cyan,
          BiomeType.mountain => ApexColors.amber,
          BiomeType.neonCity => ApexColors.primary,
        };

        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(snap.accessibility.textScale),
          ),
          child: Scaffold(
            backgroundColor: ApexColors.voidBg,
            body: AnimatedApexBackdrop(
              reducedMotion: snap.accessibility.reducedMotion,
              accentColor: accent,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      // Top motorsport telemetry bar.
                      Row(
                        children: <Widget>[
                          ApexSlant(
                            angle: -0.10,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Container(
                                  width: 5,
                                  height: 30,
                                  color: ApexColors.acid,
                                ),
                                const SizedBox(width: 10),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    RichText(
                                      text: const TextSpan(
                                        style: ApexTextStyles.displayTitle,
                                        children: <InlineSpan>[
                                          TextSpan(text: 'APEX'),
                                          TextSpan(
                                            text: '//',
                                            style: TextStyle(
                                              color: ApexColors.cyan,
                                            ),
                                          ),
                                          TextSpan(
                                            text: 'VOID',
                                            style: TextStyle(
                                              color: ApexColors.acid,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Row(
                                      children: <Widget>[
                                        Text(
                                          'LVL ${ctrl.playerLevel}',
                                          style: ApexTextStyles.monoLabel
                                              .copyWith(
                                                fontSize: 9,
                                                color: ApexColors.cyan,
                                              ),
                                        ),
                                        const SizedBox(width: 6),
                                        SizedBox(
                                          width: 58,
                                          height: 4,
                                          child: LinearProgressIndicator(
                                            value: ctrl.levelProgress,
                                            color: ApexColors.cyan,
                                            backgroundColor:
                                                ApexColors.surfaceElevated,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '${snap.totalWins} WINS • '
                                          '${snap.achievements.unlockedCount}/${allAchievements.length} ACH',
                                          style: ApexTextStyles.monoLabel
                                              .copyWith(fontSize: 8.5),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          ApexSlant(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: ApexMetrics.panelDecoration(
                                color: ApexColors.acidDim,
                                borderColor: ApexColors.acid,
                                cut: ApexMetrics.cutSmall,
                                glowColor: ApexColors.acid,
                                glowAlpha: 0.22,
                              ),
                              child: Text(
                                '${snap.credits} CR',
                                style: ApexTextStyles.monoHero.copyWith(
                                  fontSize: 15,
                                  color: ApexColors.acid,
                                ),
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
                                builder: (_) => GarageScreen(controller: ctrl),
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
                      const SizedBox(height: 10),
                      // Center split: Hero + Modes | Daily + Config.
                      Expanded(
                        child: Row(
                          children: <Widget>[
                            // Left: Hero car showcase + 6 slanted mode cards.
                            Expanded(
                              flex: 3,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  // Hero RACE NOW banner with live car preview.
                                  SizedBox(
                                    height: 108,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: <Widget>[
                                        CarPreviewCard(
                                          spec: activeCar,
                                          paint: custom.paint,
                                          wheelStyle: custom.wheelStyle,
                                          height: 108,
                                          showHeader: true,
                                        ),
                                        Positioned(
                                          right: 12,
                                          top: 12,
                                          bottom: 22,
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: <Widget>[
                                              Text(
                                                '${_biome.name.toUpperCase()} • '
                                                '${_weather.name.toUpperCase()} • '
                                                '$_laps LAPS',
                                                style: ApexTextStyles.monoLabel
                                                    .copyWith(
                                                      fontSize: 8.5,
                                                      color: ApexColors.cyan,
                                                    ),
                                              ),
                                              ApexSlant(
                                                child: ApexButton(
                                                  label: 'RACE NOW',
                                                  icon: Icons.play_arrow_sharp,
                                                  variant:
                                                      ApexButtonVariant.acid,
                                                  onPressed: () => _launchMode(
                                                    GameMode.quickRace,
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
                                  // 2x3 slanted mode grid.
                                  Expanded(
                                    child: GridView.count(
                                      crossAxisCount: 3,
                                      crossAxisSpacing: 8,
                                      mainAxisSpacing: 8,
                                      childAspectRatio: 1.9,
                                      children: <Widget>[
                                        _ModeCard(
                                          index: '01',
                                          title: 'QUICK RACE',
                                          subtitle: '8 CARS • GRID',
                                          color: ApexColors.acid,
                                          icon: Icons.speed_sharp,
                                          onTap: () =>
                                              _launchMode(GameMode.quickRace),
                                        ),
                                        _ModeCard(
                                          index: '02',
                                          title: 'SERIES',
                                          subtitle: '4-ROUND CUP',
                                          color: ApexColors.cyan,
                                          icon: Icons.emoji_events_sharp,
                                          onTap: () => _launchMode(
                                            GameMode.championship,
                                          ),
                                        ),
                                        _ModeCard(
                                          index: '03',
                                          title: 'TIME TRIAL',
                                          subtitle: 'SOLO + GHOST',
                                          color: ApexColors.primary,
                                          icon: Icons.timer_sharp,
                                          onTap: () =>
                                              _launchMode(GameMode.timeTrial),
                                        ),
                                        _ModeCard(
                                          index: '04',
                                          title: 'DRIFT',
                                          subtitle: 'SCORE ATTACK',
                                          color: ApexColors.accent,
                                          icon:
                                              Icons.local_fire_department_sharp,
                                          onTap: () => _launchMode(
                                            GameMode.driftChallenge,
                                          ),
                                        ),
                                        _ModeCard(
                                          index: '05',
                                          title: 'KNOCKOUT',
                                          subtitle: '25S ELIMINATION',
                                          color: ApexColors.amber,
                                          icon: Icons.bolt_sharp,
                                          onTap: () =>
                                              _launchMode(GameMode.elimination),
                                        ),
                                        _ModeCard(
                                          index: '06',
                                          title: 'FREE ROAM',
                                          subtitle: 'OPEN CIRCUIT',
                                          color: ApexColors.textPrimary,
                                          icon: Icons.explore_sharp,
                                          onTap: () =>
                                              _launchMode(GameMode.freeRoam),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            // Right: Daily + Track Setup + Render Mode.
                            Expanded(
                              flex: 2,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  Container(
                                    decoration: ApexMetrics.panelDecoration(
                                      color: dailyDone
                                          ? ApexColors.surfacePanel
                                          : ApexColors.cyanDim.withValues(
                                              alpha: 0.72,
                                            ),
                                      borderColor: dailyDone
                                          ? ApexColors.border
                                          : ApexColors.cyan,
                                      glowColor: dailyDone
                                          ? null
                                          : ApexColors.cyan,
                                      glowAlpha: 0.20,
                                    ),
                                    padding: const EdgeInsets.all(10),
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
                                                    color: ApexColors.cyan,
                                                    fontSize: 9,
                                                  ),
                                            ),
                                            Text(
                                              dailyDone
                                                  ? 'DONE'
                                                  : '+${daily.bonusCredits} CR',
                                              style: ApexTextStyles.monoLabel
                                                  .copyWith(
                                                    color: ApexColors.acid,
                                                    fontSize: 9,
                                                  ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          daily.description,
                                          style: ApexTextStyles.body.copyWith(
                                            fontSize: 11,
                                            color: ApexColors.textPrimary,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 6),
                                        ApexButton(
                                          label: dailyDone
                                              ? 'REPLAY DAILY'
                                              : 'RUN DAILY',
                                          variant: dailyDone
                                              ? ApexButtonVariant.secondary
                                              : ApexButtonVariant.cyan,
                                          compact: true,
                                          onPressed: () => _launchDaily(daily),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Expanded(
                                    child: Container(
                                      decoration: ApexMetrics.panelDecoration(),
                                      padding: const EdgeInsets.all(10),
                                      child: SingleChildScrollView(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: <Widget>[
                                            ApexSegmentStrip<RaceRenderMode>(
                                              caption: 'View',
                                              activeColor: ApexColors.acid,
                                              options:
                                                  const <
                                                    ApexSegmentOption<
                                                      RaceRenderMode
                                                    >
                                                  >[
                                                    ApexSegmentOption(
                                                      value: RaceRenderMode
                                                          .arcade3d,
                                                      label: '3D',
                                                    ),
                                                    ApexSegmentOption(
                                                      value: RaceRenderMode
                                                          .autoSafe3d,
                                                      label: 'GPU',
                                                    ),
                                                    ApexSegmentOption(
                                                      value:
                                                          RaceRenderMode.full3d,
                                                      label: 'FULL',
                                                    ),
                                                    ApexSegmentOption(
                                                      value: RaceRenderMode
                                                          .arcade2d,
                                                      label: '2D',
                                                    ),
                                                  ],
                                              selected: ctrl.renderMode,
                                              onSelected: ctrl.setRenderMode,
                                            ),
                                            const SizedBox(height: 6),
                                            ApexSegmentStrip<BiomeType>(
                                              caption: 'Map',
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
                                              caption: 'Sky',
                                              options:
                                                  const <
                                                    ApexSegmentOption<
                                                      WeatherType
                                                    >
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
                                                  const <
                                                    ApexSegmentOption<int>
                                                  >[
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
                                                      value:
                                                          AiDifficulty.rookie,
                                                      label: 'ROOK',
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
                                                  setState(
                                                    () => _difficulty = d,
                                                  ),
                                            ),
                                            const SizedBox(height: 6),
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: <Widget>[
                                                Text(
                                                  'SEED #$_seed',
                                                  style: ApexTextStyles
                                                      .monoLabel
                                                      .copyWith(fontSize: 9),
                                                ),
                                                ApexButton(
                                                  label: 'SHUFFLE',
                                                  compact: true,
                                                  onPressed: _shuffleSeed,
                                                ),
                                              ],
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
                      const SizedBox(height: 6),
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
                                onPressed: () =>
                                    Navigator.of(context).push<void>(
                                      MaterialPageRoute<void>(
                                        builder: (_) => AchievementsScreen(
                                          controller: ctrl,
                                        ),
                                      ),
                                    ),
                              ),
                              if (ctrl.lastReplay != null) ...<Widget>[
                                const SizedBox(width: 6),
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
                              Text(
                                'v${GameConfig.version}-${GameConfig.milestone}',
                                style: ApexTextStyles.monoLabel.copyWith(
                                  fontSize: 8.5,
                                ),
                              ),
                              const SizedBox(width: 10),
                              ApexButton(
                                label: 'M1',
                                variant: ApexButtonVariant.ghost,
                                compact: true,
                                onPressed: () =>
                                    Navigator.of(context).push<void>(
                                      MaterialPageRoute<void>(
                                        builder: (_) => const M1DriveScreen(),
                                      ),
                                    ),
                              ),
                              ApexButton(
                                label: 'M0',
                                variant: ApexButtonVariant.ghost,
                                compact: true,
                                onPressed: () =>
                                    Navigator.of(context).push<void>(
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
          ),
        );
      },
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.index,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  final String index;
  final String title;
  final String subtitle;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = ApexMetrics.chamferBorder(
      borderColor: color.withValues(alpha: 0.72),
      borderWidth: 1.2,
    );
    return Material(
      color: ApexColors.surfacePanel,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: shape,
        splashColor: color.withValues(alpha: 0.25),
        child: Container(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: color, width: 3.5)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[
                color.withValues(alpha: 0.14),
                Colors.transparent,
              ],
            ),
          ),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    index,
                    style: ApexTextStyles.monoLabel.copyWith(
                      fontSize: 9,
                      color: color,
                    ),
                  ),
                  Icon(icon, size: 16, color: color),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: ApexTextStyles.cardTitle.copyWith(
                      fontSize: 13.5,
                      color: ApexColors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: ApexTextStyles.monoLabel.copyWith(
                      fontSize: 8,
                      color: ApexColors.textMuted,
                    ),
                    overflow: TextOverflow.ellipsis,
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
