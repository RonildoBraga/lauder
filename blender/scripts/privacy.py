"""Remove workstation paths before saving public Blender sources.

Extracted from the retired Lauder level extension without changing the scrubber's behaviour.
Portable tests replace bpy; actual source saves run inside Blender.
"""

from pathlib import Path

try:
    import bpy
except ImportError:
    bpy = None


def _overwrite(owner, attribute, value):
    """Set text that Blender keeps in a buffer of fixed size, filling the whole buffer first.
    Blender saves a buffer's bytes beyond the end of its text, so a shorter text alone would keep
    the tail of the one before it, such as the end of a home folder's path."""
    filler = "_" * 1100  # Longer than any such buffer, which keeps what fits.
    if isinstance(getattr(owner, attribute), bytes):
        filler, value = filler.encode(), value.encode()
    setattr(owner, attribute, filler)
    setattr(owner, attribute, value)

def forget_local_paths(path=None):
    """Keep a level's or model's file in the public repository free of paths from the computer it
    was saved on, at `path` or where it is:

    - point Blender's file browsers, which start in the home folder, at the file's own folder;
    - drop the Repository folder that the Lauder tab stores on a scene, since an open level finds
      its repository from where it is;
    - hold linked models and textures relative to the file, as Blender's Relative Path does;
    - forget where appended data came from, which Blender keeps to reuse it when appending again.

    Each is overwritten in full (_overwrite): even when Blender makes a path relative itself, it
    shortens the full path in place, and the rest of the full path stays behind it."""
    for screen in bpy.data.screens:
        for area in screen.areas:
            for space in area.spaces:
                params = getattr(space, "params", None)
                if params is not None and hasattr(params, "directory"):
                    _overwrite(params, "directory", "//")
                    _overwrite(params, "filename", "")
    for scene in bpy.data.scenes:
        try:
            scene.property_unset("lauder_repository")
        except TypeError:
            pass  # The extension's settings are not registered in this Blender.
    start = str(Path(path or bpy.data.filepath).parent)
    # An image's raw path changes without reloading it, which would lose unsaved painting.
    held = [(item, "filepath") for item in bpy.data.libraries if item.parent is None]
    held += [(image, "filepath_raw") for image in bpy.data.images
             if image.library is None and image.source == "FILE" and image.packed_file is None]
    for item, attribute in held:
        if item.filepath:
            _overwrite(item, attribute,
                       bpy.path.relpath(bpy.path.abspath(item.filepath), start=start))
    for name in dir(bpy.data):
        collection = getattr(bpy.data, name, None)
        if not isinstance(collection, bpy.types.bpy_prop_collection):
            continue
        for item in collection:
            reference = getattr(item, "library_weak_reference", None)
            if reference is not None and item.library is None:
                _overwrite(reference, "filepath", "")
                _overwrite(reference, "id_name", "")
