/// Immutable tuning specification for a playable vehicle.
///
/// All units are SI (kg, meters, radians, Nm, N, seconds) except [maxRpm],
/// [idleRpm], [redlineRpm], and [primaryHex] (ARGB `0xAARRGGBB` integer).
final class VehicleSpec {
  /// Creates an immutable vehicle specification.
  const VehicleSpec({
    required this.id,
    required this.name,
    required this.tagline,
    required this.price,
    required this.massKg,
    required this.wheelbase,
    required this.trackWidth,
    required this.cgHeight,
    required this.wheelRadius,
    required this.suspensionRestLength,
    required this.suspensionStiffness,
    required this.suspensionDamping,
    required this.frontWeightBias,
    required this.maxSteerAngleRad,
    required this.peakTorqueNm,
    required this.maxRpm,
    required this.idleRpm,
    required this.redlineRpm,
    required this.gearRatios,
    required this.reverseRatio,
    required this.finalDrive,
    required this.dragCoefficient,
    required this.frontalArea,
    required this.downforceCoeff,
    required this.maxBrakeForce,
    required this.brakeBiasFront,
    required this.tyreGripMu,
    required this.nitroBoostForce,
    required this.nitroCapacity,
    required this.nitroDrainPerSec,
    required this.nitroChargeDriftPerSec,
    required this.bodyLength,
    required this.bodyWidth,
    required this.bodyHeight,
    required this.primaryHex,
  });

  /// Unique stable identifier for save data and garage selection.
  final String id;

  /// Display name rendered in garage and HUD.
  final String name;

  /// Short character tagline for garage cards.
  final String tagline;

  /// In-game credit price (`0` for starter vehicle).
  final int price;

  /// Curb mass in kilograms.
  final double massKg;

  /// Distance between front and rear axles in meters.
  final double wheelbase;

  /// Distance between left and right wheel centers in meters.
  final double trackWidth;

  /// Resting center-of-gravity height above the ground in meters.
  final double cgHeight;

  /// Outer tyre radius in meters.
  final double wheelRadius;

  /// Uncompressed suspension travel length in meters.
  final double suspensionRestLength;

  /// Per-wheel suspension spring rate in N/m.
  final double suspensionStiffness;

  /// Per-wheel suspension damper rate in N·s/m.
  final double suspensionDamping;

  /// Fraction of static mass carried by the front axle (`0.0..1.0`).
  final double frontWeightBias;

  /// Maximum front-wheel steering lock in radians.
  final double maxSteerAngleRad;

  /// Peak engine torque in newton-meters.
  final double peakTorqueNm;

  /// Hard engine speed ceiling in RPM.
  final double maxRpm;

  /// Idle engine speed in RPM.
  final double idleRpm;

  /// Shift/redline threshold in RPM.
  final double redlineRpm;

  /// Forward gear ratios from 1st to top gear.
  final List<double> gearRatios;

  /// Reverse gear ratio magnitude (positive).
  final double reverseRatio;

  /// Differential final-drive multiplier.
  final double finalDrive;

  /// Aerodynamic drag coefficient (`Cd`).
  final double dragCoefficient;

  /// Frontal cross-sectional area in m².
  final double frontalArea;

  /// Aerodynamic downforce coefficient (`Cl * A` effective term).
  final double downforceCoeff;

  /// Total peak brake force in newtons across all four wheels.
  final double maxBrakeForce;

  /// Fraction of braking force allocated to the front axle (`0.0..1.0`).
  final double brakeBiasFront;

  /// Baseline dry-asphalt tyre friction coefficient.
  final double tyreGripMu;

  /// Additional forward thrust in newtons while nitro is active.
  final double nitroBoostForce;

  /// Total nitro tank capacity in arbitrary fuel units.
  final double nitroCapacity;

  /// Nitro fuel units consumed per second while boosting.
  final double nitroDrainPerSec;

  /// Nitro fuel units recovered per second while drifting.
  final double nitroChargeDriftPerSec;

  /// Overall visual body length in meters.
  final double bodyLength;

  /// Overall visual body width in meters.
  final double bodyWidth;

  /// Overall visual body height in meters.
  final double bodyHeight;

  /// Primary livery color as an `0xAARRGGBB` integer.
  final int primaryHex;

  /// Default M1 hero car: balanced arcade-sim GT.
  static const VehicleSpec phantom = VehicleSpec(
    id: 'vx01_phantom',
    name: 'VX-01 PHANTOM',
    tagline: 'Razor-sharp balanced GT built to dance on the apex.',
    price: 0,
    massKg: 1380.0,
    wheelbase: 2.72,
    trackWidth: 1.66,
    cgHeight: 0.48,
    wheelRadius: 0.34,
    suspensionRestLength: 0.42,
    suspensionStiffness: 38000.0,
    suspensionDamping: 4900.0,
    frontWeightBias: 0.48,
    maxSteerAngleRad: 0.56,
    peakTorqueNm: 520.0,
    maxRpm: 8600.0,
    idleRpm: 1100.0,
    redlineRpm: 8000.0,
    gearRatios: <double>[3.25, 2.18, 1.56, 1.20, 0.96, 0.78],
    reverseRatio: 3.10,
    finalDrive: 3.70,
    dragCoefficient: 0.30,
    frontalArea: 2.05,
    downforceCoeff: 0.58,
    maxBrakeForce: 18500.0,
    brakeBiasFront: 0.62,
    tyreGripMu: 1.18,
    nitroBoostForce: 6800.0,
    nitroCapacity: 100.0,
    nitroDrainPerSec: 26.0,
    nitroChargeDriftPerSec: 18.0,
    bodyLength: 4.52,
    bodyWidth: 1.94,
    bodyHeight: 1.22,
    primaryHex: 0xFF00E5FF,
  );

  /// Lightweight agile canyon coupe.
  static const VehicleSpec vectra = VehicleSpec(
    id: 'kr04_vectra',
    name: 'KR-04 VECTRA',
    tagline: 'Featherweight turn-in and tireless high-rev momentum.',
    price: 25000,
    massKg: 1190.0,
    wheelbase: 2.58,
    trackWidth: 1.62,
    cgHeight: 0.46,
    wheelRadius: 0.33,
    suspensionRestLength: 0.40,
    suspensionStiffness: 35000.0,
    suspensionDamping: 4600.0,
    frontWeightBias: 0.47,
    maxSteerAngleRad: 0.60,
    peakTorqueNm: 455.0,
    maxRpm: 9200.0,
    idleRpm: 1200.0,
    redlineRpm: 8600.0,
    gearRatios: <double>[3.38, 2.26, 1.62, 1.24, 0.99, 0.81],
    reverseRatio: 3.20,
    finalDrive: 3.90,
    dragCoefficient: 0.29,
    frontalArea: 1.96,
    downforceCoeff: 0.52,
    maxBrakeForce: 17000.0,
    brakeBiasFront: 0.60,
    tyreGripMu: 1.20,
    nitroBoostForce: 6200.0,
    nitroCapacity: 100.0,
    nitroDrainPerSec: 24.0,
    nitroChargeDriftPerSec: 20.0,
    bodyLength: 4.32,
    bodyWidth: 1.88,
    bodyHeight: 1.24,
    primaryHex: 0xFFFFD54F,
  );

  /// Rear-biased drift-tuned street weapon.
  static const VehicleSpec eclipse = VehicleSpec(
    id: 'nz09_eclipse',
    name: 'NZ-09 ECLIPSE',
    tagline: 'Wide steering lock and instant angle for endless slides.',
    price: 42000,
    massKg: 1310.0,
    wheelbase: 2.66,
    trackWidth: 1.72,
    cgHeight: 0.47,
    wheelRadius: 0.34,
    suspensionRestLength: 0.42,
    suspensionStiffness: 36500.0,
    suspensionDamping: 4700.0,
    frontWeightBias: 0.51,
    maxSteerAngleRad: 0.68,
    peakTorqueNm: 590.0,
    maxRpm: 8400.0,
    idleRpm: 1050.0,
    redlineRpm: 7800.0,
    gearRatios: <double>[3.18, 2.12, 1.52, 1.18, 0.94, 0.77],
    reverseRatio: 3.05,
    finalDrive: 3.85,
    dragCoefficient: 0.32,
    frontalArea: 2.08,
    downforceCoeff: 0.46,
    maxBrakeForce: 18000.0,
    brakeBiasFront: 0.58,
    tyreGripMu: 1.12,
    nitroBoostForce: 7200.0,
    nitroCapacity: 110.0,
    nitroDrainPerSec: 25.0,
    nitroChargeDriftPerSec: 26.0,
    bodyLength: 4.48,
    bodyWidth: 1.98,
    bodyHeight: 1.25,
    primaryHex: 0xFFFF2E63,
  );

  /// High-downforce track aero specialist.
  static const VehicleSpec valkyrie = VehicleSpec(
    id: 'st12_valkyrie',
    name: 'ST-12 VALKYRIE',
    tagline: 'Clamps to tarmac through flat-out sweepers.',
    price: 68000,
    massKg: 1280.0,
    wheelbase: 2.74,
    trackWidth: 1.74,
    cgHeight: 0.43,
    wheelRadius: 0.34,
    suspensionRestLength: 0.38,
    suspensionStiffness: 46000.0,
    suspensionDamping: 5600.0,
    frontWeightBias: 0.45,
    maxSteerAngleRad: 0.54,
    peakTorqueNm: 615.0,
    maxRpm: 9400.0,
    idleRpm: 1250.0,
    redlineRpm: 8800.0,
    gearRatios: <double>[3.30, 2.22, 1.58, 1.22, 0.97, 0.79],
    reverseRatio: 3.15,
    finalDrive: 3.65,
    dragCoefficient: 0.31,
    frontalArea: 2.00,
    downforceCoeff: 0.96,
    maxBrakeForce: 21500.0,
    brakeBiasFront: 0.64,
    tyreGripMu: 1.28,
    nitroBoostForce: 7400.0,
    nitroCapacity: 100.0,
    nitroDrainPerSec: 27.0,
    nitroChargeDriftPerSec: 17.0,
    bodyLength: 4.62,
    bodyWidth: 2.02,
    bodyHeight: 1.14,
    primaryHex: 0xFFB388FF,
  );

  /// Heavy-torque twin-charge interceptor.
  static const VehicleSpec tempest = VehicleSpec(
    id: 'om07_tempest',
    name: 'OM-07 TEMPEST',
    tagline: 'Brutal straight-line shove with thunderous mid-range.',
    price: 95000,
    massKg: 1520.0,
    wheelbase: 2.82,
    trackWidth: 1.76,
    cgHeight: 0.50,
    wheelRadius: 0.36,
    suspensionRestLength: 0.44,
    suspensionStiffness: 42000.0,
    suspensionDamping: 5400.0,
    frontWeightBias: 0.52,
    maxSteerAngleRad: 0.53,
    peakTorqueNm: 760.0,
    maxRpm: 7600.0,
    idleRpm: 950.0,
    redlineRpm: 7100.0,
    gearRatios: <double>[2.95, 1.98, 1.44, 1.10, 0.88, 0.71],
    reverseRatio: 2.90,
    finalDrive: 3.45,
    dragCoefficient: 0.33,
    frontalArea: 2.18,
    downforceCoeff: 0.50,
    maxBrakeForce: 20500.0,
    brakeBiasFront: 0.63,
    tyreGripMu: 1.16,
    nitroBoostForce: 9200.0,
    nitroCapacity: 120.0,
    nitroDrainPerSec: 30.0,
    nitroChargeDriftPerSec: 22.0,
    bodyLength: 4.74,
    bodyWidth: 2.04,
    bodyHeight: 1.28,
    primaryHex: 0xFFFF6D00,
  );

  /// All-weather AWD apex predator.
  static const VehicleSpec kraken = VehicleSpec(
    id: 'hx03_kraken',
    name: 'HX-03 KRAKEN',
    tagline: 'Relentless corner-exit traction on dry or soaked asphalt.',
    price: 135000,
    massKg: 1440.0,
    wheelbase: 2.70,
    trackWidth: 1.75,
    cgHeight: 0.45,
    wheelRadius: 0.35,
    suspensionRestLength: 0.41,
    suspensionStiffness: 43000.0,
    suspensionDamping: 5500.0,
    frontWeightBias: 0.49,
    maxSteerAngleRad: 0.57,
    peakTorqueNm: 720.0,
    maxRpm: 8800.0,
    idleRpm: 1150.0,
    redlineRpm: 8200.0,
    gearRatios: <double>[3.40, 2.24, 1.60, 1.21, 0.95, 0.76],
    reverseRatio: 3.15,
    finalDrive: 3.60,
    dragCoefficient: 0.29,
    frontalArea: 2.06,
    downforceCoeff: 0.80,
    maxBrakeForce: 22000.0,
    brakeBiasFront: 0.61,
    tyreGripMu: 1.32,
    nitroBoostForce: 8400.0,
    nitroCapacity: 115.0,
    nitroDrainPerSec: 28.0,
    nitroChargeDriftPerSec: 19.0,
    bodyLength: 4.58,
    bodyWidth: 2.02,
    bodyHeight: 1.20,
    primaryHex: 0xFF00E676,
  );

  /// Low-drag carbon hypercar.
  static const VehicleSpec hyperion = VehicleSpec(
    id: 'ar11_hyperion',
    name: 'AR-11 HYPERION',
    tagline: 'Sculpted carbon aero engineered past 380 km/h.',
    price: 210000,
    massKg: 1290.0,
    wheelbase: 2.76,
    trackWidth: 1.80,
    cgHeight: 0.41,
    wheelRadius: 0.35,
    suspensionRestLength: 0.38,
    suspensionStiffness: 49000.0,
    suspensionDamping: 5900.0,
    frontWeightBias: 0.43,
    maxSteerAngleRad: 0.52,
    peakTorqueNm: 820.0,
    maxRpm: 9600.0,
    idleRpm: 1300.0,
    redlineRpm: 9000.0,
    gearRatios: <double>[3.22, 2.18, 1.54, 1.18, 0.92, 0.74, 0.62],
    reverseRatio: 3.10,
    finalDrive: 3.55,
    dragCoefficient: 0.26,
    frontalArea: 1.92,
    downforceCoeff: 1.05,
    maxBrakeForce: 24000.0,
    brakeBiasFront: 0.64,
    tyreGripMu: 1.34,
    nitroBoostForce: 9600.0,
    nitroCapacity: 120.0,
    nitroDrainPerSec: 29.0,
    nitroChargeDriftPerSec: 20.0,
    bodyLength: 4.66,
    bodyWidth: 2.08,
    bodyHeight: 1.11,
    primaryHex: 0xFFFFEA00,
  );

  /// Experimental apex prototype.
  static const VehicleSpec voidrunner = VehicleSpec(
    id: 'zd99_voidrunner',
    name: 'ZD-99 VOIDRUNNER',
    tagline: 'Classified void-spec prototype that bends every limit.',
    price: 350000,
    massKg: 1180.0,
    wheelbase: 2.80,
    trackWidth: 1.84,
    cgHeight: 0.39,
    wheelRadius: 0.35,
    suspensionRestLength: 0.38,
    suspensionStiffness: 52000.0,
    suspensionDamping: 6200.0,
    frontWeightBias: 0.44,
    maxSteerAngleRad: 0.55,
    peakTorqueNm: 910.0,
    maxRpm: 10200.0,
    idleRpm: 1400.0,
    redlineRpm: 9600.0,
    gearRatios: <double>[3.28, 2.22, 1.58, 1.19, 0.93, 0.75, 0.60],
    reverseRatio: 3.15,
    finalDrive: 3.50,
    dragCoefficient: 0.24,
    frontalArea: 1.88,
    downforceCoeff: 1.25,
    maxBrakeForce: 26000.0,
    brakeBiasFront: 0.63,
    tyreGripMu: 1.40,
    nitroBoostForce: 11200.0,
    nitroCapacity: 140.0,
    nitroDrainPerSec: 30.0,
    nitroChargeDriftPerSec: 24.0,
    bodyLength: 4.72,
    bodyWidth: 2.12,
    bodyHeight: 1.08,
    primaryHex: 0xFFF5F7FA,
  );

  /// Full 8-car original APEX//VOID roster for M6 Garage progression.
  static const List<VehicleSpec> roster = <VehicleSpec>[
    phantom,
    vectra,
    eclipse,
    valkyrie,
    tempest,
    kraken,
    hyperion,
    voidrunner,
  ];
}
