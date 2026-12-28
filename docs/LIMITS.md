# APEX//VOID Technical Limits

This document tracks known platform, tooling, and architectural constraints
honestly without hiding trade-offs or faking unsupported features.

## Rendering & GPU Backend

- **Impeller Vulkan / OpenGL ES**: `flutter_scene: 0.25.1` runs on Flutter GPU
  over Impeller. Vulkan is declared `android:required="false"` in
  `AndroidManifest.xml` so Android 9+ devices (`minSdk 28`) can install the APK
  and fall back to GLES or show `UnsupportedDeviceScreen` cleanly if Flutter GPU
  fails to initialize.
- **No Flutter GPU compute on GLES**: Compute shader passes are disabled on
  OpenGL ES backends. All simulation, chunk visibility, AI, and rain streak
  updates run on CPU with zero per-frame allocations.
- **Experimental planar road reflections disabled on mobile**:
  `RaceScene.experimentalPlanarReflection` defaults to `false` and
  `planarReflectionActive` returns `false`. Rendering a full extra mirror pass
  conflicts with single-attachment GLES and exceeds mobile bandwidth budgets.
  Screen-space reflections (`Scene.screenSpaceReflections` on High / rain Medium)
  and `EnvironmentMap.studio()` remain the stable fallback.
- **Shadow toggle trade-off**: The `low` quality profile sets
  `shadowStrength = 0.0` rather than toggling `DirectionalLight.castsShadow` so
  runtime quality switches never stall to recompile shaders.

## Audio Playback & Local Persistence Adapters

- **Pure-Dart procedural audio synth backend**: `lib/audio/pcm_synth.dart`
  generates valid 44-byte RIFF/WAVE mono PCM16 buffers for every sound effect,
  4-layer engine drones, tyre squeal, wind rush, crowd ambience, and adaptive
  synthwave loops, and `lib/audio/audio_mixer.dart` mixes all gains and pitches
  live at zero allocation. **Real-time Android audio output plugin playback**
  (`AudioTrack` / `miniaudio` / `flutter_soloud`) is not yet bundled in
  `pubspec.yaml` to avoid unverified native plugin/Gradle conflicts on Flutter
  `3.47.6`.
- **Persistence storage adapter**: `lib/meta/save_store.dart` defines the
  versioned `SaveSnapshot` (v2 schema with tested v1→v2 migration),
  `abstract interface class SaveStore`, and JSON-round-tripping
  `InMemorySaveStore`. A native SQLite/Drift adapter (`drift_flutter`) is ready
  to plug into `SaveStore` once verified on a physical device build; progress
  currently persists across screens in memory during a session.

## Platform & Device Scope

- **Android `arm64-v8a` landscape only (`minSdk 28` / Android 9+)**: 32-bit
  `armeabi-v7a` and portrait layouts are out of scope.
- **Signing**: Milestone pre-releases (`v*-m*`) use debug-fallback signing in
  CI because the four Android release signing GitHub Secrets are not yet
  configured. Stable `v1.0.0` tags in `.github/workflows/release.yml` strictly
  require all four secrets.
- **Physical device profiling pending**: Target frame rates (`60 FPS` Med/High,
  `30 FPS` Low), touch feel, thermal throttling, and audio latency must be
  verified on real Android 9+ arm64 hardware.

## Feature Scope Limits

- **Offline single-player only**: Zero networking, cloud leaderboards, ads, or
  in-app purchases.
- **Pure-Dart tilt/gamepad inputs**: `ControlScheme` settings and sensitivity
  / deadzone values are persisted and wired for steering sensitivity; hardware
  keyboard and multi-touch controls are active in `RaceScreen`. Physical
  accelerometer/gyroscope plugin integration is deferred until native plugin
  verification.
