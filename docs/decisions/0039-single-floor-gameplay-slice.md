# ADR 0039 — One-floor gameplay slice

Status: maintainer-assigned, 4 December 2026; implemented and locally validated in [PR #361](https://github.com/RonildoBraga/lauder/pull/361); review/merge tracked in [#360](https://github.com/RonildoBraga/lauder/issues/360).

The maintainer requested “a simple one floor so no undergound and no uper level” while approving the focused combat-feedback recommendation. This supersedes the multistorey playable scope in ADRs [0024](0024-outdoor-house-prototype.md) and [0036](0036-house-shell-authoring.md), while retaining their source, shell, collision and visibility boundaries. It does not change [0038](0038-sprite-only-presentation.md)'s renderer.

Use the existing ground footprint/rooms/courtyard, two pursuing sentries, current controls and combat timing. Remove the upper/cellar geometry, their candles, stairs and holes from the actual saved Blender sources. Move the package into the rear room, and optional medicine/shortcut control into the hall. Preserve the separate inside latch, Retry's shortcut persistence and Restart reset. Refresh affected world/lighting/image outputs genuinely from those sources.

Retain reusable typed floor/connection support without dummy loaded levels or a second Swift-authored layout. Graphs and field validation consume the actual authored floor set. Preserve sealed exteriors and selective roof/wall cutaways. Current documentation describes one floor; frozen review/release records remain historical.

The focused audio slice adds distinguishable accepted enemy-preparation cues alongside existing impact/block sounds. Use a small immediate consumer and deterministic generated assets; no broader experimental backend, new control, combat rule, art or runtime dependency is adopted.

Success requires repeatable traversal/combat/cutaway and recovery/Retry checks, followed by human judgement of readability and fun. A smaller house or successful Simulator run does not prove sustained phone efficiency. Merge, release and planned phone checks retain their own authorisation.
