"""Portable full-3D asset checks, plus opt-in saved-Blender authoring controls.

python3 tests/test_export.py
python3 tests/test_export.py --blender
"""

import hashlib
import json
import math
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets/buried-gate"
STUDY = ROOT / "blender/studies/desert-sanctum"
SOURCE = STUDY / "the-buried-gate.blend"
EXPORTER = STUDY / "export.py"
RUN_BLENDER = "--blender" in sys.argv
if RUN_BLENDER:
    sys.argv.remove("--blender")


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def obj_read(path):
    positions, colors, normals, triangles = [], [], [], []
    for line in Path(path).read_text().splitlines():
        words = line.split()
        if not words or words[0].startswith("#"):
            continue
        if words[0] == "v":
            if len(words) != 7:
                raise AssertionError("Vertices require position and linear RGB colour")
            positions.append(list(map(float, words[1:4])))
            colors.append(list(map(float, words[4:7])))
        elif words[0] == "vn":
            if len(words) != 4:
                raise AssertionError("Normals require three components")
            normals.append(list(map(float, words[1:])))
        elif words[0] == "f":
            triangles.append(words[1:])
        else:
            raise AssertionError(f"Unexpected OBJ directive {words[0]}")
    return positions, colors, normals, triangles


class ExportContract(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.package = json.loads((ASSETS / "level.json").read_text())

    def test_source_and_payload_receipts(self):
        self.assertEqual(self.package["version"], 5)
        self.assertEqual(self.package["generator"], "lauder-buried-gate-v5")
        source = self.package["source"]
        self.assertEqual(source["file"], SOURCE.relative_to(ROOT).as_posix())
        self.assertEqual(source["sha256"], sha(SOURCE))
        self.assertEqual(source["exporter_sha256"], sha(EXPORTER))
        self.assertEqual(source["actors_sha256"], sha(STUDY / "actors.py"))
        self.assertEqual(source["geometry_sha256"], sha(STUDY / "geometry.py"))
        self.assertEqual(source["catalog_sha256"], sha(ROOT / "blender/library/catalog.json"))
        self.assertTrue(source["blender"])
        for name, expected in self.package["files"].items():
            path = (ASSETS / name).resolve()
            self.assertTrue(path.is_relative_to(ASSETS.resolve()))
            self.assertEqual(expected, sha(path), name)
        actual = {str(p.relative_to(ASSETS)) for p in ASSETS.rglob("*")
                  if p.is_file() and p.name != "level.json"}
        self.assertEqual(set(self.package["files"]), actual)

    def test_perspective_framing(self):
        view = self.package["camera"]
        self.assertEqual(set(view), {"projection", "position", "target", "aspect", "vertical_fov"})
        self.assertEqual(view["projection"], "perspective")
        self.assertAlmostEqual(view["aspect"], 16 / 9, places=5)
        self.assertTrue(0 < view["vertical_fov"] < 180)
        self.assertGreater(view["position"][1], view["target"][1])
        self.assertGreater(view["position"][2], view["target"][2])

    def test_required_local_pose_coverage(self):
        for name in ("hero", "enemy"):
            frames = self.package["actors"][name]["frames"]
            actual = {(frame["clip"], frame["sample"]) for frame in frames}
            expected = {(clip, sample)
                        for clip, count in (("idle", 1), ("walk", 4), ("attack", 3), ("guard", 1))
                        for sample in range(count)}
            self.assertEqual(actual, expected)
            self.assertEqual(len(frames), len(expected))
            self.assertEqual(len({self.package["files"][f["mesh"]] for f in frames}), len(expected))
            for frame in frames:
                self.assertEqual(set(frame), {"clip", "sample", "mesh"})
                positions, colors, _, _ = obj_read(ASSETS / frame["mesh"])
                self.assertGreater(len(set(tuple(c) for c in colors)), 3)
                self.assertAlmostEqual(min(p[1] for p in positions), 0, places=6)
                # Include the trailing scarf and the full extension of the blade.
                self.assertLess(max(math.hypot(x, z) for x, _, z in positions), 2.3)
                self.assertGreater(max(y for _, y, _ in positions), 1.8)
                if frame["clip"] == "attack" and frame["sample"] == 1:
                    self.assertGreater(max(z for _, _, z in positions), 1.4)

    def test_mesh_normals_colours_and_winding(self):
        meshes = list((ASSETS / "actors").glob("*.obj"))
        self.assertEqual(len(meshes), 18)
        for path in meshes:
            self.check_obj(path)

    def check_obj(self, path):
        positions, colors, normals, faces = obj_read(path)
        self.assertTrue(faces)
        self.assertLessEqual(max(len(positions), len(normals), len(faces)), 65536)
        self.assertLessEqual(path.stat().st_size, 8 * 1024 * 1024)
        for position in positions:
            self.assertTrue(all(math.isfinite(v) and abs(v) <= 10000 for v in position))
        for color in colors:
            self.assertTrue(all(math.isfinite(v) and 0 <= v <= 1 for v in color))
        for normal in normals:
            # Blender evaluates normals in float32; preserve the authored
            # smooth normal rather than requiring double-precision output.
            self.assertAlmostEqual(sum(v * v for v in normal), 1, delta=1e-6)
        for face in faces:
            self.assertEqual(len(face), 3)
            corners = []
            face_normals = []
            for reference in face:
                v, normal = map(int, reference.split("//"))
                self.assertTrue(1 <= v <= len(positions))
                self.assertTrue(1 <= normal <= len(normals))
                corners.append(positions[v - 1])
                face_normals.append(normals[normal - 1])
            ab = [b - a for a, b in zip(corners[0], corners[1])]
            ac = [c - a for a, c in zip(corners[0], corners[2])]
            cross = (ab[1] * ac[2] - ab[2] * ac[1], ab[2] * ac[0] - ab[0] * ac[2],
                     ab[0] * ac[1] - ab[1] * ac[0])
            # Millimetre-scale scarf folds can be smaller than one square millimetre.
            self.assertGreater(sum(v * v for v in cross), 1e-20)
            self.assertTrue(all(sum(a * b for a, b in zip(cross, n)) > 0 for n in face_normals))

    def test_gate_is_open_at_body_height_between_traveller_and_sentry(self):
        vault = self.package["room_bounds"]
        center = (vault["min"][0] + vault["max"][0]) / 2
        threshold = vault["max"][-1]
        self.assertGreater(self.package["spawns"]["hero"][2], threshold)
        self.assertLess(self.package["spawns"]["enemy"][2], threshold)
        self.assertLess(self.package["goal"]["position"][2], threshold)
        self.assertEqual(self.package["exit"]["position"], self.package["spawns"]["hero"])
        colliders = self.package["colliders"]
        for z in (threshold - .25, threshold, threshold + .25):
            crossing = [c for c in colliders
                        if c["min"][0] < center + .28 and c["max"][0] > center - .28
                        and c["min"][2] < z + .28 and c["max"][2] > z - .28]
            self.assertTrue(crossing, "the passage should have an overhead arch")
            self.assertTrue(all(c["min"][1] > 2.16 for c in crossing))

    def test_scene_uses_portable_mesh_and_lighting_references(self):
        expected = {settings["environment"] for settings in self.package["lighting"].values()}
        self.assertEqual(set(self.package["actors"]), {"hero", "enemy"})
        entries = list(self.package["visuals"])
        for actor in self.package["actors"].values():
            entries.extend(actor["frames"])
            self.assertEqual(set(actor), {"frames"})
        for entry in entries:
            self.assertFalse({"capture", "texture", "heading"} & entry.keys())
            self.assertIn(Path(entry["mesh"]).suffix, {".obj", ".glb"})
            expected.add(entry["mesh"])
        self.assertEqual(expected, set(self.package["files"]))
        self.assertNotIn(str(ROOT), (ASSETS / "level.json").read_text())
        self.assertNotIn("geometry_only", self.package)

    @unittest.skipUnless(RUN_BLENDER, "use --blender for saved-source mutation controls")
    def test_saved_edits_change_pose_camera_and_collision_without_runtime(self):
        before_source = sha(SOURCE)
        with tempfile.TemporaryDirectory(prefix="lauder-export-test-") as directory:
            temp = Path(directory)
            edited = temp / "edited.blend"
            output = temp / "package"
            command = ["blender", "--background", "--factory-startup", "--disable-autoexec",
                       str(SOURCE), "--python-exit-code", "1", "--python", __file__,
                       "--", "--actor-controls", str(edited)]
            result = subprocess.run(command, capture_output=True, text=True, timeout=180)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            result = subprocess.run([ROOT / "scripts/export", "--source", edited, "--output", output],
                                    capture_output=True, text=True, timeout=300)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            changed = json.loads((output / "level.json").read_text())
            self.assertEqual(changed["source"]["sha256"], sha(edited))
            self.assertNotEqual(changed["source"]["sha256"], before_source)
            view = changed["camera"]
            # A 36 mm sensor fit horizontally to 16:9 has a 20.25 mm active height.
            expected_fov = math.degrees(2 * math.atan(20.25 / (2 * 37)))
            self.assertAlmostEqual(view["vertical_fov"], expected_fov, places=4)
            for field in ("position", "target"):
                self.assertAlmostEqual(view[field][0] - self.package["camera"][field][0], .5, places=4)
            self.assertAlmostEqual(changed["spawns"]["hero"][0] - self.package["spawns"]["hero"][0], .25)
            old = next(c for c in self.package["colliders"] if c["id"] == "East hearth")
            new = next(c for c in changed["colliders"] if c["id"] == "East hearth")
            for corner in ("min", "max"):
                self.assertAlmostEqual(new[corner][0] - old[corner][0], .3, places=5)
                self.assertEqual(new[corner][1:], old[corner][1:])
            self.check_obj(temp / "mirrored/actors/hero-idle-0.obj")
            for pose in self.package["actors"]["hero"]["frames"]:
                relative = pose["mesh"]
                self.assertEqual(sha(output / relative), sha(temp / "edited" / relative))
        self.assertEqual(before_source, sha(SOURCE))


def actor_controls(edited):
    """Run in Blender. Save only a temporary copy with deliberately edited poses."""
    import bpy

    sys.path.insert(0, str(STUDY))
    import actors

    scene = bpy.context.scene
    assert not bpy.data.libraries
    for image in bpy.data.images:
        assert not image.filepath or (image.filepath.startswith("//") and image.packed_file)
    for screen in bpy.data.screens:
        for area in screen.areas:
            for space in area.spaces:
                params = getattr(space, "params", None)
                if hasattr(params, "directory"):
                    assert params.directory in ("//", b"//") and params.filename in ("", b"")

    def poses(label):
        destination = edited.parent / label
        actors.export(destination)
        return {p.name: sha(p) for p in (destination / "actors").glob("*.obj")}

    scene.frame_set(7)
    before = poses("baseline")
    assert len(before) == 18
    assert scene.frame_current == 7
    root = bpy.data.objects["BG_Traveller_Root"]
    root.location.x += .25
    root.rotation_euler.z = .87
    scene.camera.location.x += .5
    scene.camera.data.sensor_fit = "HORIZONTAL"
    scene.camera.data.sensor_width = 36
    scene.camera.data.lens = 37
    assert poses("moved") == before, "placement or camera leaked into actor-local geometry"

    blade = bpy.data.objects["BG_Traveller_Blade"]
    blade.location.z += .25
    blade.keyframe_insert(data_path="location", frame=7)
    new = poses("raised")
    assert {name for name in before if before[name] != new[name]} == {"hero-attack-1.obj"}
    slot = blade.material_slots[0]
    override = slot.material.copy()
    slot.link = "OBJECT"
    slot.material = override
    override.diffuse_color = (.2, .7, .15, 1)
    painted = poses("edited")
    old = obj_read(edited.parent / "raised/actors/hero-attack-1.obj")
    changed = obj_read(edited.parent / "edited/actors/hero-attack-1.obj")
    assert old[0] == changed[0] and old[2:] == changed[2:]
    assert old[1] != changed[1] and [.2, .7, .15] in changed[1]
    bpy.data.objects["East hearth"].location.x += .3
    scene.frame_set(1)
    bpy.ops.wm.save_as_mainfile(filepath=str(edited), copy=True, compress=True, relative_remap=False)

    # Reflections require reversing winding and transforming the smooth normals.
    hood = bpy.data.objects["BG_Traveller_Hood"]
    hood.scale = (-1.2, .9, 1.1)
    reflected = poses("mirrored")
    assert reflected["hero-idle-0.obj"] != painted["hero-idle-0.obj"]

    def rejected(label):
        try:
            poses(label)
        except ValueError:
            return
        raise AssertionError(f"Accepted unsupported {label}")

    override.diffuse_color = (.2, .7, .15, .5)
    rejected("transparent material")
    override.diffuse_color = (.2, .7, .15, 1)
    root.keyframe_insert(data_path="location", frame=7)
    rejected("animated root")


if __name__ == "__main__":
    if "--actor-controls" in sys.argv:
        actor_controls(Path(sys.argv[-1]))
    else:
        unittest.main()
