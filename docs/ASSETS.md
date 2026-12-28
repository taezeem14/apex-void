# APEX//VOID Asset Provenance

APEX//VOID (`0.9.0-m7`) uses **100% self-generated procedural geometry,
textures, color LUTs, and audio buffers**. Zero external copyrighted files,
car brands, logos, or licensed tracks are included.

| Asset / Module | Type | Source / Author | License | Attribution Required | Notes |
| --- | --- | --- | --- | --- | --- |
| `lib/render/procedural_car_mesh.dart` | 3D Geometry | APEX//VOID code-generated | Project-owned | No | 8 original cars (`VX-01 PHANTOM`..`ZD-99 VOIDRUNNER`) |
| `lib/render/track_mesh_builder.dart` | 3D Geometry | APEX//VOID code-generated | Project-owned | No | Banked Catmull-Rom road, kerbs, barriers, gantry, instanced biome scenery |
| `lib/render/procedural_pbr_textures.dart` | PBR Textures | APEX//VOID deterministic generator | Project-owned | No | Tileable albedo/normal/ORM sets (`asphalt`, `wetAsphalt`, `concrete`, `metal`, `rubber`, `carPaint`) |
| `lib/render/color_luts.dart` | 3D Color LUTs | APEX//VOID Adobe `.cube` generator | Project-owned | No | 17³ LUTs: `day`, `sunset`, `neonNight`, `storm` |
| `lib/audio/pcm_synth.dart` | PCM16 WAV Audio | APEX//VOID pure-Dart synthesizer | Project-owned | No | Engine drones, tyre squeal, wind, impact, crowd, countdown, GO chime, UI click, synthwave loop |
| `android/app/src/main/res/drawable/*` | Launcher Icons | APEX//VOID XML vector drawables | Project-owned | No | Pure XML adaptive launcher icons |
| Fonts & UI Icons | Typography / Icons | Android / Flutter Material Icons | Platform default | No | No network font downloads |
