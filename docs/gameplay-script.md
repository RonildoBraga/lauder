# Prototype walkthrough

This is the implemented Linux experiment. Actual rendered/input checks and remaining limitations are tracked in the [prototype plan](prototype-plan.md).

The fixed isometric view shows a small room and a doorway. A simple hero is under the player's control; one enemy pursues. The player crosses the doorway from the yard, collects a package inside the room and returns to the yard exit while avoiding or defeating the pursuer. Attack, Guard and Dodge provide a small repeatable interaction; the wall changes the route between the actors.

The enemy navigates the opening. Both actors move on one horizontal ground surface and stop against solid geometry. Baked images and corresponding 3D pose geometry must read as one stable object as they pass in front of or behind walls and each other; the rendered checks assess this. Foreground upper walls hide while the hero is inside, and restore outside.

The experiment succeeds when the player can understand the space, move deliberately and recognise the pursuit without inspecting debug overlays. Reset makes the short route easy to repeat. Pause and focus loss must not replay movement or an action on returning.

The [input table](prototype-plan.md#input) lists controls. F1 shows collision boxes and the enemy's route for inspection. Three generated placeholder tones cue enemy preparation, damage and package recovery; M toggles sound. Their presence does not claim human audio acceptance.

There is no medicine detour, multistorey house, party or story progression in this slice. Previous combat/Focus systems remain historical reference material; the new small interaction is not a wholesale port.

Use plain geometry and distinct actor colours. First prove room traversal, doorway pursuit and sprite depth. Further combat depth, sound and authored scenery follow a separate concrete need.
