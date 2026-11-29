# Outdoor house prototype — gameplay walkthrough

**Status:** the outdoor route is delivered in TestFlight build 50, tracked by [issue #263](https://github.com/RonildoBraga/lauder/issues/263). The assigned [committed-thrust follow-up #270](https://github.com/RonildoBraga/lauder/issues/270) is in progress and is not in that delivered build. The [prototype plan](prototype-plan.md) owns actual validation results.

## Arrive in the courtyard

An anonymous basic mannequin arrives outside one house. The street continues around its north and south sides; this is a small bounded place to explore, with a low perimeter rather than corridors enclosing the approach. The diagonal camera keeps its selected orientation. The east entrance, rear service door and visible stair landings provide landmarks.

Move with WASD, the left stick or the touch stick. Analogue movement retains slower travel at lighter pressure. Hold Shift, toggle L3/left-stick click or tap the touch Run control to sprint. Sprint is faster and spends stamina; normal travel retains its existing resource rules. Guard/Attack/Dodge interrupt sprint. Exhaustion returns to normal travel until sprint is released/toggled off. Input-source changes, Pause and interruption require released controls as before. L3 is a toggle, not a button that must be held while steering.

## Enter the workshop

The roof and geometry above the occupied floor cut away automatically. Foreground wall tops disappear where they obscure the hero or visible threat; low bases and rear walls retain the room's shape. The solid collision footprint remains even when a wall top is hidden. Occupants do not fade with roofs.

A sentry guards the workshop. Attack, directional Guard, Dodge and Focus keep their existing combat rules. Focus permits retreat while facing the opponent. Sprint temporarily faces the travel direction while retaining the selected target; ordinary focused facing returns when sprint stops. There is no new sprint attack or tap/hold delay on Dodge.

In the assigned thrust follow-up, the guard first prepares visibly, then lunges straight along its committed direction. A perpendicular sidestep can make it miss; Guard and timed Dodge remain defensive choices. Ordinary straight backpedalling is unreliable against the thrust at human reaction delays. The zero-delay retreat probe is a geometry/control check, not a promised human defence; use space or sprint to disengage before the attack. The guard stops against scenery or occupied body space and keeps its recovery after the attack, giving you time to choose a counter. Its ground cue covers the possible travel and blade reach without tracking you. The broad sweep keeps its existing stationary movement.

A player can retreat through the entrance into the courtyard. Once sufficiently beyond the sentry's local leash and the sentry has returned home and finished its action, the encounter disengages. The sentry resets its health on the next engagement; the hero's injury remains. Leaving does not award a clear or preserve chip damage. This permits retreat without making repeated free attacks the completion strategy.

## Explore the house

Beyond the workshop is a broad hall and a living/service room, connected by believable door openings. A second sentry uses the other existing attack profile. Health and stamina carry between fights. The first prototype has sequential sentries, rather than enemy groups or pursuit across floors.

Stairs connect explicit ground, upper and cellar levels. Walk onto a landing and along its ramp; the body and camera change elevation smoothly. Decorative treads follow the same ramp. The first prototype does not permit fighting or sprinting on stairs. Finish or disengage the local encounter before using them; hidden geometry never creates a shortcut through a floor. Reverse direction to turn back. The active connection owns traversal until the character clears a landing, then the destination floor becomes authoritative.

Upstairs, an observation point gives a view over the courtyard and counts as a discovery. Its floor stays visible while the roof/ceiling above it disappears. An upstairs character cannot Focus, hit or trigger something directly beneath them. The camera follows elevation without changing its pitch or yaw.

The cellar contains recovery supplies. A real injury can recover up to 40 health, once per life and outside combat. At full health the supplies remain available. Descending removes only the house's covering slabs/terrain; outdoor terrain elsewhere remains visible. The cellar's walls, stair opening and occupied floor still establish the space.

## Open a useful return

The west service door opens from inside. It supplies a shorter route back to the courtyard; the two outdoor paths make the return leg different from retracing the rooms. After both sentries, the upstairs observation and cellar exploration, the southwest street exit completes the small route. These are greybox objectives for testing exploration, not a settled campaign or inventory system.

Death Retry restores encounters, discoveries and recovery supplies, retaining the opened service shortcut. Pause Restart resets the whole route, including the shortcut. Neither operation changes the selected camera framing or brings back held input.

## What this slice should establish

A recorded journey must actually traverse the outdoor approach, rooms, both stair connections and return paths with ordinary shared input. Separate routes exercise sprint/stamina, defence, Focus and pause/recovery. Roof/wall state and elevation are recorded alongside contact and route progress. Native tests cover layer isolation, stair/hole boundaries, input priority and visual/collision separation.

Simulator routes establish repeatable implementation behaviour, not physical touch/controller comfort, sustained phone performance or enjoyment. The [architecture](architecture.md) and [ADR 0024](decisions/0024-outdoor-house-prototype.md) record ownership and limits. Further buildings, art, streaming and combat expansion follow evidence that this small route is worth playing.
