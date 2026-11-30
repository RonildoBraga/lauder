# 0029 — Sealed section cutaway pilot

**Date:** 30 November 2026. **Status:** accepted for integration after the maintainer reports preview 58.4 works and authorises [PR #320](https://github.com/RonildoBraga/lauder/pull/320), conditional on final review findings and checks. Exact merge evidence is recorded on that PR.

## Context

The maintainer accepts preview 58.2's held-contact fix but rejects an occluded-player silhouette as the main navigation solution. Outdoor space, threats and footing must remain readable behind buildings without exposing rooms. They assign the house, one tall greybox section and a narrow-passage comparison, with Simulator verification and Claude review before merge or deployment. The closed, unmerged [silhouette experiment #319](https://github.com/RonildoBraga/lauder/pull/319) remains preserved separately.

## Decision for this pilot

`SectionCutaway` selects the highest available storey/base line that clears stable actor boxes under the actual camera projection. Full-state activation tests registered geometry, including terraced roof pieces, rather than a fictitious tall building-wide box. Reduction is immediate; restoration requires enlarged camera-facing clearance continuously for 0.5 seconds. Pause does not advance that hold. Animation, weapons and input pressure do not define the body bounds.

`SealedSectionPresentation` owns one opaque cap per section and visibility on registered stable parents. Existing wall bases and split storey geometry are reused. Unsplit crossing groups use iOS 27 `ClippingComponent`, with local bounds, child clipping and no feathering. Material-baked children retain their original parent, transforms and ownership. Cached geometry and visibility keys avoid model regeneration or component churn on every frame. The cap is slightly below the retained base's top to avoid coplanar seams.

Interior eligibility is independent of section reduction. `DungeonLayout` declares per-level interior volumes, wall roles and door-space links. Simulation-owned `InteriorMembership` enters when the hero centre is in a volume or its collision body reaches an actual exterior portal. At a portal, exit waits for 0.3 m clearance; solid facades never inherit that margin. Rendering consumes this same state instead of maintaining separate doorway history. Being upstairs alone does not imply being indoors. Outside room floors, partitions, stairs, props and ineligible actors remain concealed. Full roofs or opaque reduced caps seal those spaces; openings use dark visual shrouds without adding collision. A legitimately exposed guard at a doorway opens that shroud while interior content remains ineligible, so the renderer does not conceal a permitted attack. A small dark doorstep strip supports that exposed threat without enabling the room floor or props.

`DuelSimulation.canEngage` owns sealed-space attack, Focus and contact eligibility. Unalerted sealed encounters stay dormant. An alerted guard retains its identity, health and route while pursuing out through a real doorway; it cannot attack from concealment. Door exposure requires body/portal overlap and the existing contact sightline. Each opponent retains that exposure until it is 0.3 m deeper, preventing lateral approach motion from repeatedly concealing it at the band edge. The simulation owns this history; matching exposure-only shroud bounds and doorstep depth preserve visual eligibility. Actual actor/cutaway boxes stay unchanged. Physically touching ground-floor opponents may also use a thin scenery-clear contact segment: this avoids a concealed jamb blockade without requiring the whole body to traverse the corner. Walls, closed gates, stair openings and other floors remain authoritative. A concealed committed lunge advances its existing clock/recovery without storing displacement or damage for later replay. This is an explicit bounded combat-eligibility adjustment, not rendering authority over AI, damage or collision.

The house is one section derived from its current rectangular footprint. The Debug tall and passage fixtures use the same policy and presenter; the passage has independently capped sections and an uncovered gap. These fixtures add no playable map, authored asset or resource allocation to Release. The camera, controls, collision payload, mission, progression and asset pixels are unchanged.

## Alternatives and limits

Whole-building transparency removes too much context and increases overdraw. A local shader aperture still needs interior eligibility and sealed cut surfaces, adding custom material, edge and shadow work. The native opaque section pilot is the smaller first comparison. Future buildings require consistent section/role/storey metadata; this does not promise automatic semantic inference or arbitrary runtime mesh slicing.

Retained low boundaries can legitimately obscure the lowest foot edge at collision contact. Raised foundations or cliffs can remain occluders even at the lowest allowed line; their layout or section definition needs evaluation. A broad building cap must never fill a courtyard, doorway route or outdoor walkway. The pilot's independent passage caps and elevated actor tests cover those boundaries without creating a castle engine.

## Verification and remaining gates

Normal checks cover missing/duplicate ownership, uncropped crossing pieces, invalid caps, interior-volume coverage, door links, stable indoor contacts across all atlas poses, body/threshold stability, Pause/reset and sealed enemy recovery. The bounded workshop snapshot and canonical sprite/animation/texture payload checks remain unchanged.

Static paired captures compare full/reduced house views and tall/passage controls. Ordinary input-driven Simulator routes separately cover collision pressure, stairs, pursuit, combat, retreat and mission completion. Source-bound outcomes and limitations are recorded on #318 and the prepared PR; these requirements alone do not claim successful tests.

Phone clipping-versus-stub GPU cost, sustained frame pacing, physical controls and visual acceptance remain unmeasured by this Simulator assignment. The initial pilot excludes merge and delivery; any phone preview or TestFlight release needs its own maintainer assignment.
