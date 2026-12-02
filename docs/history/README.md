# Project history

This index preserves earlier designs and source-bound evidence without making them current requirements. Start with the [current plan](../prototype-plan.md), [gameplay walkthrough](../gameplay-script.md) and [architecture](../architecture.md) for implementation work. Historical documents keep their existing paths so links and review discussions remain useful.

## Checkpoints and recovery

- [Bridge checkpoints](../milestones/bridge-prototype.md) identify the separate merged bridge and unmerged two-leader sources, published milestone tags and LFS recovery steps. Keep those references distinct; neither is the combined tree of both experiments.
- [Approved asset cleanup](../legacy-cleanup-review.md) lists the removed authored files and their recovery checkpoint. It also identifies retained mannequin inputs. Git history and tags preserve LFS pointers; restoring assets requires their actual LFS objects too.
- [Decision index](../decisions/README.md) distinguishes current foundations from superseded gameplay and tooling decisions.

Historical source, tags and required LFS objects remain valuable. Private archives, dSYMs, signing/upload receipts and recordings stay outside public Git; their existence or a past successful upload does not establish current TestFlight availability.

## Earlier gameplay and story

| Record | Preserved subject |
| --- | --- |
| [Bridge prototype plan](../bridge-prototype-plan.md) | Bridge implementation, controls, source checks and releases through build 46 |
| [Story bible](../story/story-bible.md) | Miki, Laura, Tom, the frozen world and proposed narrative foundations; not the current anonymous hero's identity |
| [Visual direction](../visual-direction.md#historical-bridge-reference) | Frozen bridge palette, camera, pawns and original rendering budgets |
| [First-tower robot](../encounters/bridge-spider-bot.md) and [strategic guard](../strategic-guard.md) | Original robot encounter and successive combat contracts |
| [Companion autonomy](../companion-autonomy.md) and [cover/spacing](../bridge-cover-spacing.md) | Attack/Defend orders, companion movement and bridge cover |
| [Damage feedback](../damage-feedback.md), [eye/legs/grenades](../robot-eye-legs-grenades.md) and [retaliation](../guard-retaliation.md) | Earlier shooting, destructible robot parts and squad combat |
| [Crawler pack](../crawler-pack.md) and [scout drones](../scout-drones.md) | Earlier enemy variations |
| [The Quiet Yard](../encounters/the-quiet-yard.md) | A proposed exploration-led squad encounter; not an implementation assignment |

These documents preserve creative material and lessons. Historical statements such as “current revision,” “accepted” or “in development” refer to their original context. They do not restore a party, firearms, robot, scene or art-production requirement to the current game.

## Prototype and verification chronology

[Prototype history through the build 57 preview](prototype-plan-through-build-57.md) preserves the earlier duel, dungeon, outdoor mission, camera and hybrid-rendering progression. Its source-specific checks, delivery states and remaining gaps should be read together; an older success is not verification of a later build.

The dated [Eitr study](../research/eitr-gameplay-and-reset-proposal.md) and [hybrid-rendering research](../research/hybrid-sprite-rendering-proposal.md) retain their evidence, alternatives and proposal status. They are not standalone assignments to implement every roadmap item.

Review evidence remains at its original paths, including:

- [Outdoor readability](../reviews/outdoor-readability/README.md), [committed thrust](../reviews/committed-thrust/README.md) and [cellar mission](../reviews/cellar-mission/README.md).
- [P0 camera/pose comparison](../reviews/p0-visual-comparison/README.md) and [continuous-facing comparison](../reviews/p0-continuous-facing/README.md).
- [P1 sprite bake](../reviews/p1-sprite-bake.md), [original P2 presenter](../reviews/p2-sprite-presenter.md), [sprite preview](../reviews/sprite-phone-preview.md) and [capture-matched depth/motion](../reviews/sprite-depth-and-motion.md) and [build 56 delivery](../reviews/sprite-depth-testflight-56.md).
- [Stair navigation](../reviews/stair-navigation.md), [one-room texture comparison](../reviews/house-texture-pilot/README.md) and [house phone-preview contract](../reviews/house-texture-phone-preview.md).

## House and lighting checkpoints after build 57

| Record | Preserved evidence |
| --- | --- |
| [Colour calibration](../reviews/sprite-colour-calibration.md) | Original hero/workshop brightening and build-58 preview sources |
| [Scene sprites](../reviews/scene-sprites.md) | Earlier hero, sentry and modular-house image extension and sealed-cutaway comparison |
| [Blender world](../reviews/blender-world-authoring.md) and [floor Collections](../reviews/blender-floor-collections.md) | Single saved level source, complete-floor inspection and exporter parity |
| [Sunset profile](../reviews/sunset-lighting.md) | Shared authored lighting pilot; the later candle requirement supersedes its uniform interior look |
| [Playable house lighting](../reviews/playable-house-lighting.md) | Retired native candle/sunset preview and its physical/Simulator controls |
| [House shell](../reviews/house-shell-authoring.md) and [build-60 delivery](../reviews/house-shell-testflight.md) | Connected-shell migration and source-bound processing/tester-access evidence |
| [House quality backlog](../reviews/house-quality-backlog.md) and [native performance control](https://github.com/RonildoBraga/lauder/issues/346#issuecomment-7339653855) | Native readability/cost work; the first phone recording held 60 fps but went Fair → Serious, with the route unconfirmed |
| [Upstairs recovery detour](../reviews/upstairs-recovery-detour.md) | Optional medicine implementation and checks; #343's human meaningful-choice feedback remains separate |

These reports retain their own sources, delivery states and failed/partial controls. Their native renderers, comparison flags and lighting tools are historical. The [current plan](../prototype-plan.md) records the later sprite migration and transfers #346's unresolved performance concern to #355 without claiming a thermal fix.

Some of these records document failed comparisons or limitations that still apply. Retain their images, provenance and source references when simplifying active documentation. Current review, release and physical acceptance gates belong in the [current plan](../prototype-plan.md).
