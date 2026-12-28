# APEX//VOID Progress Tracker

Current active milestone: **M1** (`0.2.0`) — *In Progress*.

| Milestone | Scope | Status | Exit Criteria |
| --- | --- | --- | --- |
| **M0** | Core foundation & Vulkan scene shell | **Done (CI + Pre-release; `minSdk 28` fix in M1)** | CI green (`52326657187`), `v0.1.0-m0` pre-release published. Android 9 user reported parsing error due to `minSdk 29` — fixed to `minSdk 28`. |
| **M1** | One drivable car on a flat test track with chase camera | **In Progress** | 120 Hz 4-wheel raycast suspension, slip-based tyre model, weight transfer, gearbox, drift + nitro, assists, touch/tilt/gamepad controls, chase/hood/cockpit-lite cameras, procedural 3D car + flat test track, unit tests. |
| **M2** | Spline track generator, collisions, laps & timing | Planned | Closed-loop Catmull-Rom spline, banked ribbon mesh generation, kerbs/runoff/collision walls, checkpoints, sectors, laps, countdown, false start, wrong-way warning, reset to track. |
| **M3** | AI opponents & Quick Race | Planned | 7 AI opponents (racing line, braking points, overtaking, mistakes, difficulty levels, toggleable mild catch-up), Quick Race mode, headless AI 100-track test. |
| **M4** | Full rendering stack & quality tiers | Planned | Procedural PBR textures, IBL, cascaded shadows, headlights, instancing + LODs, emissive bloom, fog + god rays, 4 `.cube` LUTs, SSR + planar reflection experiment/fallback. |
| **M5** | Biomes, weather, audio & HUD | Planned | Coastal/mountain/neon city biomes, clear/rain/fog weather, procedural audio engine (RPM engine layers, tyre squeal, wind, impacts, crowd, adaptive music), full racing HUD. |
| **M6** | Garage, progression, modes & replay | Planned | Drift persistence, 8 original cars with paint/wheels/upgrades, XP/currency/achievements/daily challenge, Championship/Time Trial ghost/Drift/Elimination/Free Roam, replay, photo mode. |
| **M7** | Performance pass, accessibility & v1.0.0 release | Planned | Performance profiling pass, colour-blind safe HUD, reduced motion, text scaling, haptics toggle, APK size audit, signed `v1.0.0` release. |
