/// Global compile-time configuration constants for APEX//VOID.
abstract final class GameConfig {
  /// Display name of the application.
  static const String appName = 'APEX//VOID';

  /// Active development milestone identifier.
  static const String milestone = 'M7-RC';

  /// Semantic application version matching pubspec metadata.
  static const String version = '0.9.0';

  /// Fixed simulation tick rate in hertz.
  static const int fixedStepHz = 120;

  /// Fixed simulation step duration in seconds.
  static const double fixedDt = 1.0 / 120.0;

  /// Maximum clamped frame delta in seconds to prevent spiral of death.
  static const double maxFrameDeltaSeconds = 0.1;

  /// Maximum fixed simulation sub-steps executed in a single rendered frame.
  static const int maxStepsPerFrame = 8;

  /// Target frame rate for the Medium and High quality profiles.
  static const int targetFpsMedium = 60;

  /// Floor frame rate target for the Low quality profile.
  static const int floorFpsLow = 30;
}