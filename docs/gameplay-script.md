# Outdoor house prototype — gameplay walkthrough

**Status:** current single-hero house/cellar route. The maintainer's [free-traversal decision #293](https://github.com/RonildoBraga/lauder/issues/293) keeps paths open during combat, with continuous pursuit and two independently active guards. The [prototype plan](prototype-plan.md) owns current source, rendering and delivery proof; this walkthrough describes gameplay rather than a release checkpoint.

## Arrive in the courtyard

An anonymous basic mannequin arrives outside one house. The street continues around its north and south sides; this is a small bounded place to explore, with a low perimeter rather than corridors enclosing the approach. The diagonal camera keeps its selected orientation. The east entrance, rear service door and visible stair landings provide landmarks. The immediate goal is concrete: recover the package in the cellar and bring it to the southwest street exit. There is no campaign identity or inventory screen in this experiment.

Move with WASD, the left stick or the touch stick. Analogue movement retains slower travel at lighter pressure. Hold Shift, toggle L3/left-stick click or tap the touch Run control to sprint. Sprint is faster and spends stamina; normal travel retains its existing resource rules. Guard/Attack/Dodge interrupt sprint. Exhaustion returns to normal travel. To re-arm sprint, toggle Run off and on with touch/L3, or release and press Shift again; ordinary walking remains available while stamina recovers. Input-source changes, Pause and interruption require released controls as before. L3 is a toggle, not a button that must be held while steering.

## Enter the workshop

The roof and geometry above the occupied floor cut away automatically. Foreground wall tops disappear where they obscure the hero or visible threat; low bases and rear walls retain the room's shape. The solid collision footprint remains even when a wall top is hidden. Occupants do not fade with roofs.

A sentry guards the workshop. Attack, directional Guard, Dodge and Focus keep their existing combat rules. Focus permits retreat while facing the opponent. Sprint temporarily faces the travel direction while retaining the selected target; ordinary focused facing returns when sprint stops. There is no new sprint attack or tap/hold delay on Dodge.

The guard first prepares visibly, then lunges straight along its committed direction. A perpendicular sidestep can make it miss; Guard and timed Dodge remain defensive choices. Ordinary straight backpedalling is unreliable against the thrust at human reaction delays. The zero-delay retreat probe is a geometry/control check, not a promised human defence; use space or sprint to disengage before the attack. The guard stops against scenery or occupied body space and keeps its recovery after the attack, giving you time to choose a counter. Its ground cue covers the possible travel and blade reach without tracking you. The broad sweep keeps its existing stationary movement.

A player can retreat through the entrance into the courtyard, deeper into the house or onto either stair. Combat does not close those routes. An alerted sentry follows through actual doors and stairs, retaining its health and committed actions. Distance buys time; it does not invisibly reset the opponent. Careless retreat into another guarded room can bring both enemies into the same fight.

## Explore the house

Beyond the workshop is a broad hall and a living/service room, connected by believable door openings. A second sentry uses the other existing attack profile. Health and stamina carry between fights. Both sentries can pursue and attack independently, including across floors. Their health and alert state persist for that attempt; neither is an ordered kill checklist. The front of the living room alerts its guard, while the separate rear service corridor reaches the cellar without crossing that activation area. These are authored local areas, not a stealth or vision-cone system.

Stairs connect explicit ground, upper and cellar levels. Walk onto a landing and along its ramp; the body and camera change elevation smoothly. Decorative treads follow the same ramp. Walking, sprinting and combat retain their normal action/resource timing on stairs. An enemy can follow, and the ramp’s narrow space makes committing carelessly dangerous. Hidden geometry never creates a shortcut through a floor. Reverse direction to turn back. The active connection owns traversal until the character clears a landing, then the destination floor becomes authoritative.

An optional upstairs door control opens the west service entrance before you cross the guarded living room. Take the detour, return through the east entrance and go around the house to use the rear service route. This trades extra travel for avoiding the second front-room fight; visiting upstairs is never required to finish. Its floor stays visible while the roof/ceiling above it disappears. An upstairs character cannot Focus, hit or trigger something directly beneath them. The camera follows elevation without changing its pitch or yaw.

The medical reserve is upstairs, away from the cellar objective. Reaching it while injured restores up to 40 health once per life; arriving at full health leaves it available. A hurt player can spend time and risk pursuit to recover and open the upstairs shortcut, or continue directly towards the package. Its marker belongs to the upper floor and cannot be collected from the room below or while on stairs.

The cellar contains the mission package. Entering its pickup area recovers the package even at full health, including while pursued, but grants no healing. Package and medicine have independent state and indicators. Descending removes only the house's covering slabs/terrain; outdoor terrain elsewhere remains visible. The cellar's walls, stair opening and occupied floor still establish the space.

## Open a useful return

The west service door can open either from the optional upstairs control or the original inside latch. The latch remains a fallback for the direct route through both guarded rooms. Bring the cellar package to the southwest street exit to finish; neither killing both sentries nor visiting upstairs is a victory condition. The exit marker becomes ready when you have the package. These are greybox objectives for testing exploration, not a settled campaign or inventory system.

Death Retry restores encounters, the mission package and the medical reserve, retaining only the opened service shortcut. On the next attempt the rear entrance lets you bypass the front rooms and reach the cellar at full health. Recover the package again; it is never retained as an invisible inventory item after death. Pause Restart resets the whole route, including the shortcut. Neither operation changes the selected camera framing or brings back held input.

## What this slice should establish

The direct recorded journey must recover the package after both fights and return outside without visiting upstairs or receiving healing. The recovery-detour route must take a real injury, recover upstairs, open the optional control, then collect the cellar package and escape without fighting the second guard. A separate shortcut route must open the door upstairs, suffer a real combat death, use the native Retry action and recover/escape at full health without killing either reset sentry. All use ordinary shared input, with no injected progress, damage or position. Other routes exercise sprint/stamina, defence, Focus, committed thrust, pause/recovery, exterior pursuit, live upstairs pursuit and two guards descending into the cellar. The pressure route includes an actual defeat and Retry, rather than injected damage. Roof/wall state and elevation are recorded alongside contact and route progress. Native tests cover layer isolation, stair/hole boundaries, input priority and visual/collision separation.

Simulator routes establish repeatable implementation behaviour, not physical touch/controller comfort, sustained phone performance or enjoyment. The [architecture](architecture.md) and [ADR 0024](decisions/0024-outdoor-house-prototype.md) record ownership and limits. Further buildings, art, streaming and combat expansion follow evidence that this small route is worth playing.
