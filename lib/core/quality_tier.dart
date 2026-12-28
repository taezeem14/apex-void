import 'game_config.dart';

/// User-facing rendering quality preference.
enum QualityPreference {
  /// Automatically resolves to a safe runtime tier based on device hints.
  auto,

  /// Minimal GPU load targeting [GameConfig.floorFpsLow].
  low,

  /// Balanced visual fidelity and performance targeting 60 FPS.
  medium,

  /// Maximum fidelity with full shadow cascades and post-processing.
  high,
}

/// Concrete runtime quality tier after resolving [QualityPreference.auto].
enum ResolvedQuality {
  /// Low fidelity tier.
  low,

  /// Medium fidelity tier.
  medium,

  /// High fidelity tier.
  high,
}

/// Immutable rendering parameter bundle for a [ResolvedQuality] tier.
final class QualityProfile {
  /// Creates an immutable quality profile.
  const QualityProfile({
    required this.tier,
    required this.label,
    required this.renderScale,
    required this.shadowStrength,
    required this.shadowMapResolution,
    required this.shadowCascadeCount,
    required this.ssrEnabled,
    required this.godRaysEnabled,
    required this.bloomEnabled,
    required this.targetFps,
  });

  /// Preset configuration for [ResolvedQuality.low].
  ///
  /// Uses [shadowStrength] `0.0` to pause shadow cascades cleanly without
  /// triggering shader recompilation.
  static const QualityProfile low = QualityProfile(
    tier: ResolvedQuality.low,
    label: 'Low',
    renderScale: 0.70,
    shadowStrength: 0.0,
    shadowMapResolution: 512,
    shadowCascadeCount: 1,
    ssrEnabled: false,
    godRaysEnabled: false,
    bloomEnabled: false,
    targetFps: GameConfig.floorFpsLow,
  );

  /// Preset configuration for [ResolvedQuality.medium].
  static const QualityProfile medium = QualityProfile(
    tier: ResolvedQuality.medium,
    label: 'Medium',
    renderScale: 0.85,
    shadowStrength: 1.0,
    shadowMapResolution: 1024,
    shadowCascadeCount: 2,
    ssrEnabled: false,
    godRaysEnabled: false,
    bloomEnabled: true,
    targetFps: GameConfig.targetFpsMedium,
  );

  /// Preset configuration for [ResolvedQuality.high].
  static const QualityProfile high = QualityProfile(
    tier: ResolvedQuality.high,
    label: 'High',
    renderScale: 1.0,
    shadowStrength: 1.0,
    shadowMapResolution: 2048,
    shadowCascadeCount: 4,
    ssrEnabled: true,
    godRaysEnabled: true,
    bloomEnabled: true,
    targetFps: GameConfig.targetFpsMedium,
  );

  /// Concrete tier represented by this profile.
  final ResolvedQuality tier;

  /// Human-readable label suitable for HUD and settings displays.
  final String label;

  /// Internal render target resolution scale relative to logical surface size.
  final double renderScale;

  /// Directional shadow contribution weight (`0.0` pauses cascades cleanly).
  final double shadowStrength;

  /// Shadow map texture dimension in pixels.
  final int shadowMapResolution;

  /// Number of shadow cascade splits.
  final int shadowCascadeCount;

  /// Whether screen-space reflections are enabled.
  final bool ssrEnabled;

  /// Whether volumetric god-ray post-processing is enabled.
  final bool godRaysEnabled;

  /// Whether bloom post-processing is enabled.
  final bool bloomEnabled;

  /// Target frame rate for pacing and thermal governors.
  final int targetFps;
}

/// Resolves a [QualityPreference] into a concrete [ResolvedQuality] tier.
///
/// When [pref] is [QualityPreference.auto], selects [ResolvedQuality.low] if
/// [preferLow] is `true`, otherwise [ResolvedQuality.medium].
ResolvedQuality resolveQualityTier(
  QualityPreference pref, {
  bool preferLow = false,
}) {
  return switch (pref) {
    QualityPreference.auto =>
      preferLow ? ResolvedQuality.low : ResolvedQuality.medium,
    QualityPreference.low => ResolvedQuality.low,
    QualityPreference.medium => ResolvedQuality.medium,
    QualityPreference.high => ResolvedQuality.high,
  };
}

/// Returns the immutable [QualityProfile] for [pref].
QualityProfile profileForQuality(
  QualityPreference pref, {
  bool preferLow = false,
}) {
  return switch (resolveQualityTier(pref, preferLow: preferLow)) {
    ResolvedQuality.low => QualityProfile.low,
    ResolvedQuality.medium => QualityProfile.medium,
    ResolvedQuality.high => QualityProfile.high,
  };
}
