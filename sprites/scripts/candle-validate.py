#!/usr/bin/env python3
"""Validate the small neutral-sprite proof without Blender or app tools."""
import json
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from candle_atlas import validate
from lighting.candle import verify
from validate import ROOT

if __name__ == "__main__":
    verify(ROOT)
    print(json.dumps(validate(), sort_keys=True))
