# APEX//VOID Progress Tracker

Current active milestone: **M0** (`0.1.0`) — *In Progress*.

| Milestone | Scope | Status | Exit Criteria |
| --- | --- | --- | --- |
| **M0** | Core foundation & Vulkan scene shell | **In Progress** | Strict `analysis_options.yaml`, `lib/core/` contracts (`GameConfig`, `FixedTimestep`, `QualityProfile`, `FrameMetrics`, `EventChannel`/`TypedEventBus`), procedural `flutter_scene: 0.25.1` boot scene, landscape arm64 Android config with Vulkan fallback screen, CI-ready repo structure, and architecture docs. |
| **M1** | Track spline & procedural road geometry | Planned | Closed-loop parametric spline, banked ribbon mesh generation, procedural barriers/curbs, track surface collision query, consistent lighting under all quality tiers. |
| **M2** | Arcade vehicle physics & input | Planned | `120 Hz` fixed-step vehicle dynamics, drift/grip curve, steering/boost/brake touch controls, chase camera with velocity-based FOV and spring damping. |
| **M3** | Race loop, checkpoints & lap timing | Planned | Start/finish gates, ordered checkpoints, lap/split timer, respawn/recovery rules, HUD telemetry overlay integrated with `FrameMetrics`. |
| **M4** | Lighting, post-processing & reflections | Planned | Tuned cascaded shadows across Medium/High, bloom, optional god rays on High, and evaluation of experimental planar reflections within mobile frame budgets. |
| **M5** | Audio, VFX & game feel | Planned | Procedural/licensed engine and drift audio, spark/boost particle pools, camera shake, hit-stop/finish feedback, thermal quality downgrade testing. |
| **M6** | Local persistence & progression | Planned | Drift database integration for local settings, unlocked tracks/vehicles, personal bests, and local time-trial history. |
| **M7** | Polish, QA & release readiness | Planned | Device matrix profiling on target arm64 Vulkan hardware, regression test pass, store metadata, accessibility/control ergonomics review, release APK/AAB pipeline validation. |
