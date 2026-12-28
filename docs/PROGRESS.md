# APEX//VOID Progress Tracker

Current active milestone: **M7-RC** (`0.9.0`) — *Feature-complete build candidate (awaiting physical Android 9+ device QA & release signing secrets for `v1.0.0`)*.

| Milestone | Scope | Status | Exit Criteria |
| --- | --- | --- | --- |
| **M0** | Repo, CI, lit PBR cube in release APK | **Done** | CI green (`52326657187`), `v0.1.0-m0` pre-release published (`28.20 MiB`). Android 9 parsing error (`minSdk 29`) identified and fixed to `minSdk 28`. |
| **M1** | One drivable car on a flat test track with chase camera | **Done** | Fixed right-handed quaternion rotation (`vector_math` `Quaternion.rotate` inverse bug). CI green (`52333554249`), all 34 tests pass, `v0.2.0-m1` pre-release published (`28.45 MiB`, `minSdk 28`). |
| **M2** | Closed Catmull-Rom spline track, collisions, laps, timing | **Done** | `lib/world/*` (Mulberry32 seeds, biomes, weather grip, spline validator + oval fallback, wall collisions, 12-chunk streaming) & `lib/race/*` (countdown, false start, ordered checkpoints, sectors, laps, wrong-way, reset, elimination). |
| **M3** | 7 AI opponents + Quick Race + 100-track headless AI test | **Done** | `lib/ai/*` (`KAI-01`..`ION-07`, lookahead, curvature braking, overtaking, alternating stuck recovery, ±8% catch-up, straights-only nitro). Local 100-track harness passed **100/100** with 0 NaNs. |
| **M4** | Full rendering stack | **Done** | Procedural tileable PBR textures (`asphalt`, `wetAsphalt`, `concrete`, `metal`, `rubber`, `carPaint`), 4 Adobe `.cube` 3D LUTs (`day`, `sunset`, `neonNight`, `storm`), chunked banked road + kerbs + gantry, SSR, god rays (High), bloom (Med/High), fog, pooled 180-streak rain, quality tiers. Experimental planar reflections disabled on mobile (`docs/LIMITS.md`). |
| **M5** | Biomes, weather, procedural audio, full racing HUD | **Done** | Coastal/Mountain/Neon City instanced scenery, Clear/Rain/Fog atmosphere & wet roads, pure-Dart PCM16 RIFF/WAVE generator & zero-alloc mixer (`lib/audio/*`), full HUD (rev arc, km/h, gear, pos, lap, timers, minimap, countdown, alerts, pause). |
| **M6** | Garage, progression, modes, replay, photo mode | **Done** | 8 original cars, paint/metallic/matte editor, 5 wheel styles, 5 upgrade categories (0–5), zero-ads/zero-IAP economy, 12 achievements, UTC daily challenge, 4-round Championship, Time Trial, Drift Challenge, Elimination, Free Roam, `AVRP` binary+JSON replay system, Photo Mode free-orbit camera. |
| **M7** | Polish, accessibility, QA tests, docs, `v0.9.0-m7` RC | **In Progress** | Color-blind safe HUD, reduced motion, text scaling (`0.85–1.35`), haptics toggle, full unit test suite (M0–M6), docs updated, `v0.9.0-m7` CI pre-release build next. |
