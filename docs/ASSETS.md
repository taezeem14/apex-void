# APEX//VOID Asset Provenance

APEX//VOID (`0.10.0-m8`) uses **self-generated procedural geometry, textures,
color LUTs, audio buffers, and SIL Open Font License (OFL 1.1) typography**.
Zero copyrighted game art, car brands, logos, or licensed tracks are included.

## Bundled Assets

| Asset / Module | Type | Source / Author | License | Attribution Required | Notes |
| --- | --- | --- | --- | --- | --- |
| `lib/render/procedural_car_mesh.dart` | 3D Geometry | APEX//VOID code-generated | Project-owned | No | 8 original cars (`VX-01 PHANTOM`..`ZD-99 VOIDRUNNER`) |
| `lib/render/track_mesh_builder.dart` | 3D Geometry | APEX//VOID code-generated | Project-owned | No | Banked Catmull-Rom road, kerbs, barriers, gantry, instanced biome scenery |
| `lib/render/procedural_pbr_textures.dart` | PBR Textures | APEX//VOID deterministic generator | Project-owned | No | Tileable albedo/normal/ORM sets (enabled in `FULL 3D` mode) |
| `lib/render/color_luts.dart` | 3D Color LUTs | APEX//VOID Adobe `.cube` generator | Project-owned | No | 17³ LUTs: `day`, `sunset`, `neonNight`, `storm` |
| `lib/ui/widgets/arcade_2d_race_view.dart` | 2D Fallback Renderer | APEX//VOID Canvas renderer | Project-owned | No | Neon-arcade top-down follow camera powered by the same 120 Hz physics |
| `lib/ui/widgets/animated_backdrop.dart` | Menu Backdrop | APEX//VOID Canvas painter | Project-owned | No | Animated perspective horizon grid, speedlines, and glow |
| `lib/ui/widgets/car_preview_card.dart` | Garage Preview | APEX//VOID Canvas painter | Project-owned | No | Stylized vector GT preview reflecting paint, metallic, matte, and wheel style |
| `lib/audio/pcm_synth.dart` | PCM16 WAV Audio | APEX//VOID pure-Dart synthesizer | Project-owned | No | Engine drones, tyre squeal, wind, impact, crowd, countdown, GO chime, UI click, synthwave loop |
| `android/app/src/main/res/drawable/*` | Launcher Icons | APEX//VOID XML vector drawables | Project-owned | No | Pure XML adaptive launcher icons |
| `assets/fonts/RussoOne-Regular.ttf` | Display Font | Jovanny Lemonad (Google Fonts) | SIL OFL 1.1 | Keep OFL notice | Bold arcade motorsport display & hero numerals |
| `assets/fonts/ChakraPetch-*.ttf` | UI Font Family | Cadson Demak (Google Fonts) | SIL OFL 1.1 | Keep OFL notice | Regular, Medium, SemiBold, Bold, BoldItalic chamfered motorsport UI |
| `assets/fonts/SpaceMono-*.ttf` | Monospace Font | Colophon Foundry (Google Fonts) | SIL OFL 1.1 | Keep OFL notice | Regular & Bold tabular timers/telemetry |
| UI Icons | Vector Icons | Flutter Material Icons | Apache 2.0 | No | Bundled with Flutter SDK |

## Open-Source & Genre UI Design Inspirations

Layout structure and HUD ergonomics were inspired by public open-source racing
projects and classic arcade racing UI conventions (original implementation only,
no copied source code or art assets):

- **HexGL** (`BKcore/HexGL`): Minimal slanted corner-anchored telemetry HUD and glowing speed readout.
- **SuperTuxKart** (`supertuxkart/stk-code`): Clear position badge, resolution-independent scaling, and high-contrast track minimap.
- **Speed Dreams** (`speed-dreams/speed-dreams`): Segmented rev/shift bar, bold gear block, and garage spec comparison bars.
- **Trigger Rally** (`Trigger-Rally/trigger-rally`): High-impact `3 / 2 / 1 / GO!` countdown and hazard warning banners.
