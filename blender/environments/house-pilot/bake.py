"""Headless derived-scene EEVEE face capture. The artist's open scene is never accessed."""
import hashlib
import json
from pathlib import Path
import sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Quaternion, Vector
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "blender"))
from lighting.profile import actual_lights, linear

assert bpy.app.background, "Use a separate headless Blender process"
job_path = Path(sys.argv[sys.argv.index("--") + 1])
job = json.loads(job_path.read_text())
folder = job_path.parent
settings = job["recipe"]
render = settings["render"]
scene = bpy.context.scene
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
C = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def linear(value):
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def material(box):
    mat = bpy.data.materials.new("House pilot / " + box["id"])
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.9
    bsdf.inputs["Metallic"].default_value = 0
    colour = [linear(c) for c in box["colour"]]
    geometry = nodes.new("ShaderNodeNewGeometry")
    if box["kind"] in ("floor", "mark"):
        # Runtime X/Z are Blender -X/Y. Global coordinates keep board joints continuous
        # across separately owned floor pieces, without maintaining another room layout.
        mapping = nodes.new("ShaderNodeVectorMath")
        mapping.operation = "MULTIPLY"
        mapping.inputs[1].default_value = (-1, 1, 1)
        links.new(geometry.outputs["Position"], mapping.inputs[0])
        brick = nodes.new("ShaderNodeTexBrick")
        brick.offset = 0.5
        brick.offset_frequency = 2
        brick.inputs["Scale"].default_value = 1
        brick.inputs["Brick Width"].default_value = 1.8
        brick.inputs["Row Height"].default_value = 0.24
        brick.inputs["Mortar Size"].default_value = 0.006
        brick.inputs["Mortar Smooth"].default_value = 0.002
        for name, factor in (("Color1", 0.96), ("Color2", 1.025), ("Mortar", 0.83)):
            brick.inputs[name].default_value = (*[v * factor for v in colour], 1)
        links.new(mapping.outputs["Vector"], brick.inputs["Vector"])
        links.new(brick.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        noise = nodes.new("ShaderNodeTexNoise")
        noise.noise_dimensions = "3D"
        noise.inputs["Scale"].default_value = 24 if box["kind"] == "wall" else 7
        noise.inputs["Detail"].default_value = 2
        noise.inputs["Roughness"].default_value = 0.5
        links.new(geometry.outputs["Position"], noise.inputs["Vector"])
        ramp = nodes.new("ShaderNodeValToRGB")
        variation = (0.97, 1.03) if box["kind"] == "wall" else (0.92, 1.04)
        for element, factor in zip(ramp.color_ramp.elements, variation):
            element.color = (*[v * factor for v in colour], 1)
        links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
        links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


objects = []
for box in job["geometry"]["boxes"]:
    bpy.ops.mesh.primitive_cube_add(size=1)
    obj = bpy.context.object
    obj.name = box["id"]
    obj.dimensions = box["size"]
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    q = box["rotation"]
    obj.matrix_world = C @ Matrix.LocRotScale(Vector(box["position"]), Quaternion((q[3], *q[:3])), Vector((1, 1, 1)))
    obj.data.materials.clear()
    obj.data.materials.append(material(box))
    objects.append(obj)

lights = {}
for name in ("key", "fill"):
    spec = render[name]
    bpy.ops.object.light_add(type="SUN")
    obj = bpy.context.object
    obj.name = "House pilot / " + name
    position = C @ Vector(spec["position"])
    obj.rotation_euler = (-position).to_track_quat("-Z", "Y").to_euler()
    obj.data.energy = spec["energy"]
    obj.data.color = [linear(v) for v in spec["colour"]]
    obj.data.use_shadow = False
    lights[name] = obj
world = bpy.data.worlds.new("House pilot fixed world")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0
scene.world = world
scene.render.engine = render["engine"]
scene.eevee.taa_render_samples = render["samples"]
if hasattr(scene.eevee, "use_raytracing"):
    scene.eevee.use_raytracing = False
scene.render.film_transparent = True
scene.render.use_compositing = render["compositing"]
scene.render.use_sequencer = render["sequencer"]
scene.render.dither_intensity = render["ditherIntensity"]
scene.render.use_motion_blur = False
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.image_settings.color_depth = "8"
scene.render.resolution_percentage = 100
scene.display_settings.display_device = render["displayDevice"]
scene.view_settings.view_transform = render["viewTransform"]
scene.view_settings.look = render["look"]
scene.view_settings.exposure = render["exposure"]
scene.view_settings.gamma = render["gamma"]
scene.render.threads_mode = "FIXED"
scene.render.threads = 2
bpy.ops.object.camera_add()
camera = bpy.context.object
camera.name = "House pilot face camera"
camera.data.type = "ORTHO"
camera.data.sensor_fit = "VERTICAL"
camera.data.dof.use_dof = False
camera.data.clip_start, camera.data.clip_end = 0.01, 200
scene.camera = camera
source = folder / "house-pilot.blend"
bpy.ops.wm.save_as_mainfile(filepath=str(source), check_existing=False)
before = sha(source)
maximum_error = 0
face_mesh = bpy.data.meshes.new("House pilot analytic face")
face_object = bpy.data.objects.new("House pilot filtering-margin face", face_mesh)
scene.collection.objects.link(face_object)
for chart in job["charts"]:
    box = job["geometry"]["boxes"][chart["box"]]
    axes = settings["faceAxes"][chart["face"]]
    qv = box["rotation"]
    q = Quaternion((qv[3], *qv[:3])).normalized()
    centre = Vector(box["position"])
    size = Vector(box["size"])
    normal, across, up = [Vector(axes[key]) for key in ("normal", "across", "up")]
    face_centre = centre + q @ Vector([normal[i] * size[i] / 2 for i in range(3)])
    world_axes = [q @ axis for axis in (across, up, normal)]
    width_metres = sum(abs(across[i]) * size[i] for i in range(3))
    height_metres = sum(abs(up[i]) * size[i] for i in range(3))
    width, height = chart["size"]
    # Quantisation can make thin faces nonsquare in pixel space. Pixel aspect gives the
    # camera the exact physical face extent; UVs then map that full image without fitting.
    aspect = (width_metres / height_metres) / (width / height)
    scene.render.pixel_aspect_x = max(1, aspect)
    scene.render.pixel_aspect_y = max(1, 1 / aspect)
    camera.data.ortho_scale = height_metres
    matrix = Matrix(tuple(world_axes)).transposed().to_4x4()
    matrix.translation = face_centre + world_axes[2] * (max(size) + 2)
    camera.matrix_world = C @ matrix
    scene.render.resolution_x, scene.render.resolution_y = width, height
    for obj in objects:
        obj.hide_render = True
    # An opaque surface has no alpha silhouette to bake. Extend the exact original face
    # beyond the image by two texels, so TAA sees the same plane/material at its edge.
    # Interior points/normals and physical camera registration are unchanged; no pixels
    # are resampled or repaired. The saved, layout-derived box source stays untouched.
    margin = settings["extendedFacePixels"]
    half_width = width_metres / 2 + margin * width_metres / width
    half_height = height_metres / 2 + margin * height_metres / height
    vertices = [C @ (face_centre + world_axes[0] * sx * half_width + world_axes[1] * sy * half_height)
                for sx, sy in ((-1, -1), (1, -1), (-1, 1), (1, 1))]
    face_mesh.clear_geometry()
    face_mesh.from_pydata(vertices, [], [(0, 1, 3, 2)])
    face_mesh.update()
    face_mesh.materials.clear()
    face_mesh.materials.append(objects[chart["box"]].data.materials[0])
    bpy.context.view_layer.update()
    for sx, sy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
        local = Vector([(normal[i] + sx * across[i] + sy * up[i]) * size[i] / 2 for i in range(3)])
        measured = world_to_camera_view(scene, camera, C @ (centre + q @ local))
        expected = ((sx + 1) / 2, (sy + 1) / 2)
        maximum_error = max(maximum_error, abs(measured.x - expected[0]) * width,
                            abs(measured.y - expected[1]) * height)
    if maximum_error > 0.02:
        raise ValueError("Face camera no longer reproduces its full physical rectangle")
    scene.render.filepath = str(folder / (chart["key"] + ".png"))
    bpy.ops.render.render(write_still=True)
assert sha(source) == before, "The generated saved source changed during rendering"
record = {"engine": scene.render.engine, "exposure": scene.view_settings.exposure,
          "blenderVersion": bpy.app.version_string,
          "faces": len(job["charts"]), "sourceBefore": before, "sourceAfter": sha(source),
          "maximumProjectionErrorPixels": maximum_error,
          "shadows": any(light.data.use_shadow for light in lights.values()), "ambientOcclusion": False,
          "captureMode": settings["mode"], "extendedFacePixels": settings["extendedFacePixels"]}
record["lights"] = actual_lights(lights, C)
(folder / "render-record.json").write_text(json.dumps(record, sort_keys=True) + "\n")
