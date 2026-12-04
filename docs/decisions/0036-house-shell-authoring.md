# ADR 0036 — control-driven generated house pieces

**Original date:** 2 December 2026. **Status:** exterior authoring superseded by [ADR 0040](0040-connected-exterior-wall-mesh.md); playable floor scope superseded by [ADR 0039](0039-single-floor-gameplay-slice.md). Original tracking: [#337](https://github.com/RonildoBraga/lauder/issues/337).

The earlier implementation used numeric controls and an explicit update operation to generate separately owned box pieces. Calling it a “connected shell” did not establish a connected editable mesh. ADR 0040 corrects that authoring model with an actual connected exterior-wall solid and a derived delivery cache; separate visibility ownership, explicit updates and stale-export rejection remain useful boundaries.

The [complete original record](https://github.com/RonildoBraga/lauder/blob/d65e355e6dc8359bdb050d71eb10fdd1a2c53532/docs/decisions/0036-house-shell-authoring.md) and [migration report](../reviews/house-shell-authoring.md) preserve the historical assignment, alternatives and source-bound results. They do not verify the new mesh or restore the former three-floor scope. The [house guide](../../blender/levels/house/README.md), [architecture](../architecture.md) and [prototype plan](../prototype-plan.md) own current authoring, responsibilities and verification.
