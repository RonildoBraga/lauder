"""Clear Blender's file-browser workstation paths before saving a public source."""

import argparse
from pathlib import Path
import sys

import bpy


def clear_browser_paths():
    # Blender serializes the whole fixed-size buffer, including bytes after its
    # terminating NUL. Fill it before shortening it, to remove old path tails.
    for screen in bpy.data.screens:
        for area in screen.areas:
            for space in area.spaces:
                params = getattr(space, "params", None)
                if params is None or not hasattr(params, "directory"):
                    continue
                for field, replacement in (("directory", "//"), ("filename", "")):
                    binary = isinstance(getattr(params, field), bytes)
                    setattr(params, field, b"_" * 1100 if binary else "_" * 1100)
                    setattr(params, field, replacement.encode() if binary else replacement)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path,
                        default=Path(__file__).resolve().parent / "prototype.blend")
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    args = parser.parse_args(arguments)
    bpy.ops.wm.open_mainfile(filepath=str(args.source.resolve()))
    clear_browser_paths()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(args.source.resolve()), compress=True)


if __name__ == "__main__":
    main()
