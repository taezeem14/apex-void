import '../vehicle/vehicle_spec.dart';

/// Maximum upgrade tier allowed per performance category.
const int maxUpgradeLevel = 5;

/// Visual wheel rim style presets available in the garage.
enum WheelStyle {
  /// Balanced OEM 5-twin-spoke alloy rim.
  stockSpoke('STOCK SPOKE'),

  /// Low-drag turbofan aero disc rim.
  aeroDish('AERO DISH'),

  /// Classic motorsport cross-mesh split rim.
  meshSplit('MESH SPLIT'),

  /// Deep-dish wide concave street rim.
  deepConcave('DEEP CONCAVE'),

  /// Ultra-light forged void-spec monoblock rim.
  voidForged('VOID FORGED');

  const WheelStyle(this.label);

  /// Uppercase human-readable label for garage UI.
  final String label;

  /// Resolves a [WheelStyle] by enum [name], defaulting to [stockSpoke].
  static WheelStyle fromName(String? name) {
    if (name == null) {
      return WheelStyle.stockSpoke;
    }
    for (final style in WheelStyle.values) {
      if (style.name == name) {
        return style;
      }
    }
    return WheelStyle.stockSpoke;
  }
}

/// Performance tuning categories upgradeable from level `0` to `5`.
enum UpgradeCategory {
  /// Naturally aspirated torque & redline output.
  engine('ENGINE'),

  /// Forced-induction boost & high-speed efficiency.
  turbo('TURBO'),

  /// Tyre compound grip & aero downforce stability.
  tyres('TYRES'),

  /// Caliper clamping force & chassis damping response.
  brakes('BRAKES'),

  /// Nitro thrust, tank capacity, & drift recharge rate.
  nitro('NITRO');

  const UpgradeCategory(this.label);

  /// Uppercase human-readable label for garage UI.
  final String label;

  /// Resolves an [UpgradeCategory] by enum [name], or returns `null`.
  static UpgradeCategory? tryFromName(String? name) {
    if (name == null) {
      return null;
    }
    for (final category in UpgradeCategory.values) {
      if (category.name == name) {
        return category;
      }
    }
    return null;
  }
}

/// Custom vehicle paint finish stored as `0xAARRGGBB` plus PBR parameters.
final class CarPaint {
  /// Creates a paint finish with clamped [metallic] in `[0.0, 1.0]`.
  const CarPaint({
    required this.colorHex,
    double metallic = 0.72,
    this.matte = false,
  }) : metallic = metallic < 0.0 ? 0.0 : (metallic > 1.0 ? 1.0 : metallic);

  /// Reconstructs a [CarPaint] from serialized JSON, falling back to defaults.
  factory CarPaint.fromJson(
    Map<String, dynamic> json, {
    required int fallbackColorHex,
  }) {
    final rawColor = json['colorHex'];
    final rawMetallic = json['metallic'];
    final rawMatte = json['matte'];
    return CarPaint(
      colorHex: rawColor is int ? rawColor : fallbackColorHex,
      metallic: rawMetallic is num ? rawMetallic.toDouble() : 0.72,
      matte: rawMatte is bool ? rawMatte : false,
    );
  }

  /// ARGB `0xAARRGGBB` base paint color integer.
  final int colorHex;

  /// Metallic reflectance factor in `[0.0, 1.0]`.
  final double metallic;

  /// Whether the clear-coat uses a satin/matte diffuse finish.
  final bool matte;

  /// Suggested PBR surface roughness derived from [matte] and [metallic].
  double get roughness =>
      matte ? 0.78 : (0.18 + (1.0 - metallic) * 0.14).clamp(0.16, 0.36);

  /// Default curated paint palette offered in the garage.
  static const List<CarPaint> presets = <CarPaint>[
    CarPaint(colorHex: 0xFF00E5FF, metallic: 0.78),
    CarPaint(colorHex: 0xFFFFD54F, metallic: 0.82),
    CarPaint(colorHex: 0xFFFF2E63, metallic: 0.74),
    CarPaint(colorHex: 0xFFB388FF, metallic: 0.80),
    CarPaint(colorHex: 0xFFFF6D00, metallic: 0.70),
    CarPaint(colorHex: 0xFF00E676),
    CarPaint(colorHex: 0xFF1A1E28, metallic: 0.35, matte: true),
    CarPaint(colorHex: 0xFFF5F7FA, metallic: 0.55),
  ];

  /// Returns a copy with selectively replaced fields.
  CarPaint copyWith({int? colorHex, double? metallic, bool? matte}) {
    return CarPaint(
      colorHex: colorHex ?? this.colorHex,
      metallic: metallic ?? this.metallic,
      matte: matte ?? this.matte,
    );
  }

  /// Serializes this paint finish to a JSON-compatible map.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'colorHex': colorHex,
    'metallic': metallic,
    'matte': matte,
  };

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is CarPaint &&
            other.colorHex == colorHex &&
            other.metallic == metallic &&
            other.matte == matte);
  }

  @override
  int get hashCode => Object.hash(colorHex, metallic, matte);
}

/// Immutable per-car performance upgrade tiers (`0..5` per category).
final class PerformanceUpgrades {
  /// Creates an upgrade loadout with all levels clamped to `[0, 5]`.
  const PerformanceUpgrades({
    int engine = 0,
    int turbo = 0,
    int tyres = 0,
    int brakes = 0,
    int nitro = 0,
  }) : engine = engine < 0
           ? 0
           : (engine > maxUpgradeLevel ? maxUpgradeLevel : engine),
       turbo = turbo < 0
           ? 0
           : (turbo > maxUpgradeLevel ? maxUpgradeLevel : turbo),
       tyres = tyres < 0
           ? 0
           : (tyres > maxUpgradeLevel ? maxUpgradeLevel : tyres),
       brakes = brakes < 0
           ? 0
           : (brakes > maxUpgradeLevel ? maxUpgradeLevel : brakes),
       nitro = nitro < 0
           ? 0
           : (nitro > maxUpgradeLevel ? maxUpgradeLevel : nitro);

  /// Reconstructs upgrades from a JSON-compatible map.
  factory PerformanceUpgrades.fromJson(Map<String, dynamic> json) {
    int readLevel(String key) {
      final raw = json[key];
      return raw is int ? raw : (raw is num ? raw.round() : 0);
    }

    return PerformanceUpgrades(
      engine: readLevel('engine'),
      turbo: readLevel('turbo'),
      tyres: readLevel('tyres'),
      brakes: readLevel('brakes'),
      nitro: readLevel('nitro'),
    );
  }

  /// Engine upgrade tier (`0..5`).
  final int engine;

  /// Turbo upgrade tier (`0..5`).
  final int turbo;

  /// Tyres upgrade tier (`0..5`).
  final int tyres;

  /// Brakes upgrade tier (`0..5`).
  final int brakes;

  /// Nitro upgrade tier (`0..5`).
  final int nitro;

  /// Sum of all installed upgrade levels (`0..25`).
  int get totalLevels => engine + turbo + tyres + brakes + nitro;

  /// Whether every upgrade category has reached [maxUpgradeLevel].
  bool get isFullyMaxed =>
      engine == maxUpgradeLevel &&
      turbo == maxUpgradeLevel &&
      tyres == maxUpgradeLevel &&
      brakes == maxUpgradeLevel &&
      nitro == maxUpgradeLevel;

  /// Returns the current tier for [category].
  int levelFor(UpgradeCategory category) {
    switch (category) {
      case UpgradeCategory.engine:
        return engine;
      case UpgradeCategory.turbo:
        return turbo;
      case UpgradeCategory.tyres:
        return tyres;
      case UpgradeCategory.brakes:
        return brakes;
      case UpgradeCategory.nitro:
        return nitro;
    }
  }

  /// Whether [category] is already at [maxUpgradeLevel].
  bool isMaxed(UpgradeCategory category) =>
      levelFor(category) >= maxUpgradeLevel;

  /// Returns a copy with [category] set to [level] (clamped `0..5`).
  PerformanceUpgrades withLevel(UpgradeCategory category, int level) {
    final clamped = level.clamp(0, maxUpgradeLevel);
    switch (category) {
      case UpgradeCategory.engine:
        return copyWith(engine: clamped);
      case UpgradeCategory.turbo:
        return copyWith(turbo: clamped);
      case UpgradeCategory.tyres:
        return copyWith(tyres: clamped);
      case UpgradeCategory.brakes:
        return copyWith(brakes: clamped);
      case UpgradeCategory.nitro:
        return copyWith(nitro: clamped);
    }
  }

  /// Returns a copy with [category] incremented by 1 up to [maxUpgradeLevel].
  PerformanceUpgrades upgraded(UpgradeCategory category) =>
      withLevel(category, levelFor(category) + 1);

  /// Deterministically computes an upgraded [VehicleSpec] from [base].
  ///
  /// All scaling factors are monotonic pure functions of the five tiers:
  /// - `engine`: +4.5% peak torque & +1.5% RPM ceiling per level.
  /// - `turbo`: +3.5% peak torque & -2.0% aerodynamic drag per level.
  /// - `tyres`: +4.0% dry tyre grip & +3.0% downforce per level.
  /// - `brakes`: +6.0% brake force & +2.0% spring/damper rate per level.
  /// - `nitro`: +6.0% boost thrust, +8.0% tank capacity, & +6.0% drift charge.
  VehicleSpec applyUpgrades(VehicleSpec base) {
    final torqueMult = 1.0 + 0.045 * engine + 0.035 * turbo;
    final rpmMult = 1.0 + 0.015 * engine;
    final dragMult = 1.0 - 0.02 * turbo;
    final gripMult = 1.0 + 0.04 * tyres;
    final downforceMult = 1.0 + 0.03 * tyres;
    final brakeMult = 1.0 + 0.06 * brakes;
    final suspensionMult = 1.0 + 0.02 * brakes;
    final nitroForceMult = 1.0 + 0.06 * nitro;
    final nitroCapMult = 1.0 + 0.08 * nitro;
    final nitroChargeMult = 1.0 + 0.06 * nitro;

    return VehicleSpec(
      id: base.id,
      name: base.name,
      tagline: base.tagline,
      price: base.price,
      massKg: base.massKg,
      wheelbase: base.wheelbase,
      trackWidth: base.trackWidth,
      cgHeight: base.cgHeight,
      wheelRadius: base.wheelRadius,
      suspensionRestLength: base.suspensionRestLength,
      suspensionStiffness: base.suspensionStiffness * suspensionMult,
      suspensionDamping: base.suspensionDamping * suspensionMult,
      frontWeightBias: base.frontWeightBias,
      maxSteerAngleRad: base.maxSteerAngleRad,
      peakTorqueNm: base.peakTorqueNm * torqueMult,
      maxRpm: base.maxRpm * rpmMult,
      idleRpm: base.idleRpm,
      redlineRpm: base.redlineRpm * rpmMult,
      gearRatios: List<double>.unmodifiable(base.gearRatios),
      reverseRatio: base.reverseRatio,
      finalDrive: base.finalDrive,
      dragCoefficient: base.dragCoefficient * dragMult,
      frontalArea: base.frontalArea,
      downforceCoeff: base.downforceCoeff * downforceMult,
      maxBrakeForce: base.maxBrakeForce * brakeMult,
      brakeBiasFront: base.brakeBiasFront,
      tyreGripMu: base.tyreGripMu * gripMult,
      nitroBoostForce: base.nitroBoostForce * nitroForceMult,
      nitroCapacity: base.nitroCapacity * nitroCapMult,
      nitroDrainPerSec: base.nitroDrainPerSec,
      nitroChargeDriftPerSec: base.nitroChargeDriftPerSec * nitroChargeMult,
      bodyLength: base.bodyLength,
      bodyWidth: base.bodyWidth,
      bodyHeight: base.bodyHeight,
      primaryHex: base.primaryHex,
    );
  }

  /// Returns a copy with selectively updated tiers.
  PerformanceUpgrades copyWith({
    int? engine,
    int? turbo,
    int? tyres,
    int? brakes,
    int? nitro,
  }) {
    return PerformanceUpgrades(
      engine: engine ?? this.engine,
      turbo: turbo ?? this.turbo,
      tyres: tyres ?? this.tyres,
      brakes: brakes ?? this.brakes,
      nitro: nitro ?? this.nitro,
    );
  }

  /// Serializes all five upgrade tiers to a JSON-compatible map.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'engine': engine,
    'turbo': turbo,
    'tyres': tyres,
    'brakes': brakes,
    'nitro': nitro,
  };

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is PerformanceUpgrades &&
            other.engine == engine &&
            other.turbo == turbo &&
            other.tyres == tyres &&
            other.brakes == brakes &&
            other.nitro == nitro);
  }

  @override
  int get hashCode => Object.hash(engine, turbo, tyres, brakes, nitro);
}

/// Visual and performance customization owned for a single vehicle.
final class CarCustomization {
  /// Creates a customization state guaranteeing [WheelStyle.stockSpoke] is owned.
  CarCustomization({
    required this.paint,
    this.wheelStyle = WheelStyle.stockSpoke,
    Set<WheelStyle>? ownedWheels,
    this.upgrades = const PerformanceUpgrades(),
  }) : ownedWheels = Set<WheelStyle>.unmodifiable(<WheelStyle>{
         WheelStyle.stockSpoke,
         ...?ownedWheels,
         wheelStyle,
       });

  /// Creates the factory-stock customization matching [spec].
  factory CarCustomization.stock(VehicleSpec spec) {
    return CarCustomization(paint: CarPaint(colorHex: spec.primaryHex));
  }

  /// Reconstructs customization from serialized JSON for [spec].
  factory CarCustomization.fromJson(
    Map<String, dynamic> json, {
    required VehicleSpec spec,
  }) {
    final rawPaint = json['paint'];
    final paint = rawPaint is Map<String, dynamic>
        ? CarPaint.fromJson(rawPaint, fallbackColorHex: spec.primaryHex)
        : CarPaint(colorHex: spec.primaryHex);

    final rawWheel = json['wheelStyle'];
    final wheelStyle = WheelStyle.fromName(
      rawWheel is String ? rawWheel : null,
    );

    final ownedWheels = <WheelStyle>{WheelStyle.stockSpoke, wheelStyle};
    final rawOwned = json['ownedWheels'];
    if (rawOwned is List<dynamic>) {
      for (final item in rawOwned) {
        if (item is String) {
          ownedWheels.add(WheelStyle.fromName(item));
        }
      }
    }

    final rawUpgrades = json['upgrades'];
    final upgrades = rawUpgrades is Map<String, dynamic>
        ? PerformanceUpgrades.fromJson(rawUpgrades)
        : const PerformanceUpgrades();

    return CarCustomization(
      paint: paint,
      wheelStyle: wheelStyle,
      ownedWheels: ownedWheels,
      upgrades: upgrades,
    );
  }

  /// Active paint finish.
  final CarPaint paint;

  /// Currently equipped wheel rim style.
  final WheelStyle wheelStyle;

  /// Unmodifiable set of wheel styles unlocked for this vehicle.
  final Set<WheelStyle> ownedWheels;

  /// Installed performance upgrade tiers.
  final PerformanceUpgrades upgrades;

  /// Applies both [upgrades] and custom [paint] color to [base].
  VehicleSpec applyTo(VehicleSpec base) {
    final upgraded = upgrades.applyUpgrades(base);
    if (paint.colorHex == upgraded.primaryHex) {
      return upgraded;
    }
    return VehicleSpec(
      id: upgraded.id,
      name: upgraded.name,
      tagline: upgraded.tagline,
      price: upgraded.price,
      massKg: upgraded.massKg,
      wheelbase: upgraded.wheelbase,
      trackWidth: upgraded.trackWidth,
      cgHeight: upgraded.cgHeight,
      wheelRadius: upgraded.wheelRadius,
      suspensionRestLength: upgraded.suspensionRestLength,
      suspensionStiffness: upgraded.suspensionStiffness,
      suspensionDamping: upgraded.suspensionDamping,
      frontWeightBias: upgraded.frontWeightBias,
      maxSteerAngleRad: upgraded.maxSteerAngleRad,
      peakTorqueNm: upgraded.peakTorqueNm,
      maxRpm: upgraded.maxRpm,
      idleRpm: upgraded.idleRpm,
      redlineRpm: upgraded.redlineRpm,
      gearRatios: upgraded.gearRatios,
      reverseRatio: upgraded.reverseRatio,
      finalDrive: upgraded.finalDrive,
      dragCoefficient: upgraded.dragCoefficient,
      frontalArea: upgraded.frontalArea,
      downforceCoeff: upgraded.downforceCoeff,
      maxBrakeForce: upgraded.maxBrakeForce,
      brakeBiasFront: upgraded.brakeBiasFront,
      tyreGripMu: upgraded.tyreGripMu,
      nitroBoostForce: upgraded.nitroBoostForce,
      nitroCapacity: upgraded.nitroCapacity,
      nitroDrainPerSec: upgraded.nitroDrainPerSec,
      nitroChargeDriftPerSec: upgraded.nitroChargeDriftPerSec,
      bodyLength: upgraded.bodyLength,
      bodyWidth: upgraded.bodyWidth,
      bodyHeight: upgraded.bodyHeight,
      primaryHex: paint.colorHex,
    );
  }

  /// Returns a copy with selectively replaced properties.
  CarCustomization copyWith({
    CarPaint? paint,
    WheelStyle? wheelStyle,
    Set<WheelStyle>? ownedWheels,
    PerformanceUpgrades? upgrades,
  }) {
    return CarCustomization(
      paint: paint ?? this.paint,
      wheelStyle: wheelStyle ?? this.wheelStyle,
      ownedWheels: ownedWheels ?? this.ownedWheels,
      upgrades: upgrades ?? this.upgrades,
    );
  }

  /// Serializes this customization to a JSON-compatible map.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'paint': paint.toJson(),
    'wheelStyle': wheelStyle.name,
    'ownedWheels': ownedWheels.map((w) => w.name).toList()..sort(),
    'upgrades': upgrades.toJson(),
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is! CarCustomization ||
        other.paint != paint ||
        other.wheelStyle != wheelStyle ||
        other.upgrades != upgrades ||
        other.ownedWheels.length != ownedWheels.length) {
      return false;
    }
    for (final wheel in ownedWheels) {
      if (!other.ownedWheels.contains(wheel)) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode {
    final sortedWheels = ownedWheels.map((w) => w.index).toList()..sort();
    return Object.hash(
      paint,
      wheelStyle,
      Object.hashAll(sortedWheels),
      upgrades,
    );
  }
}

/// Immutable garage ownership, active selection, and per-car customization state.
final class GarageState {
  /// Creates a garage state, always ensuring the starter car is owned.
  GarageState({
    Set<String>? ownedCarIds,
    String? selectedCarId,
    Map<String, CarCustomization>? customizations,
  }) : ownedCarIds = _sanitizeOwnedIds(ownedCarIds),
       selectedCarId = _sanitizeSelectedId(
         selectedCarId,
         _sanitizeOwnedIds(ownedCarIds),
       ),
       customizations = _sanitizeCustomizations(customizations);

  /// Creates the default starter garage owning only `VX-01 PHANTOM`.
  factory GarageState.initial() => GarageState();

  /// Reconstructs a [GarageState] from JSON, ignoring unknown vehicle IDs.
  factory GarageState.fromJson(Map<String, dynamic> json) {
    final owned = <String>{VehicleSpec.phantom.id};
    final rawOwned = json['ownedCarIds'];
    if (rawOwned is List<dynamic>) {
      for (final item in rawOwned) {
        if (item is String && specById(item) != null) {
          owned.add(item);
        }
      }
    }

    final rawSelected = json['selectedCarId'];
    final selected = rawSelected is String && owned.contains(rawSelected)
        ? rawSelected
        : VehicleSpec.phantom.id;

    final customMap = <String, CarCustomization>{};
    final rawCustom = json['customizations'];
    if (rawCustom is Map<String, dynamic>) {
      for (final entry in rawCustom.entries) {
        final spec = specById(entry.key);
        final value = entry.value;
        if (spec != null && value is Map<String, dynamic>) {
          customMap[entry.key] = CarCustomization.fromJson(value, spec: spec);
        }
      }
    }

    return GarageState(
      ownedCarIds: owned,
      selectedCarId: selected,
      customizations: customMap,
    );
  }

  /// Full 8-car roster backed directly by [VehicleSpec.roster].
  static List<VehicleSpec> get roster => VehicleSpec.roster;

  /// Looks up a base [VehicleSpec] by [id], or returns `null`.
  static VehicleSpec? specById(String id) {
    for (final spec in VehicleSpec.roster) {
      if (spec.id == id) {
        return spec;
      }
    }
    return null;
  }

  /// Unmodifiable set of owned vehicle IDs.
  final Set<String> ownedCarIds;

  /// Currently selected vehicle ID (guaranteed owned and valid).
  final String selectedCarId;

  /// Unmodifiable map of customizations keyed by vehicle ID.
  final Map<String, CarCustomization> customizations;

  /// Base [VehicleSpec] of the currently selected vehicle.
  VehicleSpec get selectedSpec =>
      specById(selectedCarId) ?? VehicleSpec.phantom;

  /// Active [VehicleSpec] with installed upgrades and custom paint applied.
  VehicleSpec get activeUpgradedSpec => upgradedSpecFor(selectedCarId);

  /// Total number of unlocked vehicles.
  int get ownedCarCount => ownedCarIds.length;

  /// Whether the player owns every vehicle in [VehicleSpec.roster].
  bool get ownsAllCars => ownedCarIds.length >= VehicleSpec.roster.length;

  /// Whether [carId] is currently owned.
  bool ownsCar(String carId) => ownedCarIds.contains(carId);

  /// Whether [style] is unlocked for [carId].
  bool ownsWheel(String carId, WheelStyle style) =>
      customizationFor(carId).ownedWheels.contains(style);

  /// Returns customization state for [carId] (stock default if uncustomized).
  CarCustomization customizationFor(String carId) {
    final existing = customizations[carId];
    if (existing != null) {
      return existing;
    }
    final spec = specById(carId) ?? VehicleSpec.phantom;
    return CarCustomization.stock(spec);
  }

  /// Returns [carId]'s [VehicleSpec] with its upgrades and paint applied.
  VehicleSpec upgradedSpecFor(String carId) {
    final spec = specById(carId) ?? VehicleSpec.phantom;
    final custom = customizations[carId];
    if (custom == null) {
      return spec;
    }
    return custom.applyTo(spec);
  }

  /// Returns a copy with [carId] unlocked (if it exists in [roster]).
  GarageState unlockCar(String carId) {
    if (specById(carId) == null || ownedCarIds.contains(carId)) {
      return this;
    }
    final nextOwned = Set<String>.from(ownedCarIds)..add(carId);
    final nextCustom = Map<String, CarCustomization>.from(customizations);
    nextCustom.putIfAbsent(
      carId,
      () => CarCustomization.stock(specById(carId)!),
    );
    return GarageState(
      ownedCarIds: nextOwned,
      selectedCarId: selectedCarId,
      customizations: nextCustom,
    );
  }

  /// Returns a copy with [carId] selected (requires ownership).
  GarageState selectCar(String carId) {
    if (!ownedCarIds.contains(carId) || carId == selectedCarId) {
      return this;
    }
    return GarageState(
      ownedCarIds: ownedCarIds,
      selectedCarId: carId,
      customizations: customizations,
    );
  }

  /// Returns a copy with updated [paint] for owned [carId].
  GarageState setPaint(String carId, CarPaint paint) {
    if (!ownedCarIds.contains(carId)) {
      return this;
    }
    final nextCustom = Map<String, CarCustomization>.from(customizations);
    nextCustom[carId] = customizationFor(carId).copyWith(paint: paint);
    return GarageState(
      ownedCarIds: ownedCarIds,
      selectedCarId: selectedCarId,
      customizations: nextCustom,
    );
  }

  /// Returns a copy with [style] unlocked (and optionally equipped) for [carId].
  GarageState unlockWheel(
    String carId,
    WheelStyle style, {
    bool equip = false,
  }) {
    if (!ownedCarIds.contains(carId)) {
      return this;
    }
    final current = customizationFor(carId);
    final nextOwnedWheels = Set<WheelStyle>.from(current.ownedWheels)
      ..add(style);
    final nextCustom = Map<String, CarCustomization>.from(customizations);
    nextCustom[carId] = current.copyWith(
      ownedWheels: nextOwnedWheels,
      wheelStyle: equip ? style : current.wheelStyle,
    );
    return GarageState(
      ownedCarIds: ownedCarIds,
      selectedCarId: selectedCarId,
      customizations: nextCustom,
    );
  }

  /// Returns a copy with owned [style] equipped on [carId].
  GarageState selectWheel(String carId, WheelStyle style) {
    if (!ownedCarIds.contains(carId)) {
      return this;
    }
    final current = customizationFor(carId);
    if (!current.ownedWheels.contains(style) || current.wheelStyle == style) {
      return this;
    }
    final nextCustom = Map<String, CarCustomization>.from(customizations);
    nextCustom[carId] = current.copyWith(wheelStyle: style);
    return GarageState(
      ownedCarIds: ownedCarIds,
      selectedCarId: selectedCarId,
      customizations: nextCustom,
    );
  }

  /// Returns a copy with [category] set to [level] on owned [carId].
  GarageState setUpgradeLevel(
    String carId,
    UpgradeCategory category,
    int level,
  ) {
    if (!ownedCarIds.contains(carId)) {
      return this;
    }
    final current = customizationFor(carId);
    final nextUpgrades = current.upgrades.withLevel(category, level);
    if (nextUpgrades == current.upgrades) {
      return this;
    }
    final nextCustom = Map<String, CarCustomization>.from(customizations);
    nextCustom[carId] = current.copyWith(upgrades: nextUpgrades);
    return GarageState(
      ownedCarIds: ownedCarIds,
      selectedCarId: selectedCarId,
      customizations: nextCustom,
    );
  }

  /// Serializes this garage state to a JSON-compatible map.
  Map<String, dynamic> toJson() {
    final sortedIds = ownedCarIds.toList()..sort();
    final customJson = <String, dynamic>{};
    final customKeys = customizations.keys.toList()..sort();
    for (final key in customKeys) {
      customJson[key] = customizations[key]!.toJson();
    }
    return <String, dynamic>{
      'ownedCarIds': sortedIds,
      'selectedCarId': selectedCarId,
      'customizations': customJson,
    };
  }

  static Set<String> _sanitizeOwnedIds(Set<String>? raw) {
    final owned = <String>{VehicleSpec.phantom.id};
    if (raw != null) {
      for (final id in raw) {
        if (specById(id) != null) {
          owned.add(id);
        }
      }
    }
    return Set<String>.unmodifiable(owned);
  }

  static String _sanitizeSelectedId(String? selected, Set<String> owned) {
    if (selected != null && owned.contains(selected)) {
      return selected;
    }
    return VehicleSpec.phantom.id;
  }

  static Map<String, CarCustomization> _sanitizeCustomizations(
    Map<String, CarCustomization>? raw,
  ) {
    final result = <String, CarCustomization>{
      VehicleSpec.phantom.id: CarCustomization.stock(VehicleSpec.phantom),
    };
    if (raw != null) {
      for (final entry in raw.entries) {
        if (specById(entry.key) != null) {
          result[entry.key] = entry.value;
        }
      }
    }
    return Map<String, CarCustomization>.unmodifiable(result);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is! GarageState ||
        other.selectedCarId != selectedCarId ||
        other.ownedCarIds.length != ownedCarIds.length ||
        other.customizations.length != customizations.length) {
      return false;
    }
    for (final id in ownedCarIds) {
      if (!other.ownedCarIds.contains(id)) {
        return false;
      }
    }
    for (final entry in customizations.entries) {
      if (other.customizations[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode {
    final sortedIds = ownedCarIds.toList()..sort();
    final customEntries = customizations.keys.toList()..sort();
    return Object.hash(
      selectedCarId,
      Object.hashAll(sortedIds),
      Object.hashAll(
        customEntries.map((k) => Object.hash(k, customizations[k])),
      ),
    );
  }
}