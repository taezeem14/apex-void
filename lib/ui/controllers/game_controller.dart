import 'dart:async';

import 'package:apex_void/ai/ai.dart';
import 'package:apex_void/audio/audio.dart';
import 'package:apex_void/core/core.dart';
import 'package:apex_void/meta/meta.dart';
import 'package:apex_void/race/race.dart';
import 'package:apex_void/vehicle/vehicle.dart';
import 'package:apex_void/world/world.dart';
import 'package:flutter/foundation.dart';

/// Immutable summary of a finished race passed to the results screen.
final class RaceOutcome {
  const RaceOutcome({
    required this.mode,
    required this.biome,
    required this.weather,
    required this.difficulty,
    required this.trackSeed,
    required this.laps,
    required this.standings,
    required this.playerPosition,
    required this.raceTimeSec,
    required this.bestLapSec,
    required this.driftScore,
    required this.cleanLaps,
    required this.reward,
    required this.previousLevel,
    required this.newLevel,
    required this.newlyUnlockedAchievements,
    required this.dailyChallengeCompleted,
    required this.replay,
    this.isChampionshipRound = false,
  });

  final GameMode mode;
  final BiomeType biome;
  final WeatherType weather;
  final AiDifficulty difficulty;
  final int trackSeed;
  final int laps;
  final List<RacerProgress> standings;
  final int playerPosition;
  final double raceTimeSec;
  final double? bestLapSec;
  final double driftScore;
  final int cleanLaps;
  final RaceReward reward;
  final int previousLevel;
  final int newLevel;
  final List<AchievementUnlockEvent> newlyUnlockedAchievements;
  final bool dailyChallengeCompleted;
  final ReplayData? replay;
  final bool isChampionshipRound;
}

/// Application-level state controller tying persistence, garage, economy,
/// championship series, replays, daily challenge, and audio/accessibility
/// settings together across screens.
class GameController extends ChangeNotifier {
  GameController({SaveStore? saveStore, QualityPreference? initialQuality})
    : _saveStore = saveStore ?? InMemorySaveStore(),
      _qualityPreference = initialQuality ?? QualityPreference.auto,
      _snapshot = SaveSnapshot.initial() {
    _syncAudioMixerSettings();
  }

  final SaveStore _saveStore;
  final AudioMixer audioMixer = AudioMixer();
  final Map<String, ReplayData> _ghostReplays = <String, ReplayData>{};

  SaveSnapshot _snapshot;
  QualityPreference _qualityPreference;
  RaceRenderMode _renderMode = RaceRenderMode.autoSafe3d;
  ChampionshipSeries _championship = ChampionshipSeries.createDefault();
  ReplayData? _lastReplay;
  bool _loaded = false;
  bool _muted = false;
  bool _damageEnabled = true;

  SaveSnapshot get snapshot => _snapshot;
  QualityPreference get qualityPreference => _qualityPreference;
  RaceRenderMode get renderMode => _renderMode;
  ChampionshipSeries get championship => _championship;
  ReplayData? get lastReplay => _lastReplay;
  bool get isLoaded => _loaded;
  bool get isMuted => _muted;
  bool get damageEnabled => _damageEnabled;

  DailyChallenge get todayChallenge =>
      DailyChallenge.forUtcDate(DateTime.now().toUtc());

  bool get isDailyCompleted =>
      _snapshot.completedDailyDateKeys.contains(todayChallenge.dateKey);

  int get playerLevel => Economy.levelForTotalXp(_snapshot.totalXp);
  double get levelProgress => Economy.levelProgressFraction(_snapshot.totalXp);

  VehicleSpec get activeCarSpec => _snapshot.garage.activeUpgradedSpec;
  CarCustomization get activeCustomization =>
      _snapshot.garage.customizationFor(_snapshot.garage.selectedCarId);

  ReplayData? ghostReplayFor(int seed, BiomeType biome) =>
      _ghostReplays['${biome.name}_$seed'];

  Future<void> initialize() async {
    if (_loaded) return;
    try {
      final loaded = await _saveStore.load();
      if (loaded != null) {
        _snapshot = loaded;
      }
    } catch (_) {
      _snapshot = SaveSnapshot.initial();
    }
    _syncAudioMixerSettings();
    _loaded = true;
    notifyListeners();
  }

  void _syncAudioMixerSettings() {
    final v = _snapshot.accessibility.audioVolumes;
    audioMixer.settings = AudioSettings(
      master: v.master,
      engine: v.engine,
      sfx: v.sfx,
      music: v.music,
      crowd: v.crowd,
      muted: _muted,
    );
  }

  void _persist() {
    unawaited(_saveStore.save(_snapshot));
  }

  void setQualityPreference(QualityPreference pref) {
    if (_qualityPreference == pref) return;
    _qualityPreference = pref;
    notifyListeners();
  }

  void setRenderMode(RaceRenderMode mode) {
    if (_renderMode == mode) return;
    _renderMode = mode;
    notifyListeners();
  }

  void setMuted(bool muted) {
    if (_muted == muted) return;
    _muted = muted;
    _syncAudioMixerSettings();
    notifyListeners();
  }

  void setDamageEnabled(bool enabled) {
    if (_damageEnabled == enabled) return;
    _damageEnabled = enabled;
    notifyListeners();
  }

  void updateAccessibility(AccessibilitySettings settings) {
    _snapshot = _snapshot.copyWith(
      accessibility: settings,
      updatedAtUtc: DateTime.now().toUtc(),
    );
    _syncAudioMixerSettings();
    _persist();
    notifyListeners();
  }

  void startNewChampionship(AiDifficulty difficulty) {
    final seed = 2026 + (DateTime.now().millisecondsSinceEpoch % 10000);
    _championship = ChampionshipSeries.createDefault(
      baseSeed: seed,
      difficulty: difficulty,
    );
    notifyListeners();
  }

  void selectCar(String carId) {
    if (!_snapshot.garage.ownsCar(carId)) return;
    _snapshot = _snapshot.copyWith(
      garage: _snapshot.garage.selectCar(carId),
      updatedAtUtc: DateTime.now().toUtc(),
    );
    _persist();
    notifyListeners();
  }

  PurchaseResult<GarageState> buyCar(String carId) {
    final result = Economy.purchaseCar(
      garage: _snapshot.garage,
      credits: _snapshot.credits,
      carId: carId,
    );
    if (result.succeeded && result.value != null) {
      _snapshot = _snapshot.copyWith(
        garage: result.value,
        credits: result.remainingCredits,
        updatedAtUtc: DateTime.now().toUtc(),
      );
      _evaluateGarageAchievements();
      _persist();
      notifyListeners();
    }
    return result;
  }

  PurchaseResult<GarageState> buyOrEquipWheel(String carId, WheelStyle style) {
    final garage = _snapshot.garage;
    if (garage.ownsWheel(carId, style)) {
      _snapshot = _snapshot.copyWith(
        garage: garage.selectWheel(carId, style),
        updatedAtUtc: DateTime.now().toUtc(),
      );
      _persist();
      notifyListeners();
      return PurchaseResult<GarageState>.success(
        value: _snapshot.garage,
        cost: 0,
        remainingCredits: _snapshot.credits,
      );
    }
    final result = Economy.purchaseWheel(
      garage: garage,
      credits: _snapshot.credits,
      carId: carId,
      style: style,
    );
    if (result.succeeded && result.value != null) {
      _snapshot = _snapshot.copyWith(
        garage: result.value,
        credits: result.remainingCredits,
        updatedAtUtc: DateTime.now().toUtc(),
      );
      _persist();
      notifyListeners();
    }
    return result;
  }

  PurchaseResult<GarageState> buyUpgrade(
    String carId,
    UpgradeCategory category,
  ) {
    final result = Economy.purchaseUpgrade(
      garage: _snapshot.garage,
      credits: _snapshot.credits,
      carId: carId,
      category: category,
    );
    if (result.succeeded && result.value != null) {
      _snapshot = _snapshot.copyWith(
        garage: result.value,
        credits: result.remainingCredits,
        updatedAtUtc: DateTime.now().toUtc(),
      );
      _evaluateGarageAchievements();
      _persist();
      notifyListeners();
    }
    return result;
  }

  void updatePaint(String carId, CarPaint paint) {
    _snapshot = _snapshot.copyWith(
      garage: _snapshot.garage.setPaint(carId, paint),
      updatedAtUtc: DateTime.now().toUtc(),
    );
    _persist();
    notifyListeners();
  }

  void _evaluateGarageAchievements() {
    const ctx = AchievementContext(
      mode: GameMode.quickRace,
      biome: BiomeType.coastal,
      weather: WeatherType.clear,
      difficulty: AiDifficulty.pro,
      position: 8,
      finished: false,
    );
    final eval = _snapshot.achievements.evaluate(
      AchievementContext(
        mode: ctx.mode,
        biome: ctx.biome,
        weather: ctx.weather,
        difficulty: ctx.difficulty,
        position: ctx.position,
        finished: ctx.finished,
        ownedCarCount: _snapshot.garage.ownedCarCount,
      ),
      nowUtc: DateTime.now().toUtc(),
    );
    if (eval.newlyUnlocked.isNotEmpty) {
      var bonusCredits = 0;
      var bonusXp = 0;
      for (final event in eval.newlyUnlocked) {
        bonusCredits += event.rewardCredits;
        bonusXp += event.rewardXp;
      }
      _snapshot = _snapshot.copyWith(
        achievements: eval.tracker,
        credits: _snapshot.credits + bonusCredits,
        totalXp: _snapshot.totalXp + bonusXp,
      );
    }
  }

  RaceOutcome completeRace({
    required GameMode mode,
    required BiomeType biome,
    required WeatherType weather,
    required AiDifficulty difficulty,
    required int trackSeed,
    required int laps,
    required List<RacerProgress> standings,
    required int playerPosition,
    required double raceTimeSec,
    required double? bestLapSec,
    required double driftScore,
    required int cleanLaps,
    required double maxSpeedKmh,
    required bool isDailyChallenge,
    required bool isChampionshipRound,
    ReplayData? replay,
  }) {
    final prevLevel = playerLevel;
    final daily = todayChallenge;
    final dailyCompleted =
        isDailyChallenge &&
        !isDailyCompleted &&
        daily.isCompletedBy(
          finished: true,
          position: playerPosition,
          raceTimeSec: raceTimeSec,
          driftScore: driftScore,
        );

    final reward = Economy.calculateRaceReward(
      RaceFinishReport(
        mode: mode,
        difficulty: difficulty,
        position: playerPosition,
        totalRacers: standings.length,
        driftScore: driftScore,
        cleanLaps: cleanLaps,
        dailyBonusCredits: daily.bonusCredits,
        dailyBonusXp: daily.bonusXp,
        dailyChallengeCompleted: dailyCompleted,
      ),
    );

    final trackKey = '${biome.name}_$trackSeed';
    var next = _snapshot.copyWith(
      credits: _snapshot.credits + reward.totalCredits,
      totalXp: _snapshot.totalXp + reward.totalXp,
      totalRacesCompleted: _snapshot.totalRacesCompleted + 1,
      totalWins: _snapshot.totalWins + (playerPosition == 1 ? 1 : 0),
      updatedAtUtc: DateTime.now().toUtc(),
    );
    if (bestLapSec != null && bestLapSec > 0) {
      next = next.recordBestLap(trackKey, bestLapSec);
    }
    if (driftScore > 0) {
      next = next.recordBestDrift(trackKey, driftScore);
    }
    if (dailyCompleted) {
      next = next.markDailyCompleted(daily.dateKey);
    }

    final eval = next.achievements.evaluate(
      AchievementContext(
        mode: mode,
        biome: biome,
        weather: weather,
        difficulty: difficulty,
        position: playerPosition,
        finished: true,
        driftScore: driftScore,
        topSpeedKmh: maxSpeedKmh,
        cleanLaps: cleanLaps,
        ownedCarCount: next.garage.ownedCarCount,
        dailyChallengeCompleted: dailyCompleted,
      ),
      nowUtc: DateTime.now().toUtc(),
    );

    var bonusCredits = 0;
    var bonusXp = 0;
    for (final event in eval.newlyUnlocked) {
      bonusCredits += event.rewardCredits;
      bonusXp += event.rewardXp;
    }

    _snapshot = next.copyWith(
      achievements: eval.tracker,
      credits: next.credits + bonusCredits,
      totalXp: next.totalXp + bonusXp,
    );

    if (isChampionshipRound) {
      _championship = _championship.recordRoundResults(standings);
    }

    if (replay != null) {
      _lastReplay = replay;
      final existingGhost = _ghostReplays[trackKey];
      if (existingGhost == null ||
          replay.raceTimeSec < existingGhost.raceTimeSec) {
        _ghostReplays[trackKey] = replay;
      }
    }

    _persist();
    notifyListeners();

    return RaceOutcome(
      mode: mode,
      biome: biome,
      weather: weather,
      difficulty: difficulty,
      trackSeed: trackSeed,
      laps: laps,
      standings: standings,
      playerPosition: playerPosition,
      raceTimeSec: raceTimeSec,
      bestLapSec: bestLapSec,
      driftScore: driftScore,
      cleanLaps: cleanLaps,
      reward: reward,
      previousLevel: prevLevel,
      newLevel: playerLevel,
      newlyUnlockedAchievements: eval.newlyUnlocked,
      dailyChallengeCompleted: dailyCompleted,
      replay: replay,
      isChampionshipRound: isChampionshipRound,
    );
  }

  Future<void> resetAllProgress() async {
    await _saveStore.clear();
    _snapshot = SaveSnapshot.initial(nowUtc: DateTime.now().toUtc());
    _lastReplay = null;
    _ghostReplays.clear();
    _championship = ChampionshipSeries.createDefault();
    _syncAudioMixerSettings();
    notifyListeners();
  }
}
