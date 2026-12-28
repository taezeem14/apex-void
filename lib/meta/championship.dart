import '../ai/ai_driver.dart';
import '../race/race_rules.dart';
import '../world/biome.dart';

/// Configuration for a single round inside a [ChampionshipSeries].
final class ChampionshipRound {
  /// Creates an immutable championship round definition.
  const ChampionshipRound({
    required this.roundNumber,
    required this.name,
    required this.seed,
    required this.biome,
    required this.weather,
    required this.laps,
    required this.difficulty,
  });

  /// 1-based round index (`1..rounds.length`).
  final int roundNumber;

  /// Display title shown in the championship schedule.
  final String name;

  /// Deterministic track generation seed.
  final int seed;

  /// Track biome for this round.
  final BiomeType biome;

  /// Weather condition for this round.
  final WeatherType weather;

  /// Laps required to finish this round.
  final int laps;

  /// AI difficulty tier for this round.
  final AiDifficulty difficulty;
}

/// Cumulative championship standing entry for a single driver.
final class ChampionshipStanding {
  /// Creates a driver standing record.
  const ChampionshipStanding({
    required this.driverId,
    required this.name,
    required this.isPlayer,
    required this.points,
    required this.wins,
    required this.bestFinish,
  });

  /// Stable racer identifier (`'player'` or AI id).
  final String driverId;

  /// Display name rendered in standings.
  final String name;

  /// Whether this entry represents the human player.
  final bool isPlayer;

  /// Cumulative series points.
  final int points;

  /// Number of P1 round finishes.
  final int wins;

  /// Best finishing position achieved so far (`1..8`).
  final int bestFinish;

  ChampionshipStanding withRoundResult({
    required int finishPosition,
    required int earnedPoints,
  }) {
    final safePos = finishPosition.clamp(1, 8);
    return ChampionshipStanding(
      driverId: driverId,
      name: name,
      isPlayer: isPlayer,
      points: points + earnedPoints,
      wins: wins + (safePos == 1 ? 1 : 0),
      bestFinish: safePos < bestFinish ? safePos : bestFinish,
    );
  }
}

/// Active 4-round APEX//VOID championship series state.
final class ChampionshipSeries {
  /// Creates a championship series with ordered [rounds] and [standings].
  ChampionshipSeries({
    required List<ChampionshipRound> rounds,
    required List<ChampionshipStanding> standings,
    this.currentRoundIndex = 0,
  }) : rounds = List<ChampionshipRound>.unmodifiable(rounds),
       standings = List<ChampionshipStanding>.unmodifiable(standings);

  /// Standard 4-round APEX//VOID World Series schedule.
  factory ChampionshipSeries.createDefault({
    int baseSeed = 2026,
    AiDifficulty difficulty = AiDifficulty.pro,
    List<String> aiNames = const <String>[
      'KAI-01',
      'VEX-02',
      'NYX-03',
      'SOL-04',
      'ZED-05',
      'LUX-06',
      'ION-07',
    ],
  }) {
    final rounds = <ChampionshipRound>[
      ChampionshipRound(
        roundNumber: 1,
        name: 'COASTAL HORIZON',
        seed: baseSeed + 101,
        biome: BiomeType.coastal,
        weather: WeatherType.clear,
        laps: 2,
        difficulty: difficulty,
      ),
      ChampionshipRound(
        roundNumber: 2,
        name: 'ALPINE SWITCHBACK',
        seed: baseSeed + 313,
        biome: BiomeType.mountain,
        weather: WeatherType.fog,
        laps: 2,
        difficulty: difficulty,
      ),
      ChampionshipRound(
        roundNumber: 3,
        name: 'NEON ARTERIAL',
        seed: baseSeed + 577,
        biome: BiomeType.neonCity,
        weather: WeatherType.clear,
        laps: 3,
        difficulty: difficulty,
      ),
      ChampionshipRound(
        roundNumber: 4,
        name: 'VOID DOWNPOUR FINALE',
        seed: baseSeed + 997,
        biome: BiomeType.neonCity,
        weather: WeatherType.rain,
        laps: 3,
        difficulty: difficulty,
      ),
    ];

    final standings = <ChampionshipStanding>[
      const ChampionshipStanding(
        driverId: 'player',
        name: 'YOU',
        isPlayer: true,
        points: 0,
        wins: 0,
        bestFinish: 8,
      ),
      for (var i = 0; i < aiNames.length; i++)
        ChampionshipStanding(
          driverId: 'ai_$i',
          name: aiNames[i],
          isPlayer: false,
          points: 0,
          wins: 0,
          bestFinish: 8,
        ),
    ];

    return ChampionshipSeries(rounds: rounds, standings: standings);
  }

  /// Standard points awarded for positions `1..8`.
  static const List<int> pointsTable = <int>[25, 18, 15, 12, 10, 8, 6, 4];

  /// Ordered series rounds.
  final List<ChampionshipRound> rounds;

  /// Cumulative standings sorted descending by points, then wins.
  final List<ChampionshipStanding> standings;

  /// 0-based index of the next round to play.
  final int currentRoundIndex;

  /// Whether all rounds in the series have been completed.
  bool get isComplete => currentRoundIndex >= rounds.length;

  /// Active round, or `null` once the championship is complete.
  ChampionshipRound? get currentRound =>
      isComplete ? null : rounds[currentRoundIndex];

  /// Returns points awarded for a 1-based [position].
  static int pointsForPosition(int position) {
    final idx = position - 1;
    if (idx < 0 || idx >= pointsTable.length) {
      return 0;
    }
    return pointsTable[idx];
  }

  /// Applies completed round [results] (ordered P1..P8) and advances index.
  ChampionshipSeries recordRoundResults(List<RacerProgress> results) {
    final byId = <String, ChampionshipStanding>{
      for (final entry in standings) entry.driverId: entry,
    };

    for (var i = 0; i < results.length; i++) {
      final racer = results[i];
      final finishPos = racer.position > 0 ? racer.position : (i + 1);
      final pts = pointsForPosition(finishPos);
      final existing = byId[racer.id];
      if (existing != null) {
        byId[racer.id] = existing.withRoundResult(
          finishPosition: finishPos,
          earnedPoints: pts,
        );
      }
    }

    final sorted = byId.values.toList()
      ..sort((ChampionshipStanding a, ChampionshipStanding b) {
        final byPts = b.points.compareTo(a.points);
        if (byPts != 0) return byPts;
        final byWins = b.wins.compareTo(a.wins);
        if (byWins != 0) return byWins;
        final byBest = a.bestFinish.compareTo(b.bestFinish);
        if (byBest != 0) return byBest;
        return a.name.compareTo(b.name);
      });

    return ChampionshipSeries(
      rounds: rounds,
      standings: sorted,
      currentRoundIndex: currentRoundIndex + 1,
    );
  }
}