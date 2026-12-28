# APEX//VOID Architecture

APEX//VOID is a 3D arcade racing game built with Flutter (`>=3.47.6` stable) and
`flutter_scene: 0.25.1`, targeting Android `arm64` in landscape orientation
over Impeller Vulkan and Flutter GPU.

## Runtime Principles

- **Deterministic simulation loop**: Gameplay logic runs inside a fixed-rate
  `120 Hz` accumulator (`FixedTimestep`, `GameConfig.fixedDt = 1/120 s`). Frame
  deltas are clamped to `0.1 s` with at most `8` sub-steps per frame to prevent
  spiral-of-death stalls. Rendering interpolates transforms using the returned
  `alpha` in `[0.0, 1.0]`.
- **Zero-allocation hot paths**: Per-frame telemetry (`FrameMetrics`) updates
  fields in place using an exponential moving average (`alpha = 0.1`). Inter-system
  signaling uses fixed-capacity typed channels (`EventChannel<T>` /
  `TypedEventBus`) with pre-allocated storage.
- **Shader-stable quality tiers**: `QualityProfile` scales resolution, shadow
  map resolution, cascade count, and post-processing per tier (`low`, `medium`,
  `high`). The `low` tier disables shadows via `shadowStrength = 0.0` instead of
  toggling shader permutations, avoiding mid-race shader recompilation hitches.
- **Capability-gated rendering**: Android builds declare Vulkan as
  `required="false"` in `AndroidManifest.xml` so non-Vulkan devices can install
  and render an honest unsupported-hardware screen instead of crashing.
- **Procedural-first assets (M0)**: Milestone M0 builds all geometry and
  materials procedurally in code with zero third-party copyrighted assets.

## Folder Layout & Ownership

```text
repo/
├── analysis_options.yaml         # Strict Dart 3.10+ lint rules (Architect)
├── pubspec.yaml                  # Flutter >=3.47.6, flutter_scene 0.25.1 (Platform)
├── android/                      # arm64, landscape, Vulkan required="false" (Platform)
├── docs/
│   ├── ARCHITECTURE.md           # System boundaries & v2 contracts (Architect)
│   ├── PROGRESS.md               # Milestone tracker M0–M7 (Architect)
│   ├── LIMITS.md                 # Honest technical & hardware limits (Architect)
│   └── ASSETS.md                 # Asset provenance & licensing log (Architect)
├── lib/
│   ├── main.dart                 # App entry, capability gate, root shell (Platform/UI)
│   ├── core/                     # Zero-dep loop, fixed timestep, events, config (Architect)
│   ├── render/                   # flutter_scene setup, materials, post fx, quality tiers (Rendering)
│   ├── world/                    # Spline track, chunking, instancing, weather (World)
│   ├── vehicle/                  # Physics, tyres, drivetrain, damage (Vehicle)
│   ├── ai/                       # Racing line, overtaking, difficulty (Gameplay)
│   ├── race/                     # Rules, laps, timing, modes (Gameplay)
│   ├── meta/                     # Garage, economy, achievements, Drift save (Gameplay)
│   ├── ui/                       # Menus, HUD, theme, transitions, fallback UI (UI/Audio)
│   └── audio/                    # Engine synth layers, sfx, adaptive music (UI/Audio)
└── test/                         # Unit and widget tests mirroring lib/ structure
```

## Module Dependency Rules

1. `lib/core/` has **zero** Flutter widget or rendering dependencies; it imports
   only Dart core libraries and sibling files inside `lib/core/`.
2. `lib/world/`, `lib/vehicle/`, `lib/ai/`, `lib/race/`, and `lib/meta/` depend
   on `lib/core/` and emit immutable snapshots or typed events consumed by
   `lib/render/`, `lib/ui/`, and `lib/audio/`.
3. `lib/render/` consumes simulation state and `QualityProfile`; it does not
   mutate physics state.
4. `lib/ui/` reads `FrameMetrics`, quality preference state, and capability probe
   results; it never calls `flutter_scene` internals directly.
5. `lib/audio/` reads vehicle RPM/slip/impact state snapshots and mixes audio layers
   independently of rendering.

## v2 Extension Interfaces (Design Contracts Only)

The contracts below document planned v2 expansion boundaries. They are
intentionally **not** implemented as stub classes in `lib/` during M0.

### Online Multiplayer (`MultiplayerSession`)

Planned for post-M7 online play without coupling network I/O into the local
`120 Hz` loop:

- **Input framing**: Serializes player control inputs keyed by fixed simulation
  tick (`int tick`), allowing deterministic rollback or server reconciliation
  against `FixedTimestep`.
- **State snapshots**: Exchanges compact quantized vehicle state
  (`position`, `orientation`, `linearVelocity`, `angularVelocity`, `boostFuel`,
  `tick`) for remote ghost/competitor interpolation.
- **Session contract**:
  - `Future<SessionHandle> joinLobby(LobbyRequest request)`
  - `void submitInput(int tick, ControlInput input)`
  - `Stream<RemoteSnapshotBatch> get snapshots`
  - `Future<void> leaveLobby()`
- **Isolation**: Network transport runs outside the frame callback; snapshots
  are buffered into a pre-allocated ring buffer consumed at the start of a tick.

### Track Editor (`TrackBlueprint` & `TrackDocumentStore`)

Planned for user-authored circuits built on top of the parametric spline system:

- **Data model**: Versioned immutable `TrackBlueprint` containing `schemaVersion`,
  `trackId`, `name`, closed-loop control points (position, bank angle, width),
  surface material tags, checkpoint indices, and prop anchors.
- **Validation**: Pure validator rejecting self-intersecting road ribbons,
  excessive curvature/slope, disconnected start/finish loops, and out-of-budget
  instance counts before committing to the renderer.
- **Storage contract**:
  - `Future<List<TrackSummary>> listTracks()`
  - `Future<TrackBlueprint> loadTrack(String trackId)`
  - `Future<void> saveTrack(TrackBlueprint blueprint)`
  - `Future<void> deleteTrack(String trackId)`
- **Compatibility**: Local M0–M7 procedural tracks serialize to the same
  `TrackBlueprint` schema when the editor ships.

### Leaderboards (`LeaderboardService`)

Planned for global and local time-trial rankings (local persistence arrives in
M6 via Drift; remote sync follows in v2):

- **Record model**: `LeaderboardEntry` storing `trackId`, `vehicleId`,
  `playerHandle`, `lapTimeMs`, `splitTimesMs`, `gameVersion`, `physicsHz`,
  and an optional deterministic replay/input-hash checksum for anti-cheat checks.
- **Service contract**:
  - `Future<List<LeaderboardEntry>> fetchTopEntries(LeaderboardQuery query)`
  - `Future<SubmissionResult> submitRun(RunSubmission submission)`
  - `Future<PlayerRank?> fetchPlayerRank(String trackId, String playerId)`
- **Offline safety**: Submissions queue locally when offline and retain the
  originating `GameConfig.version` and `GameConfig.fixedStepHz` metadata.
