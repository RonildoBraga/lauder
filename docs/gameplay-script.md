# Prototype walkthrough

This is the intended Linux experiment, not a claim that it is already playable. Implementation and checks are tracked in the [prototype plan](prototype-plan.md).

The fixed isometric view shows a small room and a doorway. A simple hero is under the player's control; one enemy pursues. The player crosses the doorway from the yard, collects a package inside the room and returns to the yard exit while avoiding or defeating the pursuer. Attack, Guard and Dodge provide a small repeatable interaction; the wall changes the route between the actors.

The enemy must navigate the opening. Both actors stay on the ground, stop against solid geometry and remain correctly visible as they pass in front of or behind walls and each other. Baked images and corresponding 3D pose geometry should read as one stable object, without drifting feet or incorrect draw ordering.

The experiment succeeds when the player can understand the space, move deliberately and recognise the pursuit without inspecting debug overlays. Reset makes the short route easy to repeat. Pause and focus loss must not replay movement or an action on returning.

There is no medicine detour, multistorey house, party or story progression in this slice. Previous combat/Focus systems remain historical reference material; the new small interaction is not a wholesale port.

Use plain geometry and distinct actor colours. First prove room traversal, doorway pursuit and sprite depth. Further combat depth, sound and authored scenery follow a separate concrete need.
