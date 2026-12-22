# Decision records

[ADR 0043 — Perspective camera](0043-perspective-camera.md) replaces the fixed isometric view in ADRs 0040 and 0042 while retaining full 3D rendering and the same playable scene.

[ADR 0042 — Start at The Buried Gate](0042-buried-gate.md) selects one playable scene and retires the earlier starting area and material comparison scene.

[ADR 0041 — desert material library](0041-desert-material-library.md) records the original asset collection and material comparison assignment. Its [workflow](../asset-library.md) defines the reusable process.

[ADR 0039 — small Linux prototype](0039-linux-prototype.md) owns the platform and gameplay scope. [ADR 0040 — full 3D isometric presentation](0040-full-3d-isometric.md) replaces its baked-sprite renderer with directly lit 3D models. The [architecture](../architecture.md), [asset pipeline](../asset-pipeline.md) and [prototype plan](../prototype-plan.md) describe the active contract and actual verification.

Earlier decisions remain in the [immutable Apple-era index](https://github.com/RonildoBraga/lauder/blob/def15c97a360c7e94546c60b65a1f748a02df44b/docs/decisions/README.md). They describe their original sources/assignments; they do not require restoring Swift, RealityKit, phone controls, multistorey geometry or retired renderers.

Keep decisions small: state the assignment, choice, boundaries and consequences. Preserve superseded material through immutable links in [history](../history/README.md), rather than obsolete active commands. A proposed decision is not maintainer approval or an implementation assignment.
