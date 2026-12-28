# APEX//VOID Asset Provenance

## Milestone M0 Status

Milestone **M0** uses **100% self-generated procedural geometry and materials**.

- **3D meshes**: Generated programmatically at runtime in Dart/engine code.
- **Materials & shaders**: Programmatic PBR parameters and engine-provided
  shader defaults bundled with `flutter_scene: 0.25.1`.
- **Textures**: Zero external image textures imported.
- **Audio**: Zero external audio files imported.
- **Fonts & icons**: Default Flutter/platform assets only.
- **Third-party copyrighted assets**: **None (0)**.

## Recording Policy for Future Milestones

Whenever an external or generated asset is added in M1+, record an entry below
before merging:

| Asset Path | Type | Source / Author | License | Attribution Required | Notes |
| --- | --- | --- | --- | --- | --- |
| *Procedural runtime assets* | Geometry / Material | APEX//VOID team (code-generated) | Project-owned | No | M0 baseline |
