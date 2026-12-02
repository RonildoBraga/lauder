"""Render the saved room in a separate process without saving it or changing artist preferences."""
import argparse
from pathlib import Path
import sys

import bpy

ROOT = Path(__file__).resolve().parents[3]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=ROOT / "blender/lighting/room-comparison/room.blend")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    source, output = args.source.resolve(), args.output.resolve()
    if output.exists() or not output.is_relative_to(ROOT / ".local") or output.suffix != ".png":
        raise ValueError("Use a fresh .local PNG destination")
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(source))
    # CPU is deterministic and does not initialise or change the artist's GPU backend.
    bpy.context.scene.cycles.device = "CPU"
    bpy.context.scene.render.filepath = str(output)
    bpy.ops.render.render(write_still=True)
    print("Rendered saved source; no save or preference write")


if __name__ == "__main__":
    main()
