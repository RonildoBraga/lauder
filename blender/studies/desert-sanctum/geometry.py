"""Reduce the evaluated stonework to indexed, world-space GLB draw batches.

Blender's sculpt and Cycles materials stay in the source. Use the material
swatches and selected library maps for the game's opaque PBR subset.
"""

from collections import defaultdict
import json
import struct

import numpy as np


def array(items, field, size, dtype):
    out = np.empty(len(items) * size, dtype=dtype)
    items.foreach_get(field, out)
    return out.reshape(-1, size)


def unit(vectors):
    length = np.linalg.norm(vectors, axis=1, keepdims=True)
    return vectors / np.maximum(length, 1e-12)


def surfaces(mesh, obj, group, bounds):
    """Cluster dense detail in small world-space cells, preserving material seams."""
    matrix = np.asarray(obj.matrix_world)
    xyz = array(mesh.vertices, "co", 3, "f") @ matrix[:3, :3].T + matrix[:3, 3]
    # Right-handed Blender Z-up to game Y-up.
    xyz = xyz[:, [0, 2, 1]] * [1, 1, -1]
    mesh.calc_loop_triangles()
    faces = array(mesh.loop_triangles, "vertices", 3, "i")
    slots = array(mesh.loop_triangles, "material_index", 1, "i").ravel()
    if np.linalg.det(matrix[:3, :3]) < 0:
        faces = faces[:, ::-1]
    # Do not merge the front and back of the thin, lined banners.
    if len(xyz) > 700 and group != "standards":
        spacing = {"sand": .23, "cliff": .17}.get(group, .033)
        cells = np.rint(xyz / spacing).astype("i")
        if group == "sand":
            # Keep the footprint depressions and paving edges at source resolution.
            x0, _, z0 = bounds["min"]
            x1, _, z1 = bounds["max"]
            close = ((xyz[:, 0] > x0) & (xyz[:, 0] < x1) &
                     (xyz[:, 2] > z0) & (xyz[:, 2] < z1 + 4))
            cells[close, 0] = 100000 + np.arange(close.sum())
        _, index, count = np.unique(cells, axis=0, return_inverse=True, return_counts=True)
        index = index.ravel()
        xyz = np.column_stack([np.bincount(index, axis) / count for axis in xyz.T])
        faces = index[faces]
    a, b, c = xyz[faces].transpose(1, 0, 2)
    cross = np.cross(b-a, c-a)
    good = np.linalg.norm(cross, axis=1) > 1e-9
    cross, faces, slots = cross[good], faces[good], slots[good]
    # Keep sharp masonry faces flat. On sculpted surfaces use area weighting.
    if len(mesh.vertices) < 80 or not mesh.polygons[0].use_smooth:
        xyz = xyz[faces.ravel()]
        normals = np.repeat(unit(cross), 3, axis=0)
        faces = np.arange(len(xyz)).reshape(-1, 3)
    else:
        normals = np.zeros_like(xyz)
        for corner in faces.T:
            np.add.at(normals, corner, cross)
        # A collapsed fold can otherwise leave a zero-length vertex normal.
        invalid = np.linalg.norm(normals, axis=1) < 1e-10
        if invalid.any():
            for corner in faces.T:
                mask = invalid[corner]
                normals[corner[mask]] = cross[mask]
        normals = unit(normals)
    for slot in np.unique(slots):
        indices = faces[slots == slot]
        if len(indices):
            used, remap = np.unique(indices, return_inverse=True)
            yield obj.material_slots[slot].material, xyz[used], normals[used], remap.reshape(-1, 3)


def write_glb(sources, path, graph, library, bounds):
    """Write only the glTF attributes and textures supported by the runtime."""
    group = path.stem
    batches = defaultdict(list)
    for source in sources:
        obj = source.evaluated_get(graph)
        try:
            for mat, xyz, normals, faces in surfaces(obj.to_mesh(), obj, group, bounds):
                batches[mat].append((xyz, normals, faces))
        finally:
            obj.to_mesh_clear()

    payload = bytearray()
    views, accessors, materials, primitives, images = [], [], [], [], []
    textures = {}

    def buffer(data):
        payload.extend(b"\0" * (-len(payload) % 4))
        views.append({"buffer": 0, "byteOffset": len(payload), "byteLength": len(data)})
        payload.extend(data)
        return len(views) - 1

    def accessor(data, kind, position=False):
        indices = kind == "SCALAR"
        entry = {"bufferView": buffer(data.astype("<u2" if indices else "<f4").tobytes()),
                 "componentType": 5123 if indices else 5126, "count": len(data), "type": kind}
        if position:
            entry.update(min=data.min(axis=0).tolist(), max=data.max(axis=0).tolist())
        accessors.append(entry)
        return len(accessors) - 1

    def texture(name, role):
        filename = f"{name}_{role}_2k_runtime.png"
        if filename not in textures:
            textures[filename] = len(images)
            pixels = (library / "runtime-textures" / filename).read_bytes()
            if not pixels.startswith(b"\x89PNG\r\n\x1a\n"):
                raise ValueError(f"Missing PNG data for {filename}. Check Git LFS.")
            view = buffer(pixels)
            images.append({"bufferView": view, "mimeType": "image/png"})
        return {"index": textures[filename]}

    for mat, chunks in sorted(batches.items(), key=lambda pair: pair[0].name):
        if group != "fire" and not mat.use_backface_culling:
            raise ValueError(f"Two-sided material on {mat.name}. Enable backface culling.")
        rgb = list(mat.diffuse_color)
        if rgb[3] != 1 or not all(0 <= c <= 1 for c in rgb):
            raise ValueError(f"Expected an opaque material swatch on {mat.name}")
        polished = bool(mat.get("polished"))
        pbr = {"baseColorFactor": rgb, "metallicFactor": .28 if polished else 0,
               "roughnessFactor": .5 if polished else .87}
        material = {"name": mat.name, "pbrMetallicRoughness": pbr}
        if "runtime_texture" in mat:
            name = mat["runtime_texture"]
            if name not in ("sand_01", "sandstone_cracks"):
                raise ValueError(f"Unsupported runtime texture on {mat.name}")
            pbr["baseColorFactor"] = [1, .8, .55, 1] if group == "sand" else [1, .87, .81, 1]
            pbr["baseColorTexture"] = texture(name, "diff")
            pbr["metallicRoughnessTexture"] = texture(name, "rough")
            material["normalTexture"] = dict(texture(name, "nor_gl"), scale=.42)
        materials.append(material)
        positions, normals, triangles = zip(*chunks)
        offsets = np.cumsum([0] + [len(p) for p in positions[:-1]])
        faces = np.concatenate([f + offset for f, offset in zip(triangles, offsets)])
        xyz, normals = np.concatenate(positions), np.concatenate(normals)
        # The runtime uses 16-bit indices. Even completely flat triangles fit.
        for start in range(0, len(faces), 65535 // 3):
            used, indices = np.unique(faces[start:start + 65535 // 3], return_inverse=True)
            p, n = xyz[used], normals[used]
            x, y, z = p.T
            if group == "sand":
                uv = np.column_stack((x + .28 * z, z * 3)) / 7
                v = [0, 0, 1]
            else:
                uv = np.column_stack((x + .39*z, .51*z - y)) / 5
                v = [0, -1, .51]
            t = np.cross(v, n)
            parallel = np.linalg.norm(t, axis=1) < 1e-8
            t[parallel] = np.cross([1, 0, 0], n[parallel])
            # Orient the tangent toward increasing U, with mirrored handedness
            # on surfaces facing away from the planar texture projection.
            u = [1, 0, .28 if group == "sand" else .39]
            sign = np.where(t @ u < 0, -1, 1)
            tangents = np.column_stack((unit(t) * sign[:, None], sign))
            attributes = {"POSITION": accessor(p, "VEC3", True), "NORMAL": accessor(n, "VEC3"),
                          "TEXCOORD_0": accessor(uv, "VEC2"), "TANGENT": accessor(tangents, "VEC4")}
            primitives.append({"attributes": attributes, "material": len(materials) - 1,
                               "indices": accessor(indices.ravel(), "SCALAR")})

    count = sum(accessors[p["indices"]]["count"] // 3 for p in primitives)
    if not 0 < count <= 500000:
        raise ValueError(f"{group} requires 1 to 500000 triangles, got {count}")
    print(f"{group}: {count:,} triangles, {len(primitives)} batches", flush=True)
    doc = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}],
           "nodes": [{"mesh": 0}], "meshes": [{"primitives": primitives}], "materials": materials,
           "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(payload)}]}
    if images:
        doc.update(images=images, textures=[{"source": i} for i in range(len(images))])
    metadata = json.dumps(doc, allow_nan=False, separators=(",", ":")).encode()
    metadata += b" " * (-len(metadata) % 4)
    payload.extend(b"\0" * (-len(payload) % 4))
    with path.open("wb") as stream:
        stream.write(struct.pack("<4sIII4s", b"glTF", 2, 28 + len(metadata) + len(payload),
                                 len(metadata), b"JSON"))
        stream.write(metadata)
        stream.write(struct.pack("<I4s", len(payload), b"BIN\0"))
        stream.write(payload)
