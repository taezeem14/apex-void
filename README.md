# APEX//VOID

3D arcade racing game for Android built with Flutter and `flutter_scene: 0.25.1` (Flutter GPU, Impeller, landscape, `arm64-v8a`, `minSdk 28` / Android 9+).

> **Zero ads. Zero in-app purchases. 100% procedural original assets.**

## Features (`0.9.0-m7`)

- **Physics (`120 Hz`)**: 4-wheel raycast suspension, anti-roll bars, Pacejka-inspired combined-slip tyre model, weight transfer, manual/auto gearbox, drift detection, nitro boost, ABS/TC/steer-help assists, and impact damage zones.
- **Procedural Tracks & Biomes**: Seeded closed Catmull-Rom spline circuits with banking, kerbs, runoff, energy/concrete barriers, start/finish gantry, self-intersection validation, 12-chunk streaming, and **Coastal**, **Mountain**, and **Neon City** biomes with **Clear**, **Rain**, and **Fog** weather.
- **AI Grid**: 7 distinct AI opponents (`KAI-01`..`ION-07`) with lookahead steering, curvature braking scans, overtaking, alternating stuck recovery, ±8% catch-up toggle, and straights-only nitro (verified **100/100** generated tracks).
- **Rendering Stack**: Tileable procedural PBR textures (dry/wet asphalt, concrete, metal, rubber, car paint), 4 Adobe `.cube` 3D LUTs (`day`, `sunset`, `neonNight`, `storm`), cascaded directional shadows scaled via `shadowStrength`, bloom, fog, SSR, god rays (High), and pooled rain streaks.
- **Game Modes**: Quick Race, 4-round Championship, Time Trial, Drift Challenge, Elimination (`25s` KO timer), Free Roam, and deterministic UTC Daily Challenge.
- **Garage & Progression**: 8 original cars (`VX-01 PHANTOM`..`ZD-99 VOIDRUNNER`), paint/metallic/matte editor, 5 wheel styles, 5 upgrade categories (0–5), XP/credit economy, 12 achievements, `AVRP` binary+JSON replay system, and Photo Mode.
- **Accessibility & HUD**: Color-blind safe HUD option, reduced motion, text scaling (`0.85–1.35`), haptics toggle, multi-touch + hardware keyboard controls, rev-arc tachometer, minimap, countdown, wrong-way & false-start warnings.

## Releases & Downloads

- **Android 9+ compatible M1 pre-release**: [`v0.2.0-m1`](https://github.com/taezeem14/apex-void/releases/tag/v0.2.0-m1) (`minSdk 28`, `arm64-v8a`, debug-signed test build)
- **M0 baseline pre-release**: [`v0.1.0-m0`](https://github.com/taezeem14/apex-void/releases/tag/v0.1.0-m0) (`minSdk 29` — Android 10+)

> Milestone pre-releases (`v*-m*`) are debug-signed via CI `GITHUB_TOKEN`. Stable `v1.0.0` releases require adding the 4 Android signing secrets (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`) in GitHub repository settings.

## Known Limits

See [docs/LIMITS.md](docs/LIMITS.md) for honest documentation of planar reflection deferral, audio playback plugin status, Drift adapter status, and physical device testing requirements.

## Documentation

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- [docs/PROGRESS.md](docs/PROGRESS.md)
- [docs/LIMITS.md](docs/LIMITS.md)
- [docs/ASSETS.md](docs/ASSETS.md)
- [docs/QA_BUDGETS.md](docs/QA_BUDGETS.md)
