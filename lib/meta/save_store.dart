import 'dart:convert';
import 'dart:math' as math;

import '../vehicle/vehicle_spec.dart';
import 'accessibility_settings.dart';
import 'achievements.dart';
import 'garage_state.dart';

/// Current persisted save snapshot schema version.
const int currentSaveSchemaVersion = 2;

/// Migrates a raw decoded save JSON map forward to [currentSaveSchemaVersion].
///
/// Does not mutate [raw]. Currently supports upgrading legacy v1 saves
/// (flat `xp`, `ownedCars`, `selectedCar`, `carUpgrades`, `unlockedAchievements`,
/// flat `settings`, `bestLaps`, `bestDrifts`, `completedDailies`,
/// `racesCompleted`, `wins`) to v2.
///
/// Throws [FormatException] if `schemaVersion` is non-integer or newer than
/// [currentSaveSchemaVersion].
Map<String, dynamic> migrateSaveJson(Map<String, dynamic> raw) {
  final rawVersion = raw['schemaVersion'] ?? raw['version'] ?? 1;
  if (rawVersion is! int || rawVersion < 1) {
    throw FormatException('Invalid save schemaVersion: $rawVersion');
  }
  if (rawVersion > currentSaveSchemaVersion) {
    throw FormatException(
      'Unsupported future save schemaVersion: $rawVersion '
      '(max supported: $currentSaveSchemaVersion).',
    );
  }

  if (rawVersion == currentSaveSchemaVersion) {
    return Map<String, dynamic>.from(raw);
  }

  // Migrate v1 -> v2 without mutating `raw`.
  final migrated = _migrateV1ToV2(raw);
  return migrated;
}

Map<String, dynamic> _migrateV1ToV2(Map<String, dynamic> v1) {
  final credits = _readInt(v1['credits'], fallback: 0);
  final totalXp = _readInt(v1['totalXp'] ?? v1['xp'], fallback: 0);

  // Build v2 garage structure from v1 flat fields.
  final ownedCarIds = <String>{VehicleSpec.phantom.id};
  final rawOwnedCars = v1['ownedCars'] ?? v1['ownedCarIds'];
  if (rawOwnedCars is List<dynamic>) {
    for (final item in rawOwnedCars) {
      if (item is String && GarageState.specById(item) != null) {
        ownedCarIds.add(item);
      }
    }
  }

  final rawSelected = v1['selectedCar'] ?? v1['selectedCarId'];
  final selectedCarId =
      rawSelected is String && ownedCarIds.contains(rawSelected)
      ? rawSelected
      : VehicleSpec.phantom.id;

  final customizations = <String, dynamic>{};
  final rawCarUpgrades = v1['carUpgrades'];
  if (rawCarUpgrades is Map<String, dynamic>) {
    for (final entry in rawCarUpgrades.entries) {
      final spec = GarageState.specById(entry.key);
      final upgradeMap = entry.value;
      if (spec != null && upgradeMap is Map<String, dynamic>) {
        customizations[entry.key] = <String, dynamic>{
          'paint': <String, dynamic>{
            'colorHex': spec.primaryHex,
            'metallic': 0.72,
            'matte': false,
          },
          'wheelStyle': WheelStyle.stockSpoke.name,
          'ownedWheels': <String>[WheelStyle.stockSpoke.name],
          'upgrades': Map<String, dynamic>.from(upgradeMap),
        };
      }
    }
  }

  // Build v2 achievements map from v1 string list.
  final unlockedMap = <String, dynamic>{};
  final rawAchievements = v1['unlockedAchievements'];
  final fallbackIso =
      (v1['updatedAtUtc'] is String ? v1['updatedAtUtc'] as String : null) ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true).toIso8601String();
  if (rawAchievements is List<dynamic>) {
    for (final item in rawAchievements) {
      if (item is String) {
        unlockedMap[item] = fallbackIso;
      }
    }
  } else if (v1['achievements'] is Map<String, dynamic>) {
    final existingAch = v1['achievements'] as Map<String, dynamic>;
    final existingUnlocked = existingAch['unlocked'];
    if (existingUnlocked is Map<String, dynamic>) {
      unlockedMap.addAll(existingUnlocked);
    }
  }

  // Build v2 accessibility + nested audioVolumes from flat v1 settings map.
  final rawSettings = v1['settings'] ?? v1['accessibility'];
  final accessibility = <String, dynamic>{};
  if (rawSettings is Map<String, dynamic>) {
    accessibility['colorBlindSafeHud'] =
        rawSettings['colorBlindSafeHud'] is bool
        ? rawSettings['colorBlindSafeHud']
        : false;
    accessibility['reducedMotion'] = rawSettings['reducedMotion'] is bool
        ? rawSettings['reducedMotion']
        : false;
    accessibility['textScale'] = rawSettings['textScale'] is num
        ? (rawSettings['textScale'] as num).toDouble()
        : 1.0;
    accessibility['hapticsEnabled'] = rawSettings['hapticsEnabled'] is bool
        ? rawSettings['hapticsEnabled']
        : true;
    accessibility['controlScheme'] = rawSettings['controlScheme'] is String
        ? rawSettings['controlScheme']
        : 'touch';
    accessibility['steeringSensitivity'] =
        rawSettings['steeringSensitivity'] is num
        ? (rawSettings['steeringSensitivity'] as num).toDouble()
        : 1.0;
    accessibility['tiltSensitivity'] = rawSettings['tiltSensitivity'] is num
        ? (rawSettings['tiltSensitivity'] as num).toDouble()
        : 1.0;
    accessibility['gamepadDeadzone'] = rawSettings['gamepadDeadzone'] is num
        ? (rawSettings['gamepadDeadzone'] as num).toDouble()
        : 0.12;
    accessibility['catchUpEnabled'] = rawSettings['catchUpEnabled'] is bool
        ? rawSettings['catchUpEnabled']
        : true;

    final rawAudio = rawSettings['audioVolumes'];
    if (rawAudio is Map<String, dynamic>) {
      accessibility['audioVolumes'] = Map<String, dynamic>.from(rawAudio);
    } else {
      accessibility['audioVolumes'] = <String, dynamic>{
        'master': rawSettings['masterVolume'] is num
            ? (rawSettings['masterVolume'] as num).toDouble()
            : 0.85,
        'engine': rawSettings['engineVolume'] is num
            ? (rawSettings['engineVolume'] as num).toDouble()
            : 0.80,
        'sfx': rawSettings['sfxVolume'] is num
            ? (rawSettings['sfxVolume'] as num).toDouble()
            : 0.80,
        'music': rawSettings['musicVolume'] is num
            ? (rawSettings['musicVolume'] as num).toDouble()
            : 0.65,
        'crowd': rawSettings['crowdVolume'] is num
            ? (rawSettings['crowdVolume'] as num).toDouble()
            : 0.55,
      };
    }
  }

  final rawBestLaps = v1['bestLapTimesSec'] ?? v1['bestLaps'];
  final rawBestDrifts = v1['bestDriftScores'] ?? v1['bestDrifts'];
  final rawDailies = v1['completedDailyDateKeys'] ?? v1['completedDailies'];

  return <String, dynamic>{
    'schemaVersion': currentSaveSchemaVersion,
    'credits': credits,
    'totalXp': totalXp,
    'garage': <String, dynamic>{
      'ownedCarIds': ownedCarIds.toList()..sort(),
      'selectedCarId': selectedCarId,
      'customizations': customizations,
    },
    'achievements': <String, dynamic>{'unlocked': unlockedMap},
    'accessibility': accessibility,
    'bestLapTimesSec': rawBestLaps is Map<String, dynamic>
        ? Map<String, dynamic>.from(rawBestLaps)
        : <String, dynamic>{},
    'bestDriftScores': rawBestDrifts is Map<String, dynamic>
        ? Map<String, dynamic>.from(rawBestDrifts)
        : <String, dynamic>{},
    'completedDailyDateKeys': rawDailies is List<dynamic>
        ? List<dynamic>.from(rawDailies)
        : <dynamic>[],
    'totalRacesCompleted': _readInt(
      v1['totalRacesCompleted'] ?? v1['racesCompleted'],
      fallback: 0,
    ),
    'totalWins': _readInt(v1['totalWins'] ?? v1['wins'], fallback: 0),
    'updatedAtUtc': fallbackIso,
  };
}

int _readInt(Object? raw, {required int fallback}) {
  if (raw is int) {
    return raw;
  }
  if (raw is num) {
    return raw.round();
  }
  return fallback;
}

/// Complete versioned player save snapshot ready for JSON or Drift storage.
final class SaveSnapshot {
  /// Creates an immutable save snapshot.
  SaveSnapshot({
    this.schemaVersion = currentSaveSchemaVersion,
    int credits = 0,
    int totalXp = 0,
    GarageState? garage,
    AchievementTracker? achievements,
    this.accessibility = const AccessibilitySettings(),
    Map<String, double>? bestLapTimesSec,
    Map<String, double>? bestDriftScores,
    Set<String>? completedDailyDateKeys,
    int totalRacesCompleted = 0,
    int totalWins = 0,
    DateTime? updatedAtUtc,
  }) : credits = math.max(0, credits),
       totalXp = math.max(0, totalXp),
       garage = garage ?? GarageState.initial(),
       achievements = achievements ?? AchievementTracker.initial(),
       bestLapTimesSec = Map<String, double>.unmodifiable(
         bestLapTimesSec ?? const <String, double>{},
       ),
       bestDriftScores = Map<String, double>.unmodifiable(
         bestDriftScores ?? const <String, double>{},
       ),
       completedDailyDateKeys = Set<String>.unmodifiable(
         completedDailyDateKeys ?? const <String>{},
       ),
       totalRacesCompleted = math.max(0, totalRacesCompleted),
       totalWins = math.max(0, totalWins),
       updatedAtUtc = (updatedAtUtc ?? DateTime.now()).toUtc();

  /// Creates a clean starter save profile.
  factory SaveSnapshot.initial({DateTime? nowUtc}) {
    return SaveSnapshot(updatedAtUtc: nowUtc);
  }

  /// Decodes a [SaveSnapshot] from JSON, migrating older schemas automatically.
  factory SaveSnapshot.fromJson(Map<String, dynamic> rawJson) {
    final json = migrateSaveJson(rawJson);

    final rawGarage = json['garage'];
    final garage = rawGarage is Map<String, dynamic>
        ? GarageState.fromJson(rawGarage)
        : GarageState.initial();

    final rawAchievements = json['achievements'];
    final achievements = rawAchievements is Map<String, dynamic>
        ? AchievementTracker.fromJson(rawAchievements)
        : AchievementTracker.initial();

    final rawAccessibility = json['accessibility'];
    final accessibility = rawAccessibility is Map<String, dynamic>
        ? AccessibilitySettings.fromJson(rawAccessibility)
        : const AccessibilitySettings();

    final bestLaps = <String, double>{};
    final rawBestLaps = json['bestLapTimesSec'];
    if (rawBestLaps is Map<String, dynamic>) {
      for (final entry in rawBestLaps.entries) {
        final v = entry.value;
        if (v is num && v.toDouble().isFinite && v.toDouble() > 0.0) {
          bestLaps[entry.key] = v.toDouble();
        }
      }
    }

    final bestDrifts = <String, double>{};
    final rawBestDrifts = json['bestDriftScores'];
    if (rawBestDrifts is Map<String, dynamic>) {
      for (final entry in rawBestDrifts.entries) {
        final v = entry.value;
        if (v is num && v.toDouble().isFinite && v.toDouble() >= 0.0) {
          bestDrifts[entry.key] = v.toDouble();
        }
      }
    }

    final completedDailies = <String>{};
    final rawDailies = json['completedDailyDateKeys'];
    if (rawDailies is List<dynamic>) {
      for (final item in rawDailies) {
        if (item is String && item.isNotEmpty) {
          completedDailies.add(item);
        }
      }
    }

    final rawUpdated = json['updatedAtUtc'];
    final updatedAt = rawUpdated is String
        ? (DateTime.tryParse(rawUpdated)?.toUtc() ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))
        : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

    return SaveSnapshot(
      credits: _readInt(json['credits'], fallback: 0),
      totalXp: _readInt(json['totalXp'], fallback: 0),
      garage: garage,
      achievements: achievements,
      accessibility: accessibility,
      bestLapTimesSec: bestLaps,
      bestDriftScores: bestDrifts,
      completedDailyDateKeys: completedDailies,
      totalRacesCompleted: _readInt(json['totalRacesCompleted'], fallback: 0),
      totalWins: _readInt(json['totalWins'], fallback: 0),
      updatedAtUtc: updatedAt,
    );
  }

  /// Persisted schema version (`2`).
  final int schemaVersion;

  /// Current player credit balance.
  final int credits;

  /// Cumulative player XP earned across races, dailies, and achievements.
  final int totalXp;

  /// Owned cars, active selection, paint, wheels, and upgrades.
  final GarageState garage;

  /// Unlocked achievement timestamps.
  final AchievementTracker achievements;

  /// Accessibility, controls, catch-up, and audio bus settings.
  final AccessibilitySettings accessibility;

  /// Fastest recorded lap time per track key (seconds).
  final Map<String, double> bestLapTimesSec;

  /// Highest recorded drift score per track key.
  final Map<String, double> bestDriftScores;

  /// UTC `YYYY-MM-DD` keys of completed daily challenges.
  final Set<String> completedDailyDateKeys;

  /// Total completed races across modes.
  final int totalRacesCompleted;

  /// Total P1 race finishes.
  final int totalWins;

  /// UTC timestamp when this snapshot was last updated.
  final DateTime updatedAtUtc;

  /// Records [lapSec] for [trackKey] only if faster than the existing record.
  SaveSnapshot recordBestLap(String trackKey, double lapSec) {
    if (!lapSec.isFinite || lapSec <= 0.0) {
      return this;
    }
    final existing = bestLapTimesSec[trackKey];
    if (existing != null && existing <= lapSec) {
      return this;
    }
    final next = Map<String, double>.from(bestLapTimesSec);
    next[trackKey] = lapSec;
    return copyWith(bestLapTimesSec: next);
  }

  /// Records [driftScore] for [trackKey] only if higher than the existing record.
  SaveSnapshot recordBestDrift(String trackKey, double driftScore) {
    if (!driftScore.isFinite || driftScore <= 0.0) {
      return this;
    }
    final existing = bestDriftScores[trackKey];
    if (existing != null && existing >= driftScore) {
      return this;
    }
    final next = Map<String, double>.from(bestDriftScores);
    next[trackKey] = driftScore;
    return copyWith(bestDriftScores: next);
  }

  /// Marks UTC daily challenge [dateKey] as completed.
  SaveSnapshot markDailyCompleted(String dateKey) {
    if (dateKey.isEmpty || completedDailyDateKeys.contains(dateKey)) {
      return this;
    }
    final next = Set<String>.from(completedDailyDateKeys)..add(dateKey);
    return copyWith(completedDailyDateKeys: next);
  }

  /// Returns a copy with selectively updated fields.
  SaveSnapshot copyWith({
    int? schemaVersion,
    int? credits,
    int? totalXp,
    GarageState? garage,
    AchievementTracker? achievements,
    AccessibilitySettings? accessibility,
    Map<String, double>? bestLapTimesSec,
    Map<String, double>? bestDriftScores,
    Set<String>? completedDailyDateKeys,
    int? totalRacesCompleted,
    int? totalWins,
    DateTime? updatedAtUtc,
  }) {
    return SaveSnapshot(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      credits: credits ?? this.credits,
      totalXp: totalXp ?? this.totalXp,
      garage: garage ?? this.garage,
      achievements: achievements ?? this.achievements,
      accessibility: accessibility ?? this.accessibility,
      bestLapTimesSec: bestLapTimesSec ?? this.bestLapTimesSec,
      bestDriftScores: bestDriftScores ?? this.bestDriftScores,
      completedDailyDateKeys:
          completedDailyDateKeys ?? this.completedDailyDateKeys,
      totalRacesCompleted: totalRacesCompleted ?? this.totalRacesCompleted,
      totalWins: totalWins ?? this.totalWins,
      updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
    );
  }

  /// Serializes this snapshot to a versioned JSON-compatible map.
  Map<String, dynamic> toJson() {
    final sortedLapKeys = bestLapTimesSec.keys.toList()..sort();
    final sortedDriftKeys = bestDriftScores.keys.toList()..sort();
    final sortedDailies = completedDailyDateKeys.toList()..sort();
    return <String, dynamic>{
      'schemaVersion': schemaVersion,
      'credits': credits,
      'totalXp': totalXp,
      'garage': garage.toJson(),
      'achievements': achievements.toJson(),
      'accessibility': accessibility.toJson(),
      'bestLapTimesSec': <String, dynamic>{
        for (final key in sortedLapKeys) key: bestLapTimesSec[key],
      },
      'bestDriftScores': <String, dynamic>{
        for (final key in sortedDriftKeys) key: bestDriftScores[key],
      },
      'completedDailyDateKeys': sortedDailies,
      'totalRacesCompleted': totalRacesCompleted,
      'totalWins': totalWins,
      'updatedAtUtc': updatedAtUtc.toUtc().toIso8601String(),
    };
  }
}

/// Abstract persistence boundary ready for Drift or file-backed adapters.
abstract interface class SaveStore {
  /// Loads and migrates the latest persisted snapshot, or returns `null`.
  Future<SaveSnapshot?> load();

  /// Persists [snapshot] atomically.
  Future<void> save(SaveSnapshot snapshot);

  /// Deletes all stored player progression data.
  Future<void> clear();
}

/// Pure-Dart in-memory [SaveStore] that round-trips JSON encoding for tests
/// and desktop/headless development prior to wiring the Drift adapter.
final class InMemorySaveStore implements SaveStore {
  /// Creates an in-memory store with optional initial snapshot or raw JSON.
  InMemorySaveStore({SaveSnapshot? initialSnapshot, String? initialRawJson})
    : _rawJson =
          initialRawJson ??
          (initialSnapshot == null
              ? null
              : jsonEncode(initialSnapshot.toJson()));

  String? _rawJson;

  /// Latest raw JSON string stored internally (`null` when empty).
  String? get rawJson => _rawJson;

  @override
  Future<SaveSnapshot?> load() async {
    final encoded = _rawJson;
    if (encoded == null || encoded.isEmpty) {
      return null;
    }
    final decoded = jsonDecode(encoded);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Save payload root must be a JSON object.');
    }
    return SaveSnapshot.fromJson(decoded);
  }

  @override
  Future<void> save(SaveSnapshot snapshot) async {
    _rawJson = jsonEncode(snapshot.toJson());
  }

  @override
  Future<void> clear() async {
    _rawJson = null;
  }
}