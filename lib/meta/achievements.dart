import '../ai/ai_driver.dart';
import '../race/race_rules.dart';
import '../world/biome.dart';

/// Stable identifiers for all 12 concrete APEX//VOID achievements.
enum AchievementId {
  /// Win any race event.
  firstVictory,

  /// Bank 5,000 or more drift points in a single race.
  driftKing,

  /// Reach 300 km/h or faster.
  speedDemon,

  /// Complete a clean collision-free lap.
  cleanLap,

  /// Win a race under rain weather conditions.
  rainMaster,

  /// Finish a race on the Neon Metro biome.
  nightRunner,

  /// Win a race on the Coastal Circuit biome.
  coastalCruiser,

  /// Win a race on the Alpine Pass biome.
  mountainTamer,

  /// Own 4 or more vehicles in the garage.
  garageCollector,

  /// Win a race against Void Tier AI opponents.
  voidUnleashed,

  /// Win an Elimination mode race.
  eliminationSurvivor,

  /// Complete a Daily Challenge objective.
  dailyChallenger,
}

/// Static definition and reward metadata for an achievement.
final class AchievementDef {
  /// Creates an immutable achievement definition.
  const AchievementDef({
    required this.id,
    required this.title,
    required this.description,
    required this.rewardCredits,
    required this.rewardXp,
  });

  /// Unique achievement identifier.
  final AchievementId id;

  /// Short uppercase title for UI badges and toasts.
  final String title;

  /// Concrete unlock condition displayed to the player.
  final String description;

  /// One-time credit reward granted upon unlocking.
  final int rewardCredits;

  /// One-time XP reward granted upon unlocking.
  final int rewardXp;
}

/// Complete catalog of the 12 APEX//VOID achievements.
const List<AchievementDef> allAchievements = <AchievementDef>[
  AchievementDef(
    id: AchievementId.firstVictory,
    title: 'FIRST VICTORY',
    description: 'Finish P1 in any race event.',
    rewardCredits: 2500,
    rewardXp: 250,
  ),
  AchievementDef(
    id: AchievementId.driftKing,
    title: 'DRIFT KING',
    description: 'Score 5,000 or more drift points in a single race.',
    rewardCredits: 4000,
    rewardXp: 350,
  ),
  AchievementDef(
    id: AchievementId.speedDemon,
    title: 'SPEED DEMON',
    description: 'Reach 300 km/h or higher on any circuit.',
    rewardCredits: 3500,
    rewardXp: 300,
  ),
  AchievementDef(
    id: AchievementId.cleanLap,
    title: 'CLEAN LAP',
    description: 'Complete a lap with zero heavy wall or car impacts.',
    rewardCredits: 2000,
    rewardXp: 200,
  ),
  AchievementDef(
    id: AchievementId.rainMaster,
    title: 'RAIN MASTER',
    description: 'Win a race in rain weather.',
    rewardCredits: 5000,
    rewardXp: 450,
  ),
  AchievementDef(
    id: AchievementId.nightRunner,
    title: 'NIGHT RUNNER',
    description: 'Finish a race in the Neon Metro biome.',
    rewardCredits: 3000,
    rewardXp: 275,
  ),
  AchievementDef(
    id: AchievementId.coastalCruiser,
    title: 'COASTAL CRUISER',
    description: 'Win a race on the Coastal Circuit.',
    rewardCredits: 3000,
    rewardXp: 275,
  ),
  AchievementDef(
    id: AchievementId.mountainTamer,
    title: 'MOUNTAIN TAMER',
    description: 'Win a race on the Alpine Pass.',
    rewardCredits: 3500,
    rewardXp: 325,
  ),
  AchievementDef(
    id: AchievementId.garageCollector,
    title: 'GARAGE COLLECTOR',
    description: 'Own 4 or more cars in your garage.',
    rewardCredits: 7500,
    rewardXp: 600,
  ),
  AchievementDef(
    id: AchievementId.voidUnleashed,
    title: 'VOID UNLEASHED',
    description: 'Win a race against Void Tier AI.',
    rewardCredits: 10000,
    rewardXp: 850,
  ),
  AchievementDef(
    id: AchievementId.eliminationSurvivor,
    title: 'ELIMINATION SURVIVOR',
    description: 'Win an Elimination race.',
    rewardCredits: 6000,
    rewardXp: 500,
  ),
  AchievementDef(
    id: AchievementId.dailyChallenger,
    title: 'DAILY CHALLENGER',
    description: 'Complete any UTC Daily Challenge objective.',
    rewardCredits: 5000,
    rewardXp: 450,
  ),
];

/// Looks up the [AchievementDef] metadata for [id].
AchievementDef achievementDefFor(AchievementId id) {
  for (final def in allAchievements) {
    if (def.id == id) {
      return def;
    }
  }
  return allAchievements.first;
}

/// Event emitted once when a previously locked achievement unlocks.
final class AchievementUnlockEvent {
  /// Creates an unlock event carrying the achievement reward payout.
  const AchievementUnlockEvent({
    required this.id,
    required this.unlockedAtUtc,
    required this.rewardCredits,
    required this.rewardXp,
  });

  /// Unlocked achievement identifier.
  final AchievementId id;

  /// UTC timestamp when the unlock occurred.
  final DateTime unlockedAtUtc;

  /// Credits earned for this unlock.
  final int rewardCredits;

  /// XP earned for this unlock.
  final int rewardXp;
}

/// Telemetry and garage facts evaluated by [AchievementTracker.evaluate].
final class AchievementContext {
  /// Creates an achievement evaluation context.
  const AchievementContext({
    required this.mode,
    required this.biome,
    required this.weather,
    required this.difficulty,
    required this.position,
    required this.finished,
    this.driftScore = 0.0,
    this.topSpeedKmh = 0.0,
    this.cleanLaps = 0,
    this.ownedCarCount = 1,
    this.dailyChallengeCompleted = false,
  });

  /// Active or completed game mode.
  final GameMode mode;

  /// Track biome.
  final BiomeType biome;

  /// Track weather condition.
  final WeatherType weather;

  /// AI difficulty preset.
  final AiDifficulty difficulty;

  /// Player's 1-based standing.
  final int position;

  /// Whether the player finished the event.
  final bool finished;

  /// Banked player drift score for the race.
  final double driftScore;

  /// Peak vehicle speed in km/h.
  final double topSpeedKmh;

  /// Clean collision-free laps completed in the race.
  final int cleanLaps;

  /// Total vehicles owned in the player's garage.
  final int ownedCarCount;

  /// Whether a UTC Daily Challenge objective was completed.
  final bool dailyChallengeCompleted;
}

/// Immutable unlock tracker storing UTC completion timestamps for achievements.
final class AchievementTracker {
  /// Creates a tracker pre-populated with optional [unlockedAtUtc] entries.
  AchievementTracker({Map<AchievementId, DateTime>? unlockedAtUtc})
    : _unlockedAt =
          Map<AchievementId, DateTime>.unmodifiable(<AchievementId, DateTime>{
            if (unlockedAtUtc != null)
              for (final entry in unlockedAtUtc.entries)
                entry.key: entry.value.toUtc(),
          });

  /// Creates an empty tracker with zero unlocked achievements.
  factory AchievementTracker.initial() => AchievementTracker();

  /// Reconstructs unlock state from serialized JSON, ignoring unknown IDs.
  factory AchievementTracker.fromJson(Map<String, dynamic> json) {
    final unlocked = <AchievementId, DateTime>{};
    final rawMap = json['unlocked'];
    if (rawMap is Map<String, dynamic>) {
      for (final entry in rawMap.entries) {
        final id = _tryParseId(entry.key);
        final rawTime = entry.value;
        if (id != null && rawTime is String) {
          final parsed = DateTime.tryParse(rawTime);
          if (parsed != null) {
            unlocked[id] = parsed.toUtc();
          }
        }
      }
    }
    return AchievementTracker(unlockedAtUtc: unlocked);
  }

  final Map<AchievementId, DateTime> _unlockedAt;

  /// Unmodifiable set of unlocked achievement IDs.
  Set<AchievementId> get unlockedIds =>
      Set<AchievementId>.unmodifiable(_unlockedAt.keys);

  /// Number of unlocked achievements.
  int get unlockedCount => _unlockedAt.length;

  /// Total number of achievements in the catalog (`12`).
  int get totalCount => allAchievements.length;

  /// Whether [id] has been unlocked.
  bool isUnlocked(AchievementId id) => _unlockedAt.containsKey(id);

  /// UTC timestamp when [id] was unlocked, or `null` if locked.
  DateTime? unlockedAt(AchievementId id) => _unlockedAt[id];

  /// Evaluates [context] and returns an updated tracker plus newly unlocked
  /// events (rewards should be granted once per returned event).
  ({AchievementTracker tracker, List<AchievementUnlockEvent> newlyUnlocked})
  evaluate(AchievementContext context, {DateTime? nowUtc}) {
    final timestamp = (nowUtc ?? DateTime.now()).toUtc();
    final nextMap = Map<AchievementId, DateTime>.from(_unlockedAt);
    final events = <AchievementUnlockEvent>[];

    final won = context.finished && context.position == 1;

    void check(AchievementId id, bool condition) {
      if (condition && !nextMap.containsKey(id)) {
        nextMap[id] = timestamp;
        final def = achievementDefFor(id);
        events.add(
          AchievementUnlockEvent(
            id: id,
            unlockedAtUtc: timestamp,
            rewardCredits: def.rewardCredits,
            rewardXp: def.rewardXp,
          ),
        );
      }
    }

    check(AchievementId.firstVictory, won);
    check(AchievementId.driftKing, context.driftScore >= 5000.0);
    check(AchievementId.speedDemon, context.topSpeedKmh >= 300.0);
    check(AchievementId.cleanLap, context.cleanLaps >= 1);
    check(AchievementId.rainMaster, won && context.weather == WeatherType.rain);
    check(
      AchievementId.nightRunner,
      context.finished && context.biome == BiomeType.neonCity,
    );
    check(
      AchievementId.coastalCruiser,
      won && context.biome == BiomeType.coastal,
    );
    check(
      AchievementId.mountainTamer,
      won && context.biome == BiomeType.mountain,
    );
    check(AchievementId.garageCollector, context.ownedCarCount >= 4);
    check(
      AchievementId.voidUnleashed,
      won && context.difficulty == AiDifficulty.voidTier,
    );
    check(
      AchievementId.eliminationSurvivor,
      won && context.mode == GameMode.elimination,
    );
    check(AchievementId.dailyChallenger, context.dailyChallengeCompleted);

    if (events.isEmpty) {
      return (tracker: this, newlyUnlocked: events);
    }
    return (
      tracker: AchievementTracker(unlockedAtUtc: nextMap),
      newlyUnlocked: events,
    );
  }

  /// Returns a copy with [id] explicitly unlocked if not already unlocked.
  AchievementTracker unlock(AchievementId id, {DateTime? nowUtc}) {
    if (_unlockedAt.containsKey(id)) {
      return this;
    }
    final nextMap = Map<AchievementId, DateTime>.from(_unlockedAt);
    nextMap[id] = (nowUtc ?? DateTime.now()).toUtc();
    return AchievementTracker(unlockedAtUtc: nextMap);
  }

  /// Serializes unlocked achievement timestamps to a JSON-compatible map.
  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    final keys = _unlockedAt.keys.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    for (final key in keys) {
      map[key.name] = _unlockedAt[key]!.toUtc().toIso8601String();
    }
    return <String, dynamic>{'unlocked': map};
  }

  static AchievementId? _tryParseId(String raw) {
    for (final id in AchievementId.values) {
      if (id.name == raw) {
        return id;
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is! AchievementTracker ||
        other._unlockedAt.length != _unlockedAt.length) {
      return false;
    }
    for (final entry in _unlockedAt.entries) {
      if (other._unlockedAt[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode {
    final keys = _unlockedAt.keys.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    return Object.hashAll(keys.map((k) => Object.hash(k, _unlockedAt[k])));
  }
}