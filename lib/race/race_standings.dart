import 'race_rules.dart';

/// Compares two racers according to race standings rules.
///
/// Order:
/// 1. Active & finished racers ahead of eliminated racers.
/// 2. Finished racers ahead of active racers, sorted by `raceTimeSec` ascending.
/// 3. Active racers sorted by `totalProgress` descending.
/// 4. Eliminated racers ordered by later knockout (`eliminationRound` desc),
///    then `totalProgress` descending.
int _compareRacers(RacerProgress a, RacerProgress b) {
  if (a.eliminated != b.eliminated) {
    return a.eliminated ? 1 : -1;
  }
  if (a.eliminated && b.eliminated) {
    final roundCmp = b.eliminationRound.compareTo(a.eliminationRound);
    if (roundCmp != 0) {
      return roundCmp;
    }
    final progCmp = b.totalProgress.compareTo(a.totalProgress);
    if (progCmp != 0) {
      return progCmp;
    }
    return a.id.compareTo(b.id);
  }

  if (a.finished != b.finished) {
    return a.finished ? -1 : 1;
  }
  if (a.finished && b.finished) {
    final timeCmp = a.raceTimeSec.compareTo(b.raceTimeSec);
    if (timeCmp != 0) {
      return timeCmp;
    }
    final progCmp = b.totalProgress.compareTo(a.totalProgress);
    if (progCmp != 0) {
      return progCmp;
    }
    return a.id.compareTo(b.id);
  }

  final progCmp = b.totalProgress.compareTo(a.totalProgress);
  if (progCmp != 0) {
    return progCmp;
  }
  return a.id.compareTo(b.id);
}

/// Zero-allocation in-place standings sort that assigns 1-based positions.
///
/// Finished racers rank first by `raceTimeSec` ascending, active racers follow
/// by `totalProgress` descending, and eliminated racers rank last.
void updateStandings(List<RacerProgress> racers) {
  racers.sort(_compareRacers);
  for (var i = 0; i < racers.length; i++) {
    racers[i].position = i + 1;
  }
}

/// Zero-allocation position update preserving the caller's list order.
///
/// Useful when `racers[i]` must remain index-aligned with parallel `cars[i]`
/// lists inside simulation loops.
void computePositionsInPlace(List<RacerProgress> racers) {
  final n = racers.length;
  for (var i = 0; i < n; i++) {
    var rank = 1;
    final ri = racers[i];
    for (var j = 0; j < n; j++) {
      if (i == j) {
        continue;
      }
      if (_compareRacers(racers[j], ri) < 0) {
        rank++;
      }
    }
    ri.position = rank;
  }
}