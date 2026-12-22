"""Export the material lookdev scene without rendering or modifying its source.

Static meshes use self-contained glTF 2.0 binaries with UVs and tangent normals.
The proven prototype exporter continues to own spatial markers and actor poses.
"""

import argparse
import importlib.util
import json
import os
from pathlib import Path
import shutil
import struct
import sys
import tempfile

import bpy
from mathutils import Matrix

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
GENERATOR = "lauder-blender-material-v3"
spec = importlib.util.spec_from_file_location("prototype_export", HERE.parent / "prototype/export.py")
prototype = importlib.util.module_from_spec(spec)
spec.loader.exec_module(prototype)


def read_glb(path):
    """Check the actual interchange contract, rather than trusting export options."""
    data = path.read_bytes()
    if len(data) < 20 or struct.unpack_from("<III", data) != (0x46546C67, 2, len(data)):
        raise ValueError("Invalid generated GLB header")
    length, kind = struct.unpack_from("<II", data, 12)
    if kind != 0x4E4F534A or length > len(data) - 20:
        raise ValueError("Invalid generated GLB JSON chunk")
    document = json.loads(data[20:20 + length])
    offset, binary = 20 + length, None
    while offset < len(data):
        if offset + 8 > len(data):
            raise ValueError("Truncated GLB chunk")
        size, tag = struct.unpack_from("<II", data, offset)
        offset += 8
        if size % 4 or size > len(data) - offset or tag != 0x004E4942 or binary is not None:
            raise ValueError("Invalid GLB binary chunk")
        binary = data[offset:offset + size]
        offset += size
    buffers = document.get("buffers", [])
    if binary is None or len(buffers) != 1 or not 0 < buffers[0].get("byteLength", 0) <= len(binary):
        raise ValueError("GLB must have one complete embedded binary buffer")
    views = document.get("bufferViews", [])
    for view in views:
        start, size = view.get("byteOffset", 0), view.get("byteLength", 0)
        if view.get("buffer") != 0 or start < 0 or size <= 0 or start + size > buffers[0]["byteLength"]:
            raise ValueError("GLB buffer view escapes the binary buffer")
    # Blender writes its default IOR/specular as extensions in recent versions.
    # Only the core metallic/roughness contract is supported in the game.
    if document.get("extensionsRequired") or document.get("extensionsUsed"):
        raise ValueError(f"Unsupported material extension: {document.get('extensionsUsed')}")
    if document.get("animations") or document.get("skins"):
        raise ValueError("Static GLBs must not contain animation or skinning")
    for item in document.get("buffers", []):
        if "uri" in item:
            raise ValueError("GLB buffers must be embedded")
    for item in document.get("images", []):
        if "uri" in item or item.get("mimeType") not in ("image/png", "image/jpeg"):
            raise ValueError("GLB images must be embedded PNG or JPEG")
        if not isinstance(item.get("bufferView"), int) or not 0 <= item["bufferView"] < len(views):
            raise ValueError("GLB image needs an embedded buffer view")
    for mesh in document.get("meshes", []):
        for primitive in mesh["primitives"]:
            if primitive.get("mode", 4) != 4:
                raise ValueError("Only triangular GLB meshes are supported")
            if not {"POSITION", "NORMAL", "TEXCOORD_0", "TANGENT"} <= primitive["attributes"].keys():
                raise ValueError("Every GLB primitive needs position, normal, UV0 and tangents")
    for material in document.get("materials", []):
        if material.get("alphaMode", "OPAQUE") != "OPAQUE":
            raise ValueError("Only opaque GLB materials are supported")
        if material.get("doubleSided", False):
            raise ValueError("Two-sided GLB materials are unsupported. Enable backface culling in Blender.")
        if "emissiveTexture" in material or any(material.get("emissiveFactor", [])):
            raise ValueError("Emissive GLB materials are unsupported. Remove emission in Blender.")
    return document


def write_glb(sources, path):
    graph = bpy.context.evaluated_depsgraph_get()
    temporaries = []
    try:
        bpy.ops.object.select_all(action="DESELECT")
        for source in sources:
            evaluated = source.evaluated_get(graph)
            mesh = bpy.data.meshes.new_from_object(evaluated, preserve_all_data_layers=True, depsgraph=graph)
            temporary = bpy.data.objects.new("Export_" + source.name, mesh)
            bpy.context.scene.collection.objects.link(temporary)
            temporaries.append((temporary, mesh))
            if not mesh.uv_layers:
                raise ValueError(f"{source.name} needs authored UV0 before material export")
            mesh.transform(source.matrix_world)
            if source.matrix_world.to_3x3().determinant() < 0:
                mesh.flip_normals()
            temporary.matrix_world = Matrix.Identity(4)
            mesh.materials.clear()
            for slot in source.material_slots:
                mesh.materials.append(slot.material)
            temporary.select_set(True)
            bpy.context.view_layer.objects.active = temporary
        bpy.context.view_layer.update()
        bpy.ops.export_scene.gltf(
            filepath=str(path), export_format="GLB", use_selection=True,
            export_yup=True, export_texcoords=True, export_normals=True,
            export_tangents=True, export_materials="EXPORT", export_image_format="AUTO",
            export_animations=False, export_skins=False, export_morph=False,
            export_cameras=False, export_lights=False, export_extras=False,
            export_vertex_color="NONE", export_all_vertex_colors=False,
        )
        read_glb(path)
    finally:
        for temporary, mesh in temporaries:
            bpy.data.objects.remove(temporary, do_unlink=True)
            bpy.data.meshes.remove(mesh)


def safe_environment(base, relative):
    path = Path(relative)
    if path.is_absolute() or ".." in path.parts or path.suffix != ".hdr":
        raise ValueError("Environment must be a relative HDR path within the library")
    source = base / path
    if source.is_symlink() or not source.is_file() or not source.resolve().is_relative_to(base.resolve()):
        raise ValueError("Environment is missing or escapes the library")
    return source


def export(output, source, source_hash):
    scene = bpy.context.scene
    if "lighting_json" not in scene:
        raise ValueError("Expected the material library's saved lighting presets")
    lighting = json.loads(scene["lighting_json"])
    if set(lighting) != {"clear", "warm"}:
        raise ValueError("Expected clear and warm lighting comparisons")
    # This also validates markers, collider bounds and complete local actor poses.
    prototype.export(output)
    package = json.loads((output / "level.json").read_text())
    scene.frame_set(1)
    originals = package["visuals"]
    package["visuals"] = []
    # Two visibility groups share embedded maps within each GLB. Exporting every
    # masonry block separately would duplicate many megabytes of the same maps.
    pickups = {"package", "package_band"}
    groups = [(False, "desert-static", [item for item in originals if not item["cutaway"] and item["id"] not in pickups]),
              (True, "desert-cutaway", [item for item in originals if item["cutaway"]])]
    groups += [(False, name, [item for item in originals if item["id"] == name]) for name in sorted(pickups)]
    for cutaway, name, entries in groups:
        members = [bpy.data.objects[item["id"]] for item in entries]
        if not members:
            continue
        mesh = "meshes/" + name + ".glb"
        write_glb(members, output / mesh)
        package["visuals"].append({"id": name, "mesh": mesh, "position": [0, 0, 0], "cutaway": cutaway})
    for item in originals:
        (output / item["mesh"]).unlink()
    for settings in lighting.values():
        environment = safe_environment(source.parent, settings["environment"])
        target = output / settings["environment"]
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(environment, target)
    package["version"] = 3
    package["generator"] = GENERATOR
    package["camera"]["target"] = prototype.finite(scene.get("camera_target", (0, .15, 1)))
    package["lighting"] = lighting
    package["default_lighting"] = scene.get("default_lighting", "warm")
    package["source"] = {
        "file": "blender/library/lookdev.blend", "sha256": source_hash,
        "exporter_sha256": prototype.digest(__file__), "blender": bpy.app.version_string,
        "prototype_exporter_sha256": prototype.digest(HERE.parent / "prototype/export.py"),
        "license": "MIT original geometry; CC0-1.0 scanned materials and lighting",
        "creator": "Lauder contributors and credited asset authors",
        "catalog": "blender/library/catalog.json",
        "catalog_sha256": prototype.digest(HERE / "catalog.json"),
        "materials": "glTF 2.0 opaque metallic/roughness; sRGB colour, linear data, OpenGL tangent normals",
    }
    package["files"] = {str(path.relative_to(output)): prototype.digest(path)
                        for path in sorted(output.rglob("*"))
                        if path.is_file() and path.name != "level.json"}
    (output / "level.json").write_text(json.dumps(package, indent=2) + "\n")
    print(f"Exported {len(package['visuals'])} textured GLBs and two HDR lighting presets")


def validate_output(output):
    if output.is_symlink():
        raise ValueError("Output must not be a symlink")
    if not output.exists() or not any(output.iterdir()):
        return
    manifest = output / "level.json"
    if not manifest.is_file() or manifest.is_symlink():
        raise ValueError("Output is not a generated material package; use a fresh directory")
    package = json.loads(manifest.read_text())
    if package.get("generator") != GENERATOR:
        raise ValueError("Refusing to replace an unrelated output package")
    expected = set(package.get("files", {})) | {"level.json"}
    actual = {str(path.relative_to(output)) for path in output.rglob("*") if path.is_file()}
    if expected != actual or any(path.is_symlink() for path in output.rglob("*")):
        raise ValueError("Output contains unrelated files or symlinks")
    directories = {str(parent) for name in expected for parent in Path(name).parents if parent != Path(".")}
    if any(str(path.relative_to(output)) not in directories for path in output.rglob("*") if path.is_dir()):
        raise ValueError("Output contains unrelated directories")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=HERE / "lookdev.blend")
    parser.add_argument("--output", type=Path, default=ROOT / "assets/desert-lookdev")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    validate_output(args.output)
    source, output = args.source.resolve(), args.output.resolve()
    source_hash = prototype.digest(source)
    bpy.ops.wm.open_mainfile(filepath=str(source))
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".lauder-material-export-", dir=output.parent) as directory:
        staged = Path(directory) / "package"
        export(staged, source, source_hash)
        if prototype.digest(source) != source_hash:
            raise ValueError("Source changed during export; previous package preserved")
        validate_output(output)
        previous = Path(directory) / "previous"
        if output.exists():
            os.replace(output, previous)
        try:
            validate_output(previous)
            os.replace(staged, output)
        except BaseException:
            if previous.exists():
                os.replace(previous, output)
            raise


if __name__ == "__main__":
    main()
