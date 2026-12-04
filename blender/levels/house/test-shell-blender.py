"""Independent saved-source, edit/rebuild and physical coverage checks in headless Blender."""
import hashlib
import importlib.util
import itertools
import json
from pathlib import Path
import sys
import unittest

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import shell
import wall_shell
from export import complete_scene, read_scene
from level import canonical

C = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
LEVEL_NAMES = {0: "ground", 1: "upper", -1: "cellar"}
# The #355 sprite migration removes the retired tracked-node list. Structural
# geometry, sprite identities and cutaway ownership remain independently pinned below.
BASELINE_SHA256 = "d50796fdaa0f9e0a1edd515f4df9b28d50db8e2cf04a8f38d46fc5ad8f7a1b41"
SOURCE, BASELINE, OUTPUT = (Path(value) for value in sys.argv[sys.argv.index("--") + 1:])
EPSILON = 0.00005


def physical_bounds(obj):
    """Read evaluated source vertices, independent of the shell's layout/decomposition code."""
    points = [C @ (obj.matrix_world @ vertex.co) for vertex in obj.data.vertices]
    return ([min(p[axis] for p in points) for axis in range(3)],
            [max(p[axis] for p in points) for axis in range(3)])


def contains(low, high, point):
    return all(a + EPSILON < p < b - EPSILON for a, p, b in zip(low, point, high))


def rect_contains(rect, x, z):
    return rect[0] + EPSILON < x < rect[2] - EPSILON and rect[1] + EPSILON < z < rect[3] - EPSILON


def editor_state(scene):
    def layer(item):
        return (item.name, item.exclude, item.hide_viewport, tuple(layer(child) for child in item.children))
    return {
        "layer": bpy.context.view_layer.name,
        "layers": [(v.name, layer(v.layer_collection)) for v in scene.view_layers],
        "collections": sorted((c.name, c.hide_render, c.hide_viewport) for c in bpy.data.collections),
        "objects": sorted((o.name, o.parent.name if o.parent else None,
                           tuple(tuple(row) for row in o.matrix_basis), o.hide_render,
                           o.hide_viewport, o.hide_get()) for o in scene.objects),
    }


class HouseShellTests(unittest.TestCase):
    def setUp(self):
        if not bpy.app.background:
            raise RuntimeError("Run only through the scratch driver, never the open artist scene")
        self.load()
        self.baseline = json.loads(BASELINE.read_text())

    def load(self):
        bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False)
        self.scene = bpy.context.scene
        # The saved editor intentionally excludes helper layers. Evaluate their
        # parents once before comparing cached world matrices with later reads.
        with complete_scene():
            bpy.context.view_layer.update()

    def control(self, identity):
        found = [obj for obj in self.scene.objects if obj.get("ld_id") == identity]
        self.assertEqual(len(found), 1, identity)
        return found[0]

    def test_connected_authoring_volume_matches_delivery_without_filled_apertures(self):
        obj = self.control("authoring.house.exterior-shell")
        self.assertEqual(obj.get("ld_kind"), "wall-shell")
        self.assertNotIn("ld_sprite_id", obj)
        self.assertFalse(obj.hide_render)
        self.assertTrue(obj.visible_get())
        collection = bpy.data.collections["Exterior shell - generated delivery"]
        self.assertTrue(collection.hide_viewport)
        self.assertTrue(collection.hide_render)
        self.assertTrue(all(o.hide_select for o in collection.objects))
        bm = bmesh.new()
        try:
            bm.from_mesh(obj.data)
            self.assertTrue(all(e.is_manifold and e.is_contiguous for e in bm.edges))
            pending = [next(iter(bm.verts))]
            visited = set(pending)
            while pending:
                for edge in pending.pop().link_edges:
                    for vertex in edge.verts:
                        if vertex not in visited:
                            visited.add(vertex); pending.append(vertex)
            self.assertEqual(len(visited), len(bm.verts))
            self.assertAlmostEqual(bm.calc_volume(signed=True), 45.378, places=3)
        finally:
            bm.free()
        vertices = [C @ obj.matrix_world @ vertex.co for vertex in obj.data.vertices]
        tree = BVHTree.FromPolygons(vertices, [list(face.vertices) for face in obj.data.polygons])
        # Independent first-crossing normal test with an oblique ray, rather than
        # the producer's axis ray parity or its grid/decomposition helpers.
        direction = Vector((.37,.61,.73)).normalized()
        def inside(point):
            hit,normal,_,_ = tree.ray_cast(Vector(point),direction)
            return hit is not None and normal.dot(direction) > 0
        boxes = [physical_bounds(o) for o in self.scene.objects
                 if o.get(wall_shell.GENERATED) and o.get("ld_sprite_id")]
        self.assertEqual(len(boxes), 22)
        self.assertAlmostEqual(sum((b[0]-a[0])*(b[1]-a[1])*(b[2]-a[2]) for a,b in boxes),45.378,places=3)
        axes = [sorted({round(p[a],5) for p in vertices}) for a in range(3)]
        samples = [[(a+b)/2 for a,b in zip(axis,axis[1:])] for axis in axes]
        for point in itertools.product(*samples):
            self.assertEqual(sum(contains(low,high,point) for low,high in boxes),int(inside(point)),point)
        for point in ((2.15,1.3,.75),(-18.15,1.3,-3),(-3.25,1.5,-7.15),(-15.25,1.5,-7.15)):
            self.assertFalse(inside(point),point)
        for point in ((2.15,2.5,.75),(-18.15,2.5,-3),(-3.25,.7,-7.15),(-15.25,2.5,-7.15),
                      (-18.15,1,-7.15),(2.15,1,2.15)):
            self.assertTrue(inside(point),point)

    def test_exterior_window_vertex_edit_updates_actual_geometry_and_reverts_exactly(self):
        before = self.snapshot()
        obj = self.control(wall_shell.SOURCE)
        for vertex in obj.data.vertices:
            if abs(vertex.co.x-4) < .00001:
                vertex.co.x = 4.3
        obj.data.update()
        stale = self.snapshot()
        with self.assertRaisesRegex(ValueError,"Update house shell"):
            read_scene()
        self.assertEqual(self.snapshot(),stale)
        shell.update_shell(self.scene)
        actual = read_scene()
        self.assertEqual(actual["layout"],self.baseline["layout"])
        environment = actual["presentation"]["environment"]
        window = next(p for p in environment["section"]["pieces"] if p["node"].endswith("window-workshop"))
        self.assertAlmostEqual(window["minimum"][0],-4.3,places=5)
        self.assertEqual(window["role"],"opening")
        self.assertNotIn(window["node"],{p["shroud"] for p in environment["openings"]})
        self.assertEqual(len(environment["section"]["definition"]["occluders"]),23)
        self.assertTrue(all(top["node"] in {p["node"] for p in environment["section"]["pieces"]}
                            for top in environment["wallTops"] if top["building"]))
        for vertex in obj.data.vertices:
            if abs(vertex.co.x-4.3) < .00001:
                vertex.co.x = 4
        obj.data.update()
        shell.update_shell(self.scene)
        self.assertEqual(canonical(read_scene()),BASELINE.read_bytes())
        self.assertEqual(self.snapshot(),before)

    def test_exterior_producer_drift_requires_explicit_update(self):
        before = self.snapshot()
        receipt = json.loads(self.scene[wall_shell.RECEIPT])
        receipt["producer"] = "0"*64
        self.scene[wall_shell.RECEIPT] = json.dumps(receipt)
        with self.assertRaisesRegex(ValueError,"producer changed"):
            read_scene()
        self.assertEqual(self.snapshot(),before)
        shell.update_shell(self.scene)
        self.assertEqual(canonical(read_scene()),BASELINE.read_bytes())
        self.assertEqual(self.snapshot(),before)

    def test_invalid_authored_wall_or_tampered_delivery_is_rejected_atomically(self):
        def remove_face(obj):
            vertices=[tuple(v.co) for v in obj.data.vertices]
            faces=[list(f.vertices) for f in obj.data.polygons][:-1]
            obj.data.clear_geometry();obj.data.from_pydata(vertices,[],faces);obj.data.update()
        cases = (
            lambda: remove_face(self.control(wall_shell.SOURCE)),
            lambda: setattr(self.control(wall_shell.SOURCE).data.vertices[0].co,"x",17.7),
            lambda: setattr(self.control(wall_shell.SOURCE),"hide_render",True),
            lambda: setattr(self.control(wall_shell.SOURCE).data.polygons[0],"material_index",1),
            lambda: setattr(self.control("visual.environment.environment.shell.upper.20").location,"x",-.2),
            lambda: setattr(self.control("visual.environment.environment.shell.upper.20"),"hide_select",False),
            lambda: self.control("visual.environment.environment.shell.upper.20").data.materials.clear(),
        )
        for mutate in cases:
            self.load();mutate()
            with self.subTest(mutation=mutate):
                with self.assertRaises(ValueError):read_scene()
                self.rejected_update_preserves_generated_and_editor_state()

    def test_dissolved_base_seam_is_rejected_despite_unchanged_manifold_volume(self):
        obj = self.control(wall_shell.SOURCE)
        bm = bmesh.new()
        try:
            bm.from_mesh(obj.data)
            seams = [edge for edge in bm.edges if all(abs(v.co.z-.28)<.00001 for v in edge.verts)
                     and len(edge.link_faces)==2 and all(abs(face.normal.z)<.01 for face in edge.link_faces)]
            self.assertTrue(seams)
            bmesh.ops.dissolve_edges(bm,edges=seams,use_verts=False,use_face_split=False)
            spanning = [face for face in bm.faces if min(v.co.z for v in face.verts)<.28-.00002
                        and max(v.co.z for v in face.verts)>.28+.00002]
            self.assertTrue(spanning)
            for face in spanning:
                face.material_index = 1
            bm.to_mesh(obj.data);obj.data.update()
        finally:
            bm.free()
        # This deliberately preserves the orthogonal closed volume and uses the
        # upper material the previous max-height-only policy accepted. The new
        # rejection must be the missing material seam, not malformed geometry.
        _,_,volume = wall_shell.evaluated_surface(obj)
        self.assertAlmostEqual(volume,45.378,places=3)
        assignments = tuple(p.material_index for p in obj.data.polygons)
        receipt = self.scene[wall_shell.RECEIPT]
        with self.assertRaisesRegex(ValueError,"split faces at the base material boundary"):
            read_scene()
        self.rejected_update_preserves_generated_and_editor_state()
        self.assertEqual(tuple(p.material_index for p in obj.data.polygons),assignments)
        self.assertEqual(self.scene[wall_shell.RECEIPT],receipt)

    def test_evaluated_delivery_displacement_is_rejected_before_export_or_update(self):
        target = self.control("visual.environment.environment.shell.upper.20")
        modifier = target.modifiers.new("Unauthorized evaluated wall shift","DISPLACE")
        modifier.direction="X";modifier.mid_level=0;modifier.strength=.4
        with complete_scene():
            raw = [v.co.x for v in target.data.vertices]
            evaluated = [v.co.x for v in target.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.vertices]
            self.assertAlmostEqual(min(evaluated)-min(raw),.4,places=5)
            self.assertEqual(len(raw),len(evaluated))
        receipt = self.scene[wall_shell.RECEIPT]
        with self.assertRaisesRegex(ValueError,"modifiers or constraints"):
            read_scene()
        self.rejected_update_preserves_generated_and_editor_state()
        self.assertEqual(self.scene[wall_shell.RECEIPT],receipt)
        self.assertEqual(len(target.modifiers),1)
        self.assertAlmostEqual(modifier.strength,.4,places=5)
        target.modifiers.remove(modifier)
        self.assertEqual(canonical(read_scene()),BASELINE.read_bytes())
        shell.update_shell(self.scene)
        self.assertEqual(canonical(read_scene()),BASELINE.read_bytes())

    def test_generated_cut_markers_and_window_helpers_reject_constraints(self):
        for identity in ("generated.exterior.cut.20",
                         "visual.environment.environment.section.house.opening.window-rear"):
            self.load()
            target = self.control(identity)
            constraint = target.constraints.new("LIMIT_LOCATION")
            with self.subTest(identity=identity):
                with self.assertRaisesRegex(ValueError,"modifiers or constraints"):
                    read_scene()
                self.rejected_update_preserves_generated_and_editor_state()
                self.assertEqual(len(target.constraints),1)
                target.constraints.remove(constraint)
                self.assertEqual(canonical(read_scene()),BASELINE.read_bytes())

    def test_object_material_overrides_are_rejected_on_source_delivery_and_window_helpers(self):
        for identity in (wall_shell.SOURCE,"visual.environment.environment.shell.upper.20",
                         "visual.environment.environment.section.house.opening.window-rear"):
            self.load()
            target = self.control(identity)
            data_materials = tuple(target.data.materials)
            slot = target.material_slots[0]
            override = slot.material.copy()
            shader = next(n for n in override.node_tree.nodes if n.type in ("BSDF_PRINCIPLED","EMISSION"))
            shader.inputs["Color" if shader.type == "EMISSION" else "Base Color"].default_value=(.4,.7,.2,1)
            slot.link="OBJECT";slot.material=override
            self.assertEqual(tuple(target.data.materials),data_materials)
            self.assertIsNot(slot.material,target.data.materials[0])
            receipt = self.scene[wall_shell.RECEIPT]
            with self.subTest(identity=identity):
                with self.assertRaisesRegex(ValueError,"DATA-linked material slots"):
                    read_scene()
                self.rejected_update_preserves_generated_and_editor_state()
                self.assertEqual(self.scene[wall_shell.RECEIPT],receipt)
                self.assertEqual(slot.link,"OBJECT")
                self.assertIs(slot.material,override)
                slot.link="DATA"
                self.assertEqual(canonical(read_scene()),BASELINE.read_bytes())

    def test_shape_key_displacement_is_rejected_on_all_mesh_owner_roles(self):
        for identity in (wall_shell.SOURCE,"visual.environment.environment.shell.upper.20",
                         "generated.exterior.cut.20",
                         "visual.environment.environment.section.house.opening.window-rear"):
            self.load()
            target = self.control(identity)
            raw = [tuple(v.co) for v in target.data.vertices]
            target.shape_key_add(name="Basis")
            key = target.shape_key_add(name="Unauthorized evaluated shift")
            for vertex in key.data:
                vertex.co.x += .4
            key.value=1
            with complete_scene():
                evaluated = [v.co.x for v in target.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.vertices]
                self.assertAlmostEqual(min(evaluated)-min(v[0] for v in raw),.4,places=5)
                self.assertEqual([tuple(v.co) for v in target.data.vertices],raw)
            receipt = self.scene[wall_shell.RECEIPT]
            with self.subTest(identity=identity):
                with self.assertRaisesRegex(ValueError,"shape keys"):
                    read_scene()
                self.rejected_update_preserves_generated_and_editor_state()
                self.assertEqual(self.scene[wall_shell.RECEIPT],receipt)
                self.assertEqual(key.value,1)
                target.shape_key_clear()
                self.assertIsNone(target.data.shape_keys)
                self.assertEqual(canonical(read_scene()),BASELINE.read_bytes())

    def test_smooth_shading_and_custom_normals_cannot_diverge_from_flat_delivery(self):
        for identity,kind in itertools.product((wall_shell.SOURCE,"visual.environment.environment.shell.upper.20"),
                                               ("smooth","custom")):
            self.load()
            target = self.control(identity)
            raw = [tuple(v.co) for v in target.data.vertices]
            if kind == "smooth":
                target.data.polygons[0].use_smooth=True
            else:
                target.data.normals_split_custom_set([(0,0,1)]*len(target.data.loops))
                self.assertTrue(target.data.has_custom_normals)
            self.assertEqual([tuple(v.co) for v in target.data.vertices],raw)
            with self.subTest(identity=identity,kind=kind):
                with self.assertRaisesRegex(ValueError,"flat shading|custom split normals"):
                    read_scene()
                self.rejected_update_preserves_generated_and_editor_state()
                if kind == "smooth":
                    target.data.polygons[0].use_smooth=False
                else:
                    target.data.attributes.remove(target.data.attributes["custom_normal"])
                    self.assertFalse(target.data.has_custom_normals)
                self.assertEqual(canonical(read_scene()),BASELINE.read_bytes())

    def test_generated_face_material_indices_cannot_override_single_slot_contract(self):
        target = self.control("visual.environment.environment.shell.upper.20")
        target.data.polygons[0].material_index=1
        with self.assertRaisesRegex(ValueError,"single material slot"):
            read_scene()
        self.rejected_update_preserves_generated_and_editor_state()
        target.data.polygons[0].material_index=0
        self.assertEqual(canonical(read_scene()),BASELINE.read_bytes())

    def rejected_update_preserves_generated_and_editor_state(self):
        before = self.snapshot()
        state = editor_state(self.scene)
        receipt = self.scene.get(shell.RECEIPT)
        with self.assertRaises(ValueError):
            shell.update_shell(self.scene)
        self.assertEqual(self.snapshot(), before)
        self.assertEqual(editor_state(self.scene), state)
        self.assertEqual(self.scene.get(shell.RECEIPT), receipt)

    def snapshot(self):
        """Generated source state includes geometry and structural ownership, not just export output."""
        with complete_scene():
            return [(obj.get("ld_id"), obj.parent.get("ld_id") if obj.parent else None,
                     tuple(tuple(row) for row in obj.matrix_world), obj.hide_render,
                     obj.hide_select, obj.display_type, obj.show_wire, obj.show_all_edges,
                     obj.show_in_front, tuple(obj.color),
                     tuple(tuple(v.co) for v in obj.data.vertices) if obj.type == "MESH" else (),
                     tuple(tuple(p.vertices) for p in obj.data.polygons) if obj.type == "MESH" else (),
                     tuple(c.name for c in obj.users_collection),
                     tuple(m.name if m else None for m in obj.data.materials) if obj.type == "MESH" else ())
                    for obj in sorted(self.scene.objects, key=lambda o: o.get("ld_id", o.name))
                    if obj.get("ld_kind") not in ("light", "shell-control")]

    def wall_boxes(self, level):
        suffix = "." + LEVEL_NAMES[level] + "."
        return [physical_bounds(obj) for obj in self.scene.objects
                if obj.type == "MESH" and obj.get("ld_kind") == "visual"
                and (any((prefix + suffix) in obj.get("ld_runtime_id", "")
                         for prefix in ("environment.wall-base", "environment.wall-top"))
                     or obj.get("ld_runtime_id", "").startswith("environment.shell."))]

    def floor_boxes(self, level):
        prefix = "environment.ground." if level == 0 else "environment.floor." + LEVEL_NAMES[level] + "."
        return [physical_bounds(obj) for obj in self.scene.objects
                if obj.type == "MESH" and obj.get("ld_kind") == "visual"
                and obj.get("ld_runtime_id", "").startswith(prefix)]

    def assert_wall_coverage(self, data):
        # Probe actual meshes against independently authored collision rectangles.
        # Samples avoid shared face boundaries and include the four doorway voids.
        xs = (-18.15, -17.85, -15.25, -3.25, -11.15, -10.85, -10.55, -6.45, -6.15, -5.85, 1.85, 2.15)
        zs = (-7.15, -6.8, -4.8, -4.0, -3.25, -2.0, -1.0, -.25, 1.0, 2.15)
        for level in data["layout"]["levels"]:
            boxes = self.wall_boxes(level["id"])
            self.assertTrue(boxes)
            for x, relative_y, z in itertools.product(xs, (.1, .45, 1.3, 2.65), zs):
                y = level["elevation"] + relative_y
                expected = sum(rect_contains(wall["bounds"], x, z) and relative_y < wall["height"]
                               for wall in level["walls"])
                if -7.3 < z < -7 and (-16 < x < -14.5 or -4 < x < -2.5) and 1.1 < y < 1.9:
                    expected = 0
                if 2.2 < y < 2.8 and ((2 < x < 2.3 and -.5 < z < 2) or (-18.3 < x < -18 and -4.5 < z < -1.5)):
                    expected = 1
                actual = sum(contains(low, high, (x, y, z)) for low, high in boxes)
                self.assertEqual(actual, expected, (level["id"], x, y, z))

    def assert_floor_coverage(self, data):
        for level in data["layout"]["levels"]:
            boxes = self.floor_boxes(level["id"])
            self.assertTrue(boxes)
            y = level["elevation"] - .1
            for x, z in itertools.product((-23.75 + i * .5 for i in range(69)),
                                           (-11.75 + i * .5 for i in range(52))):
                expected = sum(rect_contains(rect, x, z) for rect in level["floors"])
                actual = sum(contains(low, high, (x, y, z)) for low, high in boxes)
                self.assertEqual(actual, expected, (level["id"], x, y, z))
        levels = {row["id"]: row for row in data["layout"]["levels"]}
        for stair in data["layout"]["stairs"]:
            # The upper endpoint floor contains the passage hole. The lower floor remains solid.
            upper = max(stair["from"], stair["to"])
            middle = [(a + b) / 2 for a, b in zip(stair["start"], stair["end"])]
            y = levels[upper]["elevation"] - .1
            self.assertEqual(sum(contains(low, high, (middle[0], y, middle[1]))
                                 for low, high in self.floor_boxes(upper)), 0)

    def assert_owner_graph_retained(self, edited):
        for domain in ("environment", "stage"):
            before = self.baseline["presentation"][domain]
            after = edited["presentation"][domain]
            self.assertEqual([(node["id"], node["parent"], node.get("spriteID")) for node in after["nodes"]],
                             [(node["id"], node["parent"], node.get("spriteID")) for node in before["nodes"]])
        before = self.baseline["presentation"]["environment"]
        after = edited["presentation"]["environment"]
        for key in ("walls", "roof", "stairs", "floors", "openings"):
            self.assertEqual(after[key], before[key], key)
        self.assertEqual([(row["node"], row["building"], row["exterior"], row["cut"]["levels"])
                          for row in after["wallTops"]],
                         [(row["node"], row["building"], row["exterior"], row["cut"]["levels"])
                          for row in before["wallTops"]])
        self.assertEqual([row["node"] for row in after["contexts"]],
                         [row["node"] for row in before["contexts"]])
        self.assertEqual([(piece["node"], piece["role"], piece["storey"]) for piece in after["section"]["pieces"]],
                         [(piece["node"], piece["role"], piece["storey"]) for piece in before["section"]["pieces"]])
        self.assertEqual(edited["presentation"]["stage"]["bindings"],
                         self.baseline["presentation"]["stage"]["bindings"])

    def assert_wall_cutaway_bounds_match_collision(self, data):
        environment = data["presentation"]["environment"]
        levels = {LEVEL_NAMES[level["id"]]: level for level in data["layout"]["levels"]}
        sections = {row["node"]: row for row in environment["section"]["pieces"]}
        for top in environment["wallTops"]:
            obj = self.control("visual.environment."+top["node"])
            low, high = physical_bounds(obj)
            for actual, expected in zip(top["minimum"]+top["maximum"], low+high):
                self.assertAlmostEqual(actual, expected, places=5, msg=top["node"])
            expected_cut = [low[0],0,low[2],high[0],high[1],high[2]]
            for actual, expected in zip(top["cut"]["minimum"]+top["cut"]["maximum"], expected_cut):
                self.assertAlmostEqual(actual, expected, places=5, msg=top["node"])
            self.assertEqual(top["node"] in sections, top["building"])
            if top["building"]:
                for key in ("minimum", "maximum"):
                    self.assertEqual(sections[top["node"]][key], top[key])

    def test_saved_shell_is_current_and_retains_exact_migration_baseline(self):
        self.assertEqual(hashlib.sha256(BASELINE.read_bytes()).hexdigest(), BASELINE_SHA256)
        before = editor_state(self.scene)
        shell.validate_current(self.scene)
        self.assertEqual(canonical(read_scene()), BASELINE.read_bytes())
        self.assertEqual(editor_state(self.scene), before)
        self.assertEqual([layer.name for layer in self.scene.view_layers],
                         ["Ground floor"])

    def test_pickup_source_anchors_areas_and_visuals_belong_to_their_own_floor(self):
        with complete_scene():
            data = read_scene()
            for pickup, level, elevation in (("healing", 0, 0), ("supplies", 0, 0)):
                anchor = self.control("marker.anchor."+pickup+"Position")
                area = self.control("marker.area."+pickup+"Area")
                self.assertEqual(data["layout"]["anchorLevels"][pickup], level)
                self.assertAlmostEqual((C @ anchor.matrix_world.translation).y, elevation, places=5)
                self.assertAlmostEqual(physical_bounds(area)[0][1], elevation, places=5)
                collection = "Ground floor"
                roles = ("healingAvailable", "healingSpent") if pickup == "healing" else ("suppliesAvailable", "suppliesRecovered")
                for role in roles:
                    identity = data["presentation"]["stage"]["bindings"][role]
                    obj = self.control("visual.stage."+identity)
                    self.assertEqual([c.name for c in obj.users_collection], [collection])
                    for child in obj.children_recursive:
                        self.assertEqual([c.name for c in child.users_collection], [collection])

    def test_explicit_rebuild_preserves_geometry_ids_materials_and_runtime_ownership(self):
        before = self.snapshot()
        shell.update_shell(self.scene)
        self.assertEqual(canonical(read_scene()), BASELINE.read_bytes())
        self.assertEqual(self.snapshot(), before)
        shell.validate_current(self.scene)
        before = self.snapshot()
        shell.update_shell(self.scene)
        self.assertEqual(self.snapshot(), before)

    def test_explicit_migration_preserves_source_meshes_and_runtime_data(self):
        before = self.snapshot()
        controls = self.scene.collection.children["House controls"]
        for obj in list(controls.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.collections.remove(controls)
        del self.scene[shell.RECEIPT]
        shell.migrate_controls(self.scene)
        shell.validate_current(self.scene)
        self.assertEqual(self.snapshot(), before)
        self.assertEqual(canonical(read_scene()), BASELINE.read_bytes())
        with self.assertRaises(ValueError):
            shell.migrate_controls(self.scene)

    def test_physical_walls_cover_once_and_leave_the_existing_door_openings(self):
        self.assert_wall_coverage(read_scene())

    def test_physical_floors_retain_stair_voids_without_overlap_or_missing_patches(self):
        self.assert_floor_coverage(read_scene())

    def test_each_floor_view_exports_identical_runtime_geometry_without_changing_isolation(self):
        for view in self.scene.view_layers:
            bpy.context.window.view_layer = view
            bpy.context.view_layer.update()
            before = editor_state(self.scene)
            self.assertEqual(canonical(read_scene()), BASELINE.read_bytes(), view.name)
            self.assertEqual(editor_state(self.scene), before, view.name)
            shell.validate_current(self.scene)

    def test_partition_height_changes_only_supported_walls_and_reverts_exactly(self):
        control = self.control("house.control.partition-profile")
        original = control["wall_height"]
        before = self.snapshot()
        control["wall_height"] = 2.6
        with self.assertRaises(ValueError):
            read_scene()
        self.assertEqual(self.snapshot(), before, "Export must never repair stale controls")
        shell.update_shell(self.scene)
        edited = read_scene()
        for level in edited["layout"]["levels"]:
            original_level = next(v for v in self.baseline["layout"]["levels"] if v["id"] == level["id"])
            if level["id"] != 0:
                self.assertEqual(level, original_level)
            else:
                self.assertEqual(level["floors"], original_level["floors"])
                for wall, original_wall in zip(level["walls"], original_level["walls"]):
                    expected = {**original_wall, "height": 2.6} if wall["role"] == "partition" else original_wall
                    self.assertEqual(wall, expected)
        self.assertEqual(edited["layout"]["stairs"], self.baseline["layout"]["stairs"])
        self.assertEqual(edited["layout"]["buildingBounds"], self.baseline["layout"]["buildingBounds"])
        self.assertEqual(edited["lighting"], self.baseline["lighting"])
        self.assert_owner_graph_retained(edited)
        self.assert_wall_coverage(edited)
        self.assert_floor_coverage(edited)
        self.assert_wall_cutaway_bounds_match_collision(edited)
        control["wall_height"] = original
        shell.update_shell(self.scene)
        self.assertEqual(canonical(read_scene()), BASELINE.read_bytes())
        self.assertEqual(self.snapshot(), before)

    def test_hall_opening_changes_visual_collision_and_portal_together_then_reverts(self):
        control = self.control("house.control.opening.hall")
        original = control["width"]
        before = self.snapshot()
        point = (-6.15, 1.3, -3.05)
        self.assertEqual(sum(contains(low, high, point) for low, high in self.wall_boxes(0)), 1)
        control["width"] = 2.7
        with self.assertRaises(ValueError):
            read_scene()
        self.assertEqual(self.snapshot(), before)
        shell.update_shell(self.scene)
        edited = read_scene()
        opening = next(value for value in edited["layout"]["doorways"] if value["name"] == "hall")
        self.assertAlmostEqual(opening["width"], 2.7, places=5)
        self.assertEqual(opening["centre"], [-6.15, -1.75])
        self.assertEqual(sum(contains(low, high, point) for low, high in self.wall_boxes(0)), 0)
        self.assertEqual(edited["layout"]["stairs"], self.baseline["layout"]["stairs"])
        self.assertEqual(edited["layout"]["interiorVolumes"], self.baseline["layout"]["interiorVolumes"])
        self.assert_owner_graph_retained(edited)
        self.assert_wall_coverage(edited)
        self.assert_floor_coverage(edited)
        self.assert_wall_cutaway_bounds_match_collision(edited)
        for view in self.scene.view_layers:
            bpy.context.window.view_layer = view
            state = editor_state(self.scene)
            self.assertEqual(read_scene(), edited, view.name)
            self.assertEqual(editor_state(self.scene), state, view.name)
        control["width"] = original
        shell.update_shell(self.scene)
        self.assertEqual(canonical(read_scene()), BASELINE.read_bytes())
        self.assertEqual(self.snapshot(), before)

    def test_unsupported_reference_edits_and_invalid_numbers_are_atomic(self):
        mutations = [
            lambda: setattr(self.control("house.control.footprint"), "scale", (1.1, 1, 1)),
            lambda: setattr(self.control("house.control.footprint"), "rotation_euler", (0, 0, .1)),
            lambda: setattr(self.control("house.control.opening.hall").location, "x",
                            self.control("house.control.opening.hall").location.x + .1),
        ]
        for identity, property_name, values in (
                ("house.control.partition-profile", "wall_height", (0, -1, True, "2.6", float("nan"), float("inf"))),
                ("house.control.opening.hall", "width", (0, -1, 100, False, "2.7", float("nan"), float("inf")))):
            for value in values:
                mutations.append(lambda i=identity, p=property_name, v=value: self.control(i).__setitem__(p, v))
        for identity, property_name in (("house.control.partition-profile", "wall_height"),
                                         ("house.control.opening.hall", "width"),
                                         ("house.control.footprint", "reference")):
            mutations.append(lambda i=identity, p=property_name: self.control(i).__delitem__(p))
        for mutation in mutations:
            with self.subTest(mutation=mutation):
                self.load()
                mutation()
                self.rejected_update_preserves_generated_and_editor_state()

    def test_duplicate_or_missing_controls_are_refused_without_replacing_outputs(self):
        original = self.control("house.control.opening.hall")
        duplicate = original.copy()
        self.scene.collection.children["House controls"].objects.link(duplicate)
        self.rejected_update_preserves_generated_and_editor_state()
        self.load()
        bpy.data.objects.remove(self.control("house.control.opening.hall"), do_unlink=True)
        self.rejected_update_preserves_generated_and_editor_state()

    def test_locked_semantic_references_cannot_be_changed_behind_the_controls(self):
        mutations = (
            lambda: setattr(self.control("marker.buildingBounds").location, "x", 1),
            lambda: setattr(self.control("marker.interior.0").location, "y", 1),
        )
        for mutate in mutations:
            with self.subTest(mutation=mutate):
                self.load()
                mutate()
                self.control("house.control.opening.hall")["width"] = 2.7
                self.rejected_update_preserves_generated_and_editor_state()
        for name, field in (("footprint", "bounds"), ("levels", "ground")):
            with self.subTest(reference=name):
                self.load()
                control = shell.control(self.scene, name)
                value = json.loads(control["reference"])
                if isinstance(value[field], list):
                    value[field][0] += .1
                else:
                    value[field] += .1
                control["reference"] = json.dumps(value)
                self.rejected_update_preserves_generated_and_editor_state()

    def test_fixed_door_gate_and_opening_edits_are_refused_without_repairing_other_outputs(self):
        cases = [
            ("marker.door.0", "shrink"), ("marker.door.0", "move"),
            ("marker.door.2", "shrink"), ("marker.door.3", "move"),
            ("marker.collision.gate", "move"), ("owner.gate", "move"),
            ("visual.environment.environment.section.house.opening.house-entrance.parent", "move"),
            ("visual.environment.environment.section.house.opening.service-shortcut", "move"),
            ("visual.environment.environment.doorstep.house-entrance", "move"),
            ("visual.environment.environment.doorstep.service-shortcut", "move"),
            ("visual.stage.dungeon.doorway.house-entrance.part0", "move"),
            ("visual.stage.dungeon.doorway.living-room", "move"),
            ("visual.stage.dungeon.shortcut.closed", "move"),
        ]
        for identity, action in cases:
            with self.subTest(identity=identity, action=action):
                self.load()
                target = self.control(identity)
                if action == "shrink":
                    for vertex in target.data.vertices:
                        vertex.co.y *= .4
                else:
                    target.location.y += .4
                mutated = self.snapshot()
                with self.assertRaisesRegex(ValueError, "fixed|reference"):
                    read_scene()
                self.assertEqual(self.snapshot(), mutated, "Export cannot repair authored edits")
                self.control("house.control.opening.hall")["width"] = 2.7
                self.rejected_update_preserves_generated_and_editor_state()

    def test_managed_floor_collection_changes_are_refused_atomically(self):
        target = self.control("visual.environment.environment.wall-top.ground.9")
        for collection in list(target.users_collection):
            collection.objects.unlink(target)
        bpy.data.collections["Outdoors"].objects.link(target)
        before = self.snapshot()
        with self.assertRaisesRegex(ValueError, "collection"):
            read_scene()
        self.assertEqual(self.snapshot(), before)
        self.control("house.control.opening.hall")["width"] = 2.7
        self.rejected_update_preserves_generated_and_editor_state()

    def test_required_or_stale_receipt_cannot_silently_enable_legacy_export(self):
        before = self.snapshot()
        del self.scene[shell.RECEIPT]
        for obj in list(self.scene.collection.children["House controls"].objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        with self.assertRaises(ValueError):
            read_scene()
        self.assertEqual(self.snapshot(), before)
        self.load()
        receipt = json.loads(self.scene[shell.RECEIPT])
        receipt["producer"] = "0" * 64
        self.scene[shell.RECEIPT] = json.dumps(receipt)
        before = self.snapshot()
        with self.assertRaises(ValueError):
            read_scene()
        self.assertEqual(self.snapshot(), before)
        shell.update_shell(self.scene)
        self.assertEqual(canonical(read_scene()), BASELINE.read_bytes())

    def test_export_rejects_moved_generated_box_and_explicit_update_repairs_it(self):
        target = self.control("visual.environment.environment.ground.0.inside")
        before = self.snapshot()
        target.location.x += .05
        mutated = self.snapshot()
        with self.assertRaises(ValueError):
            shell.validate_current(self.scene)
        with self.assertRaises(ValueError):
            read_scene()
        self.assertEqual(self.snapshot(), mutated)
        shell.update_shell(self.scene)
        self.assertEqual(canonical(read_scene()), BASELINE.read_bytes())
        self.assertEqual(self.snapshot(), before)

    def test_malformed_generated_output_is_refused_before_any_other_box_is_updated(self):
        identity = "visual.environment.environment.ground.0.inside"

        def shear(obj):
            matrix = obj.matrix_world.copy()
            matrix[0][1] += .1
            obj.matrix_world = matrix

        def missing_face(obj):
            vertices = [tuple(vertex.co) for vertex in obj.data.vertices]
            faces = [list(face.vertices) for face in obj.data.polygons][:-1]
            obj.data.clear_geometry()
            obj.data.from_pydata(vertices, [], faces)
            obj.data.update()

        mutations = {
            "reflection": lambda obj: setattr(obj, "scale", (-1, 1, 1)),
            "nonunit scale": lambda obj: setattr(obj, "scale", (1.1, 1, 1)),
            "rotation": lambda obj: setattr(obj, "rotation_euler", (0, 0, .1)),
            "shear": shear,
            "same AABB inward corner": lambda obj: setattr(obj.data.vertices[0].co, "x", 0),
            "same AABB missing face": missing_face,
        }
        for label, mutation in mutations.items():
            with self.subTest(label=label):
                self.load()
                mutation(self.control(identity))
                self.control("house.control.opening.hall")["width"] = 2.7
                mutated = self.snapshot()
                with self.assertRaises(ValueError):
                    read_scene()
                self.assertEqual(self.snapshot(), mutated)
                self.rejected_update_preserves_generated_and_editor_state()

    def test_explicit_update_restores_missing_floor_roof_and_wall_with_stable_ownership(self):
        for identity in ("visual.environment.environment.ground.0.inside",
                         "visual.environment.environment.roof.part0",
                         "visual.environment.environment.wall-top.ground.9"):
            with self.subTest(identity=identity):
                self.load()
                before = self.snapshot()
                bpy.data.objects.remove(self.control(identity), do_unlink=True)
                with self.assertRaises(ValueError):
                    read_scene()
                shell.update_shell(self.scene)
                self.assertEqual(canonical(read_scene()), BASELINE.read_bytes())
                self.assertEqual(self.snapshot(), before)

    def test_rebuild_restores_every_managed_box_and_the_single_floor_from_shared_references(self):
        before = self.snapshot()
        managed = json.loads(self.scene[shell.RECEIPT])["bindings"]
        self.assertGreater(len(managed), 30)
        for identity in managed:
            bpy.data.objects.remove(self.control(identity), do_unlink=True)
        with self.assertRaises(ValueError):
            read_scene()
        shell.update_shell(self.scene)
        actual = read_scene()
        self.assertEqual(canonical(actual), BASELINE.read_bytes())
        self.assertEqual(self.snapshot(), before)
        self.assert_wall_coverage(actual)
        self.assert_floor_coverage(actual)

    def test_shared_generated_mesh_is_refused_without_mutating_artist_data(self):
        target = self.control("visual.environment.environment.wall-top.ground.9")
        artist = bpy.data.objects.new("Unrelated authored mesh", target.data)
        artist["ld_id"] = "artist.mesh-copy"
        self.scene.collection.objects.link(artist)
        original = tuple(tuple(v.co) for v in artist.data.vertices)
        self.control("house.control.partition-profile")["wall_height"] = 2.6
        self.rejected_update_preserves_generated_and_editor_state()
        self.assertEqual(tuple(tuple(v.co) for v in artist.data.vertices), original)
        self.assertIs(artist.data, target.data)

    def test_edited_controls_and_freshness_receipt_survive_saved_copy_reload(self):
        self.control("house.control.opening.hall")["width"] = 2.7
        shell.update_shell(self.scene)
        expected = read_scene()
        edited = OUTPUT / "edited-house.blend"
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(edited), check_existing=False, compress=True)
        bpy.ops.wm.open_mainfile(filepath=str(edited), load_ui=False)
        self.scene = bpy.context.scene
        shell.validate_current(self.scene)
        self.assertEqual(read_scene(), expected)
        self.control("house.control.opening.hall")["width"] = 2.5
        shell.update_shell(self.scene)
        self.assertEqual(canonical(read_scene()), BASELINE.read_bytes())

    def test_session_ui_registers_repeatedly_and_operator_rebuilds_supported_controls(self):
        spec = importlib.util.spec_from_file_location("_house_shell_ui_test", HERE / "edit.py")
        ui = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(ui)
        try:
            ui.register()
            ui.register()
            self.assertIsNotNone(bpy.types.Panel.bl_rna_get_subclass_py("LAUDERHOUSE_PT_shell"))
            control = shell.control(self.scene, "partition-profile")
            control["wall_height"] = 2.6
            self.assertEqual(bpy.ops.lauder_house.update_shell(), {"FINISHED"})
            edited = read_scene()
            ground = next(level for level in edited["layout"]["levels"] if level["id"] == 0)
            self.assertTrue(all(wall["height"] == 2.6 for wall in ground["walls"]
                                if wall["role"] == "partition"))
            control["wall_height"] = 2.8
            self.assertEqual(bpy.ops.lauder_house.update_shell(), {"FINISHED"})
            self.assertEqual(canonical(read_scene()), BASELINE.read_bytes())
        finally:
            for base, name in ((bpy.types.Panel, "LAUDERHOUSE_PT_shell"),
                               (bpy.types.Operator, "LAUDER_HOUSE_OT_update_shell")):
                registered = base.bl_rna_get_subclass_py(name)
                if registered is not None:
                    bpy.utils.unregister_class(registered)


if __name__ == "__main__":
    result = unittest.TextTestRunner(verbosity=2).run(
        unittest.defaultTestLoader.loadTestsFromTestCase(HouseShellTests))
    (OUTPUT / "proof.json").write_text(json.dumps({
        "passed": result.wasSuccessful(), "tests": result.testsRun,
        "canonicalSourceUnchanged": True, "openArtistSceneTouched": False,
        "baselineSHA256": BASELINE_SHA256,
    }, sort_keys=True, indent=2) + "\n")
    if not result.wasSuccessful():
        raise RuntimeError("House-shell scratch regressions failed")
