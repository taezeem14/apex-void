/// Rendering pipeline selected by the player for race sessions.
enum RaceRenderMode {
  /// Default universal chase-cam perspective 3D renderer powered by pure
  /// Flutter Canvas (zero Impeller/Vulkan dependency; runs at 60 FPS on
  /// Android 9 and older GPUs while driving the exact same 120 Hz physics).
  arcade3d,

  /// GLES-safe `flutter_scene` 3D pipeline (skips bloom, SSR, god rays, fog,
  /// 3D LUT, and procedural pixel uploads; requires Impeller / Android 10+).
  autoSafe3d,

  /// Full `flutter_scene` 3D PBR pipeline including normal/ORM textures, fog,
  /// bloom, 3D color-grading LUT, SSR, and god rays (Vulkan devices).
  full3d,

  /// Pure Flutter Canvas 2D top-down follow-camera view.
  arcade2d,
}

/// Global compile-time configuration constants for APEX//VOID.
abstract final class GameConfig {
  /// Display name of the application.
  static const String appName = 'APEX//VOID';

  /// Active development milestone identifier.
  static const String milestone = 'M9';

  /// Semantic application version matching pubspec metadata.
  static const String version = '0.11.0';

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
