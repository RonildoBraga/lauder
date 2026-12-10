# Project history

The active project is the [small Linux prototype](../prototype-plan.md). The 10 December 2026 reset removes obsolete tracked files from its branch while preserving the previous project at immutable commit [`def15c97a360c7e94546c60b65a1f748a02df44b`](https://github.com/RonildoBraga/lauder/tree/def15c97a360c7e94546c60b65a1f748a02df44b). It does not delete other branches, worktrees, releases, issues or PRs.

The pushed checkpoint tag `milestone/apple-before-linux-2026-12-10` also names that exact tree. Cleanup commit `c6b2460` retires the old active implementation before the new runtime is added. Neither operation rewrites the previous commits.

## Previous implementation and evidence

### First Linux sprite prototype

The first C++20/raylib prototype used baked sprites on matching 3D meshes. Its implementation, generated assets and source-bound validation remain at [`24415de798940f29bb9891f92153c1d92f94ac14`](https://github.com/RonildoBraga/lauder/tree/24415de798940f29bb9891f92153c1d92f94ac14), including the [original pipeline](https://github.com/RonildoBraga/lauder/blob/24415de798940f29bb9891f92153c1d92f94ac14/docs/sprite-asset-pipeline.md) and [plan](https://github.com/RonildoBraga/lauder/blob/24415de798940f29bb9891f92153c1d92f94ac14/docs/prototype-plan.md). [ADR 0040](../decisions/0040-full-3d-isometric.md) supersedes its presentation. The earlier results do not establish correctness or performance of the full 3D renderer.

### Apple project

| Preserved record | Context |
| --- | --- |
| [Apple README and complete tree](https://github.com/RonildoBraga/lauder/tree/def15c97a360c7e94546c60b65a1f748a02df44b) | Swift/RealityKit runtime, Blender sources, sprite tools and generated assets |
| [Prototype plan](https://github.com/RonildoBraga/lauder/blob/def15c97a360c7e94546c60b65a1f748a02df44b/docs/prototype-plan.md) | Three-floor house, controls, build 61 and unresolved acceptance gates |
| [Architecture](https://github.com/RonildoBraga/lauder/blob/def15c97a360c7e94546c60b65a1f748a02df44b/docs/architecture.md) and [decision index](https://github.com/RonildoBraga/lauder/blob/def15c97a360c7e94546c60b65a1f748a02df44b/docs/decisions/README.md) | Earlier engine, renderer and gameplay decisions |
| [Review evidence](https://github.com/RonildoBraga/lauder/tree/def15c97a360c7e94546c60b65a1f748a02df44b/docs/reviews) | Source-bound successes, failures, screenshots and device limitations |
| [Earlier history index](https://github.com/RonildoBraga/lauder/blob/def15c97a360c7e94546c60b65a1f748a02df44b/docs/history/README.md) | Bridge/squad checkpoints, experiments and narrative chronology |
| [Bridge milestones](https://github.com/RonildoBraga/lauder/blob/def15c97a360c7e94546c60b65a1f748a02df44b/docs/milestones/bridge-prototype.md) | Published source/tag recovery instructions and separate experiments |

Later one-floor and connected-shell work remains on [PR #361](https://github.com/RonildoBraga/lauder/pull/361) and [PR #363](https://github.com/RonildoBraga/lauder/pull/363). Discussions/results belong to those sources; this reset neither merges nor closes them. The [audio experiment](https://github.com/RonildoBraga/lauder/pull/354) and [check-log fix](https://github.com/RonildoBraga/lauder/pull/353) are likewise untouched.

## Authored material and provenance

- The [story bible and Chapter One outline](https://github.com/RonildoBraga/lauder/blob/def15c97a360c7e94546c60b65a1f748a02df44b/docs/story/story-bible.md) retain the distinction between agreed historical foundations and proposals. Their characters/events are not this prototype's assigned story.
- [Encounter designs](https://github.com/RonildoBraga/lauder/tree/def15c97a360c7e94546c60b65a1f748a02df44b/docs/encounters), [visual direction](https://github.com/RonildoBraga/lauder/blob/def15c97a360c7e94546c60b65a1f748a02df44b/docs/visual-direction.md) and [research](https://github.com/RonildoBraga/lauder/tree/def15c97a360c7e94546c60b65a1f748a02df44b/docs/research) retain their original context and proposal status.
- Original [Blender sources](https://github.com/RonildoBraga/lauder/tree/def15c97a360c7e94546c60b65a1f748a02df44b/blender), [sprite sources/receipts](https://github.com/RonildoBraga/lauder/tree/def15c97a360c7e94546c60b65a1f748a02df44b/sprites) and [sound library licences/attributions](https://github.com/RonildoBraga/lauder/blob/def15c97a360c7e94546c60b65a1f748a02df44b/sounds/README.md) remain at the checkpoint.
- The older [asset provenance record](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/art/README.md) and [approved cleanup record](https://github.com/RonildoBraga/lauder/blob/def15c97a360c7e94546c60b65a1f748a02df44b/docs/legacy-cleanup-review.md) preserve earlier contributions/recovery information.

Git preserves tracked content and LFS pointers; binary recovery also needs the corresponding LFS objects. Do not prune them or delete historical refs under a documentation cleanup. Private archives, device recordings and signing/account receipts remain private and outside this reset.

Historical terms such as “current”, “accepted” or “verified” refer to their original source/date. They do not establish Linux support, current performance or approval to restore an old feature.
