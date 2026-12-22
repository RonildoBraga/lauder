# ADR 0043 — Perspective camera

## Maintainer direction

The maintainer requested a new view in project chat, without a public permalink.

> I think we should remove the isometric view implementation because everything looks a little bit distored and just implement a view that you think will work best

## Camera choice

Use a perspective view looking towards the arch from behind the traveller.
The gate grows in the frame as the traveller gets closer, giving a cue to
distance. Start with both guardians in view. Move closer and tilt down on
the approach to keep the sentry, paving and return route visible. Hold the
heading steady so the movement directions stay consistent.

This supersedes the camera choice in [ADR 0040](0040-full-3d-isometric.md)
and [ADR 0042](0042-buried-gate.md). Keep the 3D models, the single playable
scene and its mission. The isometric painting remains an art reference.
Blender supplies the [opening camera](../asset-pipeline.md#geometry-and-movement)
and the game handles camera motion.
