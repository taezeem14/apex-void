# APEX//VOID Technical Limits

This document tracks known platform, tooling, and architectural constraints
without hiding trade-offs.

## Rendering & GPU Backend

- **Impeller Vulkan required for 3D gameplay**: `flutter_scene: 0.25.1` runs on
  Flutter GPU over Impeller Vulkan. Android devices without Vulkan support are
  directed to an explicit unsupported-device screen instead of attempting a
  broken fallback render path.
- **Vulkan marked `required="false"` in `AndroidManifest.xml`**: The manifest
  intentionally declares `android.hardware.vulkan.level` / Vulkan support as
  optional (`android:required="false"`) so unsupported devices can install the
  application and view the clear fallback UI explaining the hardware requirement,
  rather than hitting an opaque store incompatibility or runtime crash.
- **No Flutter GPU compute on GLES**: Compute shader passes are disabled on
  OpenGL ES backends. Any runtime simulation, culling, or particle logic that
  must remain portable executes on CPU within the `120 Hz` loop budget.
- **Experimental planar reflections (M4)**: Planar reflection support is deferred
  to M4 as an experimental feature subject to mobile bandwidth and frame-time
  budgets. It may remain disabled on `low`/`medium` tiers or be cut if it
  prevents steady `60 FPS` on target hardware.
- **Shadow toggle trade-off**: The `low` quality profile pauses shadow cascades
  via `shadowStrength = 0.0` rather than recompiling stripped shader variants.
  This guarantees hitch-free runtime tier switches while retaining minor GPU
  pipeline setup overhead.

## Platform & Device Scope

- **Android `arm64` landscape only (`minSdk 28` / Android 9+)**: Initial builds
  target 64-bit ARM Android 9+ devices locked to landscape orientation.
  Devices on API 28 (Android 9) or without Vulkan run Impeller's OpenGL ES
  path where supported; if Flutter GPU fails to start at runtime, the app
  shows `UnsupportedDeviceScreen` instead of failing to parse/install.
  Portrait layouts and 32-bit `armeabi-v7a` binaries are out of scope.
- **Unverified hardware performance on M0**: Frame-rate targets (`60 FPS`
  Medium/High, `30 FPS` Low) must be validated on physical arm64 Vulkan devices
  as milestones progress; emulator timing is not representative.

## Development Environment & Build Limits

- **No local APK builds on primary dev machine**: The local development machine
  (Intel Pentium, 6 GB RAM) cannot reliably run full local Android Gradle/APK
  builds. Android binary compilation and packaging are delegated to CI rather
  than run locally.
- **Persistence deferred to M6**: Local structured storage (`drift`) is not
  included in M0–M5. Quality preferences and run data remain in memory until M6.

## Feature Scope Limits (M0)

- **No networking or backend**: Online multiplayer, cloud leaderboards, and
  user-shared track editing are documented as v2 interface designs in
  `docs/ARCHITECTURE.md` only.
- **Procedural placeholder world**: M0 contains no final authored tracks,
  vehicles, audio, or licensed textures (see `docs/ASSETS.md`).
