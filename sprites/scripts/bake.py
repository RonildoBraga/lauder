"""Headless-only capture of saved proxy meshes with checked runtime-resolved transforms."""
import hashlib
import json
import math
from pathlib import Path
import sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Quaternion, Vector

assert bpy.app.background, "Never execute this recipe in the open artist session"
job_path = Path(sys.argv[sys.argv.index("--") + 1])
job = json.loads(job_path.read_text())
capture_mode = job.get("captureMode", "lit")
if capture_mode not in ("lit", "albedo"):
    raise ValueError("Unsupported explicit capture mode")
root = Path(job["root"])
sys.path.insert(0, str(root / "blender"))
from lighting.profile import actual_lights, linear
recipe = job["recipe"]
source = root / recipe["blend"]
sha = lambda path: hashlib.sha256(path.read_bytes()).hexdigest()
before = sha(source)
bpy.ops.wm.open_mainfile(filepath=str(source), load_ui=False)
scene = bpy.context.scene
linked = {}
for library in bpy.data.libraries:
    path = Path(bpy.path.abspath(library.filepath)).resolve()
    if not path.is_file() or not path.is_relative_to(root):
        raise ValueError("Missing or external linked source")
    linked[str(path.relative_to(root))] = sha(path)
for image in bpy.data.images:
    if image.source == "FILE" and not image.packed_file and not Path(bpy.path.abspath(image.filepath)).is_file():
        raise ValueError("Missing source image")

objects = {}
expected_parts = {box["name"] for box in job["frames"][0]["boxes"]}
if any({box["name"] for box in frame["boxes"]} != expected_parts for frame in job["frames"]):
    raise ValueError("Actor part membership must remain fixed throughout capture")
for obj in scene.objects:
    obj.hide_render = True
for box in job["frames"][0]["boxes"]:
    name = box["name"]
    if name in ("blade", "crossguard", "grip", "shield"):
        bpy.ops.mesh.primitive_cube_add(size=1)
        obj = bpy.context.object
        obj.name = "Sprite equipment / " + name
        obj.dimensions = box["size"]
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    else:
        obj = bpy.data.objects["Mannequin / " + name]
        obj.parent = None
    dimensions = [max(vertex.co[axis] for vertex in obj.data.vertices) - min(vertex.co[axis] for vertex in obj.data.vertices) for axis in range(3)]
    if max(abs(a - b) for a, b in zip(dimensions, box["size"])) > 0.00001:
        raise ValueError("Saved proxy mesh and checked descriptor disagree: " + name)
    obj.hide_render = False
    obj.data.materials.clear()
    material = bpy.data.materials.new("Sprite / " + name)
    material.use_nodes = True
    rgba = (*[linear(value) for value in box["colour"]], 1)
    if capture_mode == "albedo":
        material.node_tree.nodes.clear()
        node = material.node_tree.nodes.new("ShaderNodeEmission")
        node.inputs["Color"].default_value = rgba
        node.inputs["Strength"].default_value = 1
        output = material.node_tree.nodes.new("ShaderNodeOutputMaterial")
        material.node_tree.links.new(node.outputs[0], output.inputs["Surface"])
    else:
        node = material.node_tree.nodes.get("Principled BSDF")
        node.inputs["Base Color"].default_value = rgba
        node.inputs["Roughness"].default_value = 0.9
    obj.data.materials.append(material)
    objects[name] = obj

# The existing exporter defines runtime = C * Blender. Its inverse is also C.
C = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
pitch = math.radians(recipe["camera"]["pitchDegrees"])
yaw = math.radians(recipe["camera"]["yawDegrees"])
back = Vector((math.sin(yaw) * math.cos(pitch), math.sin(pitch), math.cos(yaw) * math.cos(pitch)))
right = Vector((math.cos(yaw), 0, -math.sin(yaw)))
up = back.cross(right)
bpy.ops.object.camera_add()
camera = bpy.context.object
camera.data.type = "ORTHO"
camera.data.dof.use_dof = recipe["render"]["depthOfField"]
camera.data.sensor_fit = "VERTICAL"
camera.data.clip_start = 0.01
camera.data.clip_end = 100
scene.camera = camera
lights = {}
for name in (("key", "fill") if capture_mode == "lit" else ()):
    light = recipe["render"][name]
    bpy.ops.object.light_add(type="SUN")
    obj = bpy.context.object
    position = C @ Vector(light["position"])
    obj.rotation_euler = (-position).to_track_quat("-Z", "Y").to_euler()
    obj.data.energy = light["energy"]
    obj.data.color = [linear(v) for v in light["colour"]]
    obj.data.use_shadow = False
    lights[name] = obj
world = bpy.data.worlds.new("Sprite fixed world")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0
scene.world = world
scene.render.engine = recipe["render"]["engine"]
scene.eevee.taa_render_samples = recipe["render"]["samples"]
scene.render.film_transparent = True
scene.render.use_compositing = recipe["render"]["compositing"]
scene.render.use_sequencer = recipe["render"]["sequencer"]
scene.render.dither_intensity = recipe["render"]["ditherIntensity"]
scene.render.use_motion_blur = False
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.image_settings.color_depth = "8"
scene.render.resolution_percentage = 100
scene.render.pixel_aspect_x = scene.render.pixel_aspect_y = 1
scene.display_settings.display_device = recipe["render"]["displayDevice"]
scene.view_settings.view_transform = recipe["render"]["viewTransform"]
scene.view_settings.look = recipe["render"]["look"]
scene.view_settings.exposure = recipe["render"]["exposure"] if capture_mode == "lit" else 0
scene.view_settings.gamma = recipe["render"]["gamma"]
scene.render.threads_mode = "FIXED"
scene.render.threads = 2
maximum_projection_error = 0
for frame in job["frames"]:
    canvas = job["canvases"][f"{frame['clip']}.d{frame['direction']}"]
    width, height = canvas["size"]
    ppm = job["pixelsPerMetre"]
    left, top = canvas["projectedOrigin"]
    centre = right * ((left + width / 2) / ppm) + up * ((top - height / 2) / ppm)
    rotation = Matrix((right, up, back)).transposed().to_4x4()
    rotation.translation = centre + back * 20
    camera.matrix_world = C @ rotation
    camera.data.ortho_scale = height / ppm
    scene.render.resolution_x, scene.render.resolution_y = width, height
    for box in frame["boxes"]:
        p = Vector(box["position"])
        q = box["rotation"]
        matrix = Matrix.LocRotScale(p, Quaternion((q[3], *q[:3])), Vector((1, 1, 1)))
        objects[box["name"]].matrix_world = C @ matrix
    bpy.context.view_layer.update()
    for name, point in frame["landmarks"].items():
        point = Vector(point)
        measured = world_to_camera_view(scene, camera, C @ point)
        actual = Vector((measured.x * width, (1 - measured.y) * height))
        expected = Vector((right.dot(point) * ppm - left, top - up.dot(point) * ppm))
        maximum_projection_error = max(maximum_projection_error, (actual - expected).length)
    if maximum_projection_error > 0.02:
        raise ValueError("Capture camera/pivot projection exceeds 0.02 pixels")
    scene.render.filepath = str(job_path.parent / (frame["id"] + ".png"))
    bpy.ops.render.render(write_still=True)
assert sha(source) == before, "Saved source changed"
actual = {"engine": scene.render.engine, "samples": scene.eevee.taa_render_samples,
          "captureMode": capture_mode,
          "materialModels": sorted({node.type for obj in objects.values() for node in obj.data.materials[0].node_tree.nodes
                                    if node.type in {"EMISSION", "BSDF_PRINCIPLED"}}),
          "viewTransform": scene.view_settings.view_transform, "look": scene.view_settings.look,
          "exposure": scene.view_settings.exposure, "gamma": scene.view_settings.gamma,
          "transparent": scene.render.film_transparent, "motionBlur": scene.render.use_motion_blur,
          "shadows": any(light.data.use_shadow for light in lights.values()),
          "displayDevice": scene.display_settings.display_device,
          "outputColourSpace": scene.display_settings.display_device, "ditherIntensity": scene.render.dither_intensity,
          "depthOfField": camera.data.dof.use_dof, "compositing": scene.render.use_compositing,
          "sequencer": scene.render.use_sequencer, "format": scene.render.image_settings.file_format,
          "colourMode": scene.render.image_settings.color_mode, "depth": scene.render.image_settings.color_depth,
          "pixelAspect": [scene.render.pixel_aspect_x, scene.render.pixel_aspect_y]}
actual.update(actual_lights(lights, C))
record = {"blenderVersion": bpy.app.version_string, "blenderBuildHash": bpy.app.build_hash.decode(),
          "actualSettings": actual, "sourceBefore": before, "sourceAfter": sha(source),
          "linkedInputs": linked, "maximumProjectionErrorPixels": maximum_projection_error,
          "frameCount": len(job["frames"]), "openArtistSceneTouched": False}
(job_path.parent / "render-record.json").write_text(json.dumps(record, indent=2, sort_keys=True) + "\n")
