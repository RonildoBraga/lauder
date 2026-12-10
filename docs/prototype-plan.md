# Prototype plan

## Current scope and status

The maintainer authorised a C++/raylib Linux reset on 10 December 2026: one room, a doorway, a hero and a pursuing enemy, with direct Blender export. [ADR 0039](decisions/0039-linux-prototype.md) records the exact assignment and preservation boundary.

Active documentation has been reset. Runtime implementation and verification are pending. Old Apple builds/tests do not establish results for this prototype. No Linux release, merge or external review is claimed.

The [walkthrough](gameplay-script.md) owns the player route. Keep one floor, a fixed camera, simple shapes, simplified colliders and a small navigation grid. The short loop is to collect a package in the room and return to the yard exit, avoiding or defeating the pursuer with Attack, Guard and Dodge. No wider mission, combat catalogue, art production, general engine framework or platform port is required.

## Input

Expose one shared action path. These are the planned bindings; implementation and live delivery remain pending. Gamepad support is claimed only after delivered input is verified. Mouse, touch and inherited phone mappings are not requirements.

| Action | Keyboard | Standard gamepad |
| --- | --- | --- |
| Move | WASD or arrows | Left stick |
| Attack | F | RB / right shoulder |
| Guard | Q | LB / left shoulder |
| Dodge | Space | B / right face button |
| Pause | Escape | Start |
| Retry | R | A / bottom face button |
| Debug overlay | F1 | — |

Movement is camera-relative. Pause and lost window focus stop simulation/input as appropriate; returning requires deliberate fresh input. The repeated test route needs a clear reset command. This contract does not imply those controls have passed a live check yet.

## Acceptance checks

| Gate | Required evidence | Current result |
| --- | --- | --- |
| Direct assets | Saved Blender scene exports camera, meshes, images and colliders without the runtime | Pending |
| Build | Pinned raylib dependency and C++20 runtime build on Linux | Pending |
| Simulation | Movement/collision, reachable doorway and enemy pursuit checks | Pending |
| Presentation | Real rendered room, ground contact, front/behind occlusion and stable pose pivots | Pending |
| Input | Keyboard route, reset, pause/focus-loss recovery; gamepad only if implemented | Pending |
| Performance | Frame timing and resource use on the actual Linux workload, with conditions recorded | Unmeasured |
| Human feedback | Room readability, control and understandable pursuit | Unreceived |

Build products, screenshots and private machine details remain outside public source. Report failures and limitations alongside passes. A headless logic test cannot substitute for the displayed route.

## Next gate

Complete the minimum runtime, export real saved Blender inputs, run checks, then inspect the actual rendered route. Update this page with implementation, commands, bindings and measured results before proposing more content.

The previous main tree is preserved at `def15c97a360c7e94546c60b65a1f748a02df44b`; see [history](history/README.md). Existing issues/PRs remain untouched. Their Apple tests, review requests and device questions are historical context for this branch, not evidence that the new prototype is accepted.
