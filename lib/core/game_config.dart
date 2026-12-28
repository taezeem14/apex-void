/// Rendering pipeline selected by the player for race sessions.
enum RaceRenderMode {
  /// Default GLES-safe 3D pipeline (disables bloom, SSR, god rays, fog, 3D LUT,
  /// and procedural pixel uploads to prevent Android 9 white screens).
  autoSafe3d,

  /// Full 3D PBR pipeline including procedural normal/ORM textures, fog, bloom,
  /// 3D color-grading LUT, SSR, and god rays (recommended for Vulkan devices).
  full3d,

  /// Pure Flutter Canvas 2D neon-arcade fallback powered by the same 120 Hz
  /// physics, AI field, spline track, and rules engine.
  arcade2d,
}

/// Global compile-time configuration constants for APEX//VOID.
abstract final class GameConfig {
  /// Display name of the application.
  static const String appName = 'APEX//VOID';

  /// Active development milestone identifier.
  static const String milestone = 'M8';

  /// Semantic application version matching pubspec metadata.
  static const String version = '0.10.0';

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
