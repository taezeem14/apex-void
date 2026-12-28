# APEX//VOID — QA Performance Budgets & Acceptance Gates

This document defines the performance budgets for milestones **M0–M7** and the
release acceptance checklist for **M0**.

All targets assume `flutter_scene: 0.25.1` on Flutter `>=3.47.6`, running with
a fixed **120 Hz** physics timestep (`fixedDt = 1/120 s ≈ 8.33 ms`) and
**zero per-frame heap allocations** in simulation and rendering hot paths.

---

## 1. Quality Tier Rendering Contracts

| Tier | `renderScale` | Shadows | Shadow Map | Cascades | SSR | God Rays | Bloom | Target FPS | Frame Budget |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Low** (`preferLow: true`) | `0.70` | Paused (`0.0`) | `512×512` | `1` | Off | Off | Off | **30 FPS** (floor) | `33.33 ms` |
| **Medium** (`auto` default) | `0.85` | On (`1.0`) | `1024×1024` | `2` | Off | Off | On | **60 FPS** (target) | `16.67 ms` |
| **High** | `1.00` | On (`1.0`) | `2048×2048` | `4` | On | On | On | **60 FPS** (target) | `16.67 ms` |

---

## 2. Core Invariants (All Milestones M0–M7)

- **Physics / Simulation Rate:** `120 Hz` fixed timestep (`GameConfig.fixedStepHz == 120`, `GameConfig.fixedDt == 1/120 s`).
- **Spiral-of-Death Protection:** Frame deltas are clamped to `maxFrameDeltaSeconds` and sub-steps are capped by `maxStepsPerFrame`. Zero, negative, and `NaN` deltas must be ignored without corrupting accumulator state.
- **Hot-Loop Allocations:** **0 per-frame allocations** inside physics step, transform updates, collision queries, and `FrameMetrics.recordFrame`. Reuse pre-allocated vectors, matrices, and scratch buffers.
- **Telemetry Overhead:** `FrameMetrics` uses EMA smoothing for `fps` and `frameTimeMs`, ignoring zero/negative/`NaN` deltas safely.
- **Headless CI Safety:** Pure unit and widget tests (`test/`) must never initialize the `flutter_scene` GPU/Vulkan runtime.

---

## 3. Milestone Performance Budgets (M0–M7)

Budgets apply to the **Medium** tier (`60 FPS`, `16.67 ms` frame budget) on a
mid-range `arm64-v8a` Android reference device unless noted otherwise. **Low**
tier must never drop below the **30 FPS** (`33.33 ms`) floor.

| Milestone | Scope | Target FPS (Med / Low) | CPU Budget / Frame | Draw Calls (Med) | Batches / Instances | Visible Vertices | `arm64-v8a` APK Size Target |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **M0** | Bootstrap, core loop, quality tiers, `FrameMetrics`, fallback UI, minimal scene | `60 / 30` | `≤ 4.0 ms` | `≤ 25` | `≤ 10 / ≤ 50` | `≤ 25k` | `≤ 45 MB` |
| **M1** | Vehicle kinematics (120 Hz), chase cam, input controls, basic greybox track | `60 / 30` | `≤ 5.5 ms` | `≤ 45` | `≤ 15 / ≤ 120` | `≤ 60k` | `≤ 55 MB` |
| **M2** | Spline track generator, barriers, checkpoints, lap/split timing, HUD | `60 / 30` | `≤ 6.5 ms` | `≤ 65` | `≤ 25 / ≤ 250` | `≤ 100k` | `≤ 65 MB` |
| **M3** | PBR track/vehicle assets, lighting, shadows, skybox, boost VFX | `60 / 30` | `≤ 7.5 ms` | `≤ 85` | `≤ 35 / ≤ 400` | `≤ 160k` | `≤ 85 MB` |
| **M4** | AI racers, rubber-banding, vehicle-to-vehicle collisions, race flow | `60 / 30` | `≤ 9.0 ms` | `≤ 100` | `≤ 40 / ≤ 500` | `≤ 200k` | `≤ 95 MB` |
| **M5** | Audio engine (engine pitch, drift, collisions, music), haptics, menus | `60 / 30` | `≤ 9.5 ms` | `≤ 105` | `≤ 45 / ≤ 550` | `≤ 220k` | `≤ 110 MB` |
| **M6** | Additional tracks/vehicles, post-FX polish (SSR/god rays/bloom on High) | `60 / 30` | `≤ 10.5 ms` | `≤ 120` | `≤ 50 / ≤ 650` | `≤ 250k` | `≤ 130 MB` |
| **M7** | Release hardening, thermal soak, profiling pass, store bundle | `60 / 30` | `≤ 10.0 ms` | `≤ 120` | `≤ 50 / ≤ 650` | `≤ 250k` | `≤ 125 MB` |

### ABI Split Size Targets (Release)

Using `--split-per-abi --target-platform android-arm64`:
- **`arm64-v8a`:** Primary and sole v1 release target, governed by the table above (`≤ 45 MB` at M0, `≤ 125 MB` at M7).
- **`armeabi-v7a` / `x86_64`:** Out of scope for v1 release builds (Impeller Vulkan targets 64-bit `arm64-v8a`).

---

## 4. M0 Acceptance Checklist

### Automated CI Gates
- [ ] `dart format --output=none --set-exit-if-changed lib test` exits `0` (80-column formatting).
- [ ] `flutter analyze` exits `0` with zero errors/warnings (`flutter_lints: ^5.0.0`).
- [ ] `flutter test` passes all headless unit and widget suites:
  - [ ] `test/fixed_timestep_test.dart`
  - [ ] `test/quality_tier_test.dart`
  - [ ] `test/frame_metrics_test.dart`
  - [ ] `test/unsupported_device_screen_test.dart`
- [ ] No GPU/Vulkan calls executed inside `test/`.

### Build & Artifact Gates
- [ ] `arm64-v8a` release APK builds cleanly with zero errors.
- [ ] Exact `arm64-v8a` APK size is measured and recorded in the PR / build summary.
- [ ] APK size is verified against the M0 target (`≤ 45 MB`).

### Physical Device Checklist (`arm64-v8a`)
- [ ] App cold-starts directly to the M0 scene without crash or ANR.
- [ ] On unsupported / missing-Vulkan devices, `UnsupportedDeviceScreen` renders cleanly with `DEVICE NOT SUPPORTED` and a working `RETRY` button.
- [ ] Debug/metrics overlay (if enabled) reports stable `fps`, `frameTimeMs`, `cpuMs`, `draws`, `instances`, `vertices`, and `batches`.
- [ ] Medium tier sustains target **60 FPS** (`≤ 16.67 ms`) during a 5-minute soak; Low tier stays above the **30 FPS** (`≤ 33.33 ms`) floor.
- [ ] Switching quality preference (`auto` / `low` / `medium` / `high`) applies the corresponding render scale, shadow, and post-processing settings without crashing.
- [ ] Backgrounding and resuming the app preserves stability and resets/clamps frame delta cleanly (no physics explosion on resume).
- [ ] No visible thermal throttling or unexpected memory growth over a 5-minute continuous run.
